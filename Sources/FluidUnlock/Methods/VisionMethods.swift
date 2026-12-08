import SwiftUI
import Vision

// MARK: - Face recognition

final class FaceModel: FrameModel {
    @Published var status = "Look at the camera"
    @Published var distance: Float?
    var threshold: Float = 0.5
    var hits = 0
    var onMatch: (() -> Void)?

    override func process(_ pb: CVPixelBuffer) {
        guard let (fp, _) = VX.faceFeature(pb) else {
            onMain { self.status = "No face found"; self.distance = nil }
            hits = 0
            return
        }
        guard let (_, d) = FaceStore.shared.best(fp) else { onMain { self.status = "No face enrolled" }; return }
        hits = d < threshold ? hits + 1 : 0
        onMain {
            self.distance = d
            self.status = d < self.threshold ? "Recognised…" : "Not recognised"
            if self.hits >= 3 { self.onMatch?() }
        }
    }
}

struct FaceMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @StateObject private var model = FaceModel()
    @Environment(\.theme) var theme
    var body: some View {
        VStack(spacing: 8) {
            CameraBubble(size: 150, tint: theme.accent)
            Text(model.status).font(.subheadline)
            if ctx.store.s.showHints, let d = model.distance { Text(String(format: "distance %.2f", d)).font(.caption2).opacity(0.5) }
        }
        .onAppear {
            model.threshold = Float(ctx.store.pDouble(.face, "threshold", 0.5))
            model.onMatch = { [weak ctx] in ctx?.succeed() }
            model.start()
        }
        .onDisappear { model.stop() }
    }
}

// MARK: - Expressions

enum Expression: String, CaseIterable, Identifiable {
    case smile, wink, eyebrows, mouthOpen, neutral
    var id: String { rawValue }
    var title: String {
        switch self {
        case .smile: return "😁 Smile"
        case .wink: return "😉 Wink"
        case .eyebrows: return "🤨 Raise eyebrows"
        case .mouthOpen: return "😛 Tongue out / say 'ahh'"
        case .neutral: return "😐 Neutral face"
        }
    }
}

struct FaceMetrics {
    var leftEye: Double, rightEye: Double, mouthWidth: Double, mouthOpen: Double, brow: Double

    init?(_ f: VNFaceObservation) {
        guard let l = f.landmarks, let le = l.leftEye, let re = l.rightEye, let ol = l.outerLips, let il = l.innerLips,
              let lb = l.leftEyebrow, let rb = l.rightEyebrow else { return nil }
        func ratio(_ r: VNFaceLandmarkRegion2D) -> Double {
            let p = r.normalizedPoints
            let xs = p.map(\.x), ys = p.map(\.y)
            let w = (xs.max()! - xs.min()!), h = (ys.max()! - ys.min()!)
            return w > 0 ? Double(h / w) : 0
        }
        func span(_ r: VNFaceLandmarkRegion2D) -> (Double, Double, Double) {
            let p = r.normalizedPoints
            let xs = p.map(\.x), ys = p.map(\.y)
            return (Double(xs.max()! - xs.min()!), Double(ys.max()! - ys.min()!), Double(ys.reduce(0, +) / CGFloat(ys.count)))
        }
        leftEye = ratio(le); rightEye = ratio(re)
        mouthWidth = span(ol).0
        let inner = span(il)
        mouthOpen = inner.0 > 0 ? inner.1 / inner.0 : 0
        let browY = (span(lb).2 + span(rb).2) / 2, eyeY = (span(le).2 + span(re).2) / 2
        brow = browY - eyeY
    }

    func matches(_ e: Expression, base: FaceMetrics) -> Bool {
        switch e {
        case .smile: return mouthWidth > base.mouthWidth * 1.12 && mouthOpen < 0.45
        case .wink:
            let lo = min(leftEye, rightEye), hi = max(leftEye, rightEye)
            let b = (base.leftEye + base.rightEye) / 2
            return lo < b * 0.6 && hi > b * 0.75
        case .eyebrows: return brow > base.brow * 1.12
        case .mouthOpen: return mouthOpen > max(0.35, base.mouthOpen + 0.25)
        case .neutral: return abs(mouthWidth - base.mouthWidth) < base.mouthWidth * 0.05 && mouthOpen < base.mouthOpen + 0.08
        }
    }
}

final class ExpressionModel: FrameModel {
    @Published var status = "Relax your face (calibrating)…"
    /// How many expressions have been entered so far (never which were right).
    @Published var progress = 0
    var sequence: [Expression] = []
    var requireFace = false
    var faceThreshold: Float = 0.5
    /// Called with true/false once a full sequence has been entered.
    var onResult: ((Bool) -> Void)?
    private var baseline: [FaceMetrics] = []
    private var entered: [Expression] = []
    private var candidate: Expression?
    private var hold = 0
    private var armed = true            // must relax (neutral) between expressions
    private var faceOK = false

    override func process(_ pb: CVPixelBuffer) {
        guard let f = VX.faces(pb, landmarks: true).max(by: { $0.boundingBox.width < $1.boundingBox.width }), let m = FaceMetrics(f) else {
            onMain { self.status = "No face found" }; return
        }
        if requireFace && !faceOK, let (fp, _) = VX.faceFeature(pb), let (_, d) = FaceStore.shared.best(fp) {
            faceOK = d < faceThreshold
            if !faceOK { onMain { self.status = "Face not recognised" }; return }
        }
        if baseline.count < 8 { baseline.append(m); return }
        let b = FaceMetrics.avg(baseline)
        let seen = Expression.allCases.first { $0 != .neutral && m.matches($0, base: b) } ?? .neutral
        if seen == candidate { hold += 1 } else { candidate = seen; hold = 1 }
        var result: Bool?
        if hold == 3 {
            if seen == .neutral { armed = true }
            else if armed, !sequence.isEmpty {
                armed = false
                entered.append(seen)
                Haptics.align()
                if entered.count >= sequence.count {
                    result = entered == sequence
                    entered = []
                }
            }
        }
        let n = entered.count, r = result
        onMain {
            self.status = "Seeing: \(seen.title)"
            self.progress = n
            if let r { self.onResult?(r) }
        }
    }
}

extension FaceMetrics {
    static func avg(_ a: [FaceMetrics]) -> FaceMetrics {
        var r = a[0]
        let n = Double(a.count)
        r.leftEye = a.map(\.leftEye).reduce(0, +) / n
        r.rightEye = a.map(\.rightEye).reduce(0, +) / n
        r.mouthWidth = a.map(\.mouthWidth).reduce(0, +) / n
        r.mouthOpen = a.map(\.mouthOpen).reduce(0, +) / n
        r.brow = a.map(\.brow).reduce(0, +) / n
        return r
    }
}

struct ExpressionMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @StateObject private var model = ExpressionModel()
    var body: some View {
        HStack(spacing: 16) {
            CameraBubble(size: 140)
            VStack(alignment: .leading, spacing: 8) {
                Text(model.status).font(.headline)
                SecretChips(count: model.sequence.count, progress: model.progress)
            }
        }
        .onAppear {
            // Neutral is the "relax" between expressions, so it isn't an entry itself.
            model.sequence = ctx.store.p(.expression, "template", "smile,eyebrows").split(separator: ",").compactMap { Expression(rawValue: String($0)) }.filter { $0 != .neutral }
            if model.sequence.isEmpty { model.sequence = [.smile] }
            model.requireFace = ctx.store.pBool(.expression, "requireFace", false)
            model.faceThreshold = Float(ctx.store.pDouble(.face, "threshold", 0.5))
            model.onResult = { [weak ctx] ok in
                if ok { ctx?.succeed() } else { ctx?.fail("Wrong expressions", attempt: true) }
            }
            model.start()
        }
        .onDisappear { model.stop() }
    }
}

// MARK: - Hand signs

enum HandSign: String, CaseIterable, Identifiable {
    case fist, open, peace, thumbsUp, thumbsDown, point, fingerGun, rock, three, callMe, middleFinger
    var id: String { rawValue }
    var emoji: String {
        switch self {
        case .fist: return "✊"
        case .open: return "🖐️"
        case .peace: return "✌️"
        case .thumbsUp: return "👍"
        case .thumbsDown: return "👎"
        case .point: return "☝️"
        case .fingerGun: return "👉"
        case .rock: return "🤘"
        case .three: return "🤟"
        case .callMe: return "🤙"
        case .middleFinger: return "🖕"
        }
    }
    var title: String { "\(emoji) \(rawValue)" }

    static func classify(_ o: VNHumanHandPoseObservation) -> HandSign? {
        guard let pts = try? o.recognizedPoints(.all), let wrist = pts[.wrist], wrist.confidence > 0.3 else { return nil }
        func d(_ a: VNRecognizedPoint, _ b: VNRecognizedPoint) -> Double { hypot(a.location.x - b.location.x, a.location.y - b.location.y) }
        func ext(_ tip: VNHumanHandPoseObservation.JointName, _ pip: VNHumanHandPoseObservation.JointName) -> Bool {
            guard let t = pts[tip], let p = pts[pip], t.confidence > 0.3, p.confidence > 0.3 else { return false }
            return d(t, wrist) > d(p, wrist) * 1.25
        }
        let index = ext(.indexTip, .indexPIP), middle = ext(.middleTip, .middlePIP), ring = ext(.ringTip, .ringPIP), little = ext(.littleTip, .littlePIP)
        var thumb = false
        if let tt = pts[.thumbTip], let ti = pts[.thumbIP], let im = pts[.indexMCP], tt.confidence > 0.3 {
            thumb = d(tt, im) > d(ti, im) * 1.3 && d(tt, im) > d(im, wrist) * 0.55
        }
        let fingers = [index, middle, ring, little].filter { $0 }.count
        if fingers == 0 {
            if thumb, let tt = pts[.thumbTip] {
                if tt.location.y > wrist.location.y + 0.08 { return .thumbsUp }
                if tt.location.y < wrist.location.y - 0.08 { return .thumbsDown }
            }
            return .fist
        }
        if fingers == 4 { return thumb ? .open : .open }
        if index && middle && !ring && !little { return .peace }
        if index && middle && ring && !little { return .three }
        if index && !middle && !ring && little { return .rock }
        if !index && !middle && !ring && little && thumb { return .callMe }
        if index && !middle && !ring && !little { return thumb ? .fingerGun : .point }
        if !index && middle && !ring && !little { return .middleFinger }
        return nil
    }
}

final class HandModel: FrameModel {
    @Published var sign: HandSign?
    @Published var chirality: String?
    private var history: [HandSign?] = []

    override func process(_ pb: CVPixelBuffer) {
        let h = VX.hands(pb, max: 1).first
        let s = h.flatMap(HandSign.classify)
        history.append(s)
        if history.count > 4 { history.removeFirst() }
        let stable = history.count == 4 && history.allSatisfy { $0 == s } ? s : nil
        var chir: String?
        if let h { chir = h.chirality == .left ? "left" : h.chirality == .right ? "right" : nil }
        onMain { self.sign = stable; if stable != nil { self.chirality = chir } }
    }
}

struct HandGestureMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @StateObject private var model = HandModel()
    /// Signs entered so far. Only the count is shown; the whole sequence is checked at the end.
    @State private var entered: [HandSign] = []
    @State private var waitingRelease = false
    @State private var hand: String?

    var body: some View {
        let seq = ctx.store.p(.handGesture, "template").split(separator: ",").compactMap { HandSign(rawValue: String($0)) }
        HStack(spacing: 16) {
            CameraBubble(size: 140)
            VStack(alignment: .leading, spacing: 8) {
                Text("Show your secret hand signs").font(.headline)
                SecretChips(count: seq.count, progress: entered.count)
                Text(model.sign.map { "Seeing \($0.emoji)" } ?? "…").font(.title2)
            }
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
        .onChange(of: model.sign) { _, s in
            guard let s, !seq.isEmpty else { if s == nil { waitingRelease = false }; return }
            // Change sign (or drop your hand) before the next one counts.
            if waitingRelease { if s != entered.last { waitingRelease = false } else { return } }
            entered.append(s)
            hand = model.chirality
            Haptics.align()
            waitingRelease = true
            guard entered.count >= seq.count else { return }
            let ok = entered == seq
            entered = []
            if ok { ctx.succeed(UnlockOutcome(profileHint: hand)) } else { ctx.fail("Wrong hand signs", attempt: true) }
        }
    }
}

// MARK: - QR / barcode

final class QRModel: FrameModel {
    var onCode: ((String) -> Void)?
    override func process(_ pb: CVPixelBuffer) {
        for c in VX.barcodes(pb) { onMain { self.onCode?(c) } }
    }
}

struct QRMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @StateObject private var model = QRModel()
    @State private var lastBad = ""
    var body: some View {
        HStack(spacing: 16) {
            CameraBubble(size: 150).overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [8])).padding(30))
            Text("Hold your badge or QR code up to the camera").font(.headline).frame(width: 160)
        }
        .onAppear {
            model.onCode = { c in
                if ctx.store.checkSecret(.qrCode, "secret", c) { ctx.succeed() }
                else if c != lastBad { lastBad = c; ctx.fail("That's not the right code") }
            }
            model.start()
        }
        .onDisappear { model.stop() }
    }
}

// MARK: - Object key

final class ObjectModel: FrameModel {
    @Published var distance: Float?
    var threshold: Float = 0.45
    var hits = 0
    var onMatch: (() -> Void)?
    static let roi = CGRect(x: 0.2, y: 0.15, width: 0.6, height: 0.7)
    override func process(_ pb: CVPixelBuffer) {
        guard let fp = VX.featurePrint(pb, roi: Self.roi), let (_, d) = ObjectStore.shared.best(fp) else { return }
        hits = d < threshold ? hits + 1 : 0
        onMain { self.distance = d; if self.hits >= 4 { self.onMatch?() } }
    }
}

struct ObjectMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @StateObject private var model = ObjectModel()
    var body: some View {
        HStack(spacing: 16) {
            CameraBubble(size: 150)
            VStack(alignment: .leading, spacing: 6) {
                Text("Hold up your key object").font(.headline)
                if ctx.store.s.showHints, let d = model.distance { Text(String(format: "match distance %.2f", d)).font(.caption).opacity(0.6) }
            }
        }
        .onAppear {
            model.threshold = Float(ctx.store.pDouble(.objectKey, "threshold", 0.45))
            model.onMatch = { [weak ctx] in ctx?.succeed() }
            model.start()
        }
        .onDisappear { model.stop() }
    }
}

// MARK: - Colour sequence

enum NamedColor: String, CaseIterable, Identifiable {
    case red, orange, yellow, green, blue, purple, pink
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .blue: return .blue
        case .purple: return .purple
        case .pink: return .pink
        }
    }

    static func classify(_ c: NSColor) -> NamedColor? {
        guard let rgb = c.usingColorSpace(.sRGB) else { return nil }
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        rgb.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        guard s > 0.35, b > 0.2 else { return nil }
        let deg = h * 360
        switch deg {
        case 0..<15, 345...360: return .red
        case 15..<40: return .orange
        case 40..<70: return .yellow
        case 70..<170: return .green
        case 170..<255: return .blue
        case 255..<290: return .purple
        default: return .pink
        }
    }
}

final class ColorModel: FrameModel {
    @Published var seen: NamedColor?
    @Published var live: Color = .clear
    private var history: [NamedColor?] = []
    override func process(_ pb: CVPixelBuffer) {
        let c = VX.averageColor(pb)
        let n = NamedColor.classify(c)
        history.append(n)
        if history.count > 5 { history.removeFirst() }
        let stable = history.count == 5 && history.allSatisfy { $0 == n } ? n : nil
        onMain { self.live = Color(nsColor: c); self.seen = stable }
    }
}

struct ColorSequenceMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @StateObject private var model = ColorModel()
    @State private var progress = 0
    var body: some View {
        let seq = ctx.store.p(.colorSequence, "template", "red,green,blue").split(separator: ",").compactMap { NamedColor(rawValue: String($0)) }
        HStack(spacing: 16) {
            CameraBubble(size: 140).overlay(Rectangle().stroke(.white, lineWidth: 2).frame(width: 56, height: 56))
            VStack(alignment: .leading, spacing: 8) {
                Text("Show your colours in order (centre box)").font(.headline)
                SecretChips(count: seq.count, progress: progress)
                HStack { Circle().fill(model.live).frame(width: 22); Text(model.seen?.rawValue ?? "…") }
            }
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
        .onChange(of: model.seen) { _, s in
            guard let s, progress < seq.count else { return }
            if s == seq[progress] {
                progress += 1; Haptics.align()
                if progress == seq.count { ctx.succeed() }
            } else if progress > 0, s != seq[progress - 1] {
                progress = 0; ctx.fail("Wrong colour")
            }
        }
    }
}

// MARK: - Flashlight blink code (camera as light sensor)

final class BlinkModel: FrameModel {
    @Published var lum = 0.0
    @Published var code = ""
    @Published var lightOn = false
    @Published var onSince = Date()
    var onCode: ((String) -> Void)?
    /// Flashes shorter than this are dots, longer are dashes.
    static let dashAfter = 0.4
    private var base = 0.0              // light level of the surroundings, no torch
    private var on = false
    private var pending = 0              // frames the new state has held (debounce)
    private var changedAt = Date()
    private var lastEvent = Date()
    private var built = ""               // owned by the camera queue
    private var warmup = 0
    override init() { super.init(); interval = 0.03 }

    override func process(_ pb: CVPixelBuffer) {
        // Brightest spot (a phone torch is a small, very bright blob) blended with the overall level.
        let l = VX.peakLuminance(pb) * 0.7 + VX.luminance(pb) * 0.3
        // Learn the surroundings with no torch: average of the first second of frames.
        if warmup < 30 { warmup += 1; base = warmup == 1 ? l : base + (l - base) / Double(warmup); return }
        // Brightness relative to the surroundings: 0 = same as the room, 1 = twice as bright.
        let rel = (l - base) / max(base, 0.04)
        // Hysteresis: a clear rise turns it on, a clear drop turns it off, so a torch doesn't flicker.
        let wantOn = on ? rel > 0.15 : rel > 0.3
        let now = Date()
        if wantOn != on {
            pending += 1
            if pending >= 2 {           // ~60 ms in the new state before we believe it
                pending = 0
                if on {
                    let dur = now.timeIntervalSince(changedAt)
                    built += dur < Self.dashAfter ? "." : "-"
                    lastEvent = now
                }
                on = wantOn
                changedAt = now
                let c = built, isOn = on
                onMain { self.code = c; self.lightOn = isOn; self.onSince = now }
            }
        } else {
            pending = 0
        }
        if !on {
            // Follow slow changes in the room (only while the torch is off).
            base += (l - base) * 0.02
        } else if now.timeIntervalSince(changedAt) > 3 {
            // "On" for over 3 s is the room getting brighter, not a flash: adopt it as the new surroundings.
            on = false; base = l; changedAt = now
            onMain { self.lightOn = false }
        }
        if !on, !built.isEmpty, now.timeIntervalSince(lastEvent) > 2.0 {
            let c = built
            built = ""
            onMain { self.code = ""; self.onCode?(c) }
            lastEvent = now
        }
        onMain { self.lum = min(1, max(0, rel)) }
    }
}

struct LightBlinkMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @StateObject private var model = BlinkModel()
    @Environment(\.theme) var theme
    var body: some View {
        HStack(spacing: 16) {
            CameraBubble(size: 130)
            VStack(alignment: .leading, spacing: 8) {
                Text("Blink your flashlight code at the camera").font(.headline)
                Text("quick flash = dot, hold ½ s = dash").font(.caption).opacity(0.7)
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !model.lightOn)) { t in
                    let held = model.lightOn ? t.date.timeIntervalSince(model.onSince) : 0
                    HStack(spacing: 8) {
                        Circle().fill(model.lightOn ? Color.yellow : Color.white.opacity(0.2)).frame(width: 14, height: 14)
                        // Fills while the light is on; past the mark it will count as a dash.
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.12))
                            Capsule().fill(held >= BlinkModel.dashAfter ? theme.accent : Color.yellow)
                                .frame(width: 140 * min(1, held / (BlinkModel.dashAfter * 2)))
                            Rectangle().fill(.white.opacity(0.8)).frame(width: 2).offset(x: 70)
                        }
                        .frame(width: 140, height: 10)
                        Text(model.lightOn ? (held >= BlinkModel.dashAfter ? "–" : "•") : " ").font(.headline.monospaced()).frame(width: 16)
                    }
                }
                Text(model.code.isEmpty ? " " : model.code.map { $0 == "." ? "•" : "–" }.joined(separator: " "))
                    .font(.title.monospaced())
            }
        }
        .onAppear {
            model.onCode = { c in
                if c == ctx.store.p(.lightBlink, "template") { ctx.succeed() } else { ctx.fail("Wrong blink code (\(c))") }
            }
            model.start()
        }
        .onDisappear { model.stop() }
    }
}

// MARK: - Hydration check

final class HydrationModel: FrameModel {
    @Published var phase = 0          // 0 = show drink, 1 = sip, 2 = done
    @Published var label = ""
    private var held = 0
    override init() { super.init(); interval = 0.4 }
    override func process(_ pb: CVPixelBuffer) {
        let labels = VX.classify(pb)
        let drink = labels.first { l in ["cup", "glass", "bottle", "mug", "drink", "beverage", "water"].contains { l.0.contains($0) } }
        let face = !VX.faces(pb).isEmpty
        held = (drink != nil && (face || phase == 1)) ? held + 1 : max(0, held - 1)
        onMain {
            self.label = drink.map { "\($0.0) (\(Int($0.1 * 100))%)" } ?? "no drink seen"
            if self.phase == 0, self.held >= 3 { self.phase = 1; self.held = 0 }
            else if self.phase == 1, self.held >= 6 { self.phase = 2 }
        }
    }
}

struct HydrationMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @StateObject private var model = HydrationModel()
    var body: some View {
        HStack(spacing: 16) {
            CameraBubble(size: 140)
            VStack(alignment: .leading, spacing: 8) {
                Text(model.phase == 0 ? "💧 Hold up a glass of water" : "🥤 Now take a big sip…").font(.headline)
                ProgressBar(value: Double(model.phase), total: 2).frame(width: 160)
                Text(model.label).font(.caption).opacity(0.6)
            }
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
        .onChange(of: model.phase) { _, p in if p == 2 { ctx.succeed() } }
    }
}

// MARK: - Exercise counter (pose estimation)

final class ExerciseModel: FrameModel {
    @Published var reps = 0
    @Published var status = "Get in frame"
    var kind = "squats"
    private var top: Double?
    private var down = false

    override func process(_ pb: CVPixelBuffer) {
        guard let body = VX.body(pb), let pts = try? body.recognizedPoints(.all) else { onMain { self.status = "Can't see you" }; return }
        if kind == "jacks" {
            guard let lw = pts[.leftWrist], let rw = pts[.rightWrist], let nose = pts[.nose], let ls = pts[.leftShoulder],
                  lw.confidence > 0.2, rw.confidence > 0.2, nose.confidence > 0.2 else { return }
            let up = lw.location.y > nose.location.y && rw.location.y > nose.location.y
            let low = lw.location.y < ls.location.y && rw.location.y < ls.location.y
            if up && !down { down = true }
            if low && down { down = false; onMain { self.reps += 1 } }
            onMain { self.status = up ? "Arms up!" : "Arms down" }
            return
        }
        let key: VNHumanBodyPoseObservation.JointName = kind == "pushups" ? .neck : .neck
        guard let p = pts[key] ?? pts[.nose], p.confidence > 0.2 else { onMain { self.status = "Head not visible" }; return }
        let y = Double(p.location.y)
        if top == nil || (!down && y > top!) { top = y }
        guard let t = top else { return }
        let depth = kind == "pushups" ? 0.1 : 0.15
        if !down && y < t - depth { down = true; onMain { self.status = "Down…" } }
        if down && y > t - depth * 0.3 {
            down = false
            onMain { self.reps += 1; self.status = "Up!"; Haptics.align() }
        }
    }
}

struct ExerciseMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @StateObject private var model = ExerciseModel()
    var body: some View {
        let target = ctx.store.pInt(.exercise, "count", 10)
        let kind = ctx.store.p(.exercise, "kind", "squats")
        HStack(spacing: 16) {
            CameraBubble(size: 140)
            VStack(spacing: 6) {
                Text("Do \(target) \(kind == "jacks" ? "jumping jacks" : kind == "pushups" ? "push-ups" : "squats")").font(.headline)
                Text("\(model.reps)").font(.system(size: 52, weight: .black).monospacedDigit())
                Text(model.status).font(.caption).opacity(0.7)
            }
        }
        .onAppear { model.kind = kind; model.start() }
        .onDisappear { model.stop() }
        .onChange(of: model.reps) { _, r in if r >= target { ctx.succeed() } }
    }
}

// MARK: - Rock, paper, scissors

struct RPSMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @StateObject private var model = HandModel()
    @State private var you = 0
    @State private var mac = 0
    @State private var countdown: Int?
    @State private var result = "Best of three. Show ✊ ✋ or ✌️ on 'Shoot!'"
    @State private var macPick = ""

    var body: some View {
        HStack(spacing: 16) {
            CameraBubble(size: 130)
            VStack(spacing: 8) {
                Text("You \(you) – \(mac) Mac").font(.title2.bold().monospacedDigit())
                if let c = countdown { Text(c > 0 ? "\(c)" : "Shoot!").font(.largeTitle.bold()) } else { Text(macPick).font(.system(size: 40)) }
                Text(result).font(.caption).multilineTextAlignment(.center).frame(width: 190)
                if countdown == nil { Button("Play round", action: round).buttonStyle(CardButtonStyle(prominent: true)) }
            }
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }

    private func round() {
        countdown = 3
        for k in 1...3 { ctx.later(Double(k) * 0.7) { countdown = 3 - k } }
        ctx.later(2.4) {
            countdown = nil
            let picks = ["rock", "paper", "scissors"]
            let m = picks.randomElement()!
            macPick = ["rock": "✊", "paper": "🖐️", "scissors": "✌️"][m]!
            let y: String? = { switch model.sign { case .fist: return "rock"; case .open: return "paper"; case .peace: return "scissors"; default: return nil } }()
            guard let y else { result = "Couldn't see your hand. Try again."; return }
            if y == m { result = "Draw!" }
            else if (y == "rock" && m == "scissors") || (y == "paper" && m == "rock") || (y == "scissors" && m == "paper") { you += 1; result = "You win the round!" }
            else { mac += 1; result = "Mac wins the round." }
            if you == 2 { ctx.succeed(UnlockOutcome(profileHint: model.chirality)) }
            if mac == 2 { you = 0; mac = 0; ctx.fail("The Mac beat you. New match!", attempt: false) }
        }
    }
}
