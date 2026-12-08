import SwiftUI

// MARK: - Hold to Unlock / Click to Unlock
// Both share one set of looks (PressFace): Hold fills while you hold; Click fills in one quick sweep.

enum PressVerb { case hold, click, key }

struct HoldMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @Environment(\.methodSkin) var skin
    @State private var progress = 0.0
    @State private var holding = false
    @State private var done = false
    private let tick = 1.0 / 60
    private let timer = Timer.publish(every: 1.0 / 60, on: .main, in: .common).autoconnect()

    var body: some View {
        PressFace(skin: skin, verb: .hold, progress: progress, active: holding)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in if !holding { holding = true; Haptics.tap() } }
                .onEnded { _ in holding = false })
            .onReceive(timer) { _ in
                guard !done else { return }
                let secs = UnlockEngine.shared.themeTest != nil || UnlockEngine.demoMode ? 2.5 : ctx.store.pDouble(.holdToUnlock, "seconds", 3)
                progress = holding ? min(1, progress + tick / max(0.1, secs)) : max(0, progress - tick * 1.5)
                if progress >= 1 { done = true; ctx.succeed() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .fluidDemo)) { n in
                if let c = n.object as? String, c.hasPrefix("press:") { holding = c == "press:1" }
            }
    }
}

struct AnyKeyMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @Environment(\.methodSkin) var skin
    @State private var progress = 0.0
    @State private var active = false
    @State private var done = false

    var body: some View {
        PressFace(skin: skin, verb: .click, progress: progress, active: active)
            .contentShape(Rectangle())
            .onTapGesture(perform: press)
            .onReceive(NotificationCenter.default.publisher(for: .fluidDemo)) { n in if n.object as? String == "click" { press() } }
    }
    private func press() {
        guard !done else { return }
        done = true
        active = true
        Haptics.tap()
        withAnimation(.easeInOut(duration: 0.5)) { progress = 1 }
        ctx.later(0.55) { ctx.succeed() }
    }
}

/// The look of a Hold / Click method for a given skin.
struct PressFace: View {
    var skin: String
    var verb: PressVerb
    var progress: Double
    var active: Bool
    @Environment(\.theme) var theme

    private var caption: String {
        if progress >= 1 { return "Unlocked" }
        switch verb {
        case .hold: return active ? "Keep holding…" : "Press and hold"
        case .click: return active ? "Unlocking…" : "Click to unlock"
        case .key: return active ? "Verifying key…" : "Insert your USB key"
        }
    }

    var body: some View {
        if let era = Era(skin: skin), verb == .key, EraKeyBar.styled.contains(era) {
            EraKeyBar(era: era, progress: progress, active: active, caption: caption)
        } else if let era = Era(skin: skin) {
            EraPress(era: era, verb: verb, progress: progress, active: active, caption: caption)
        } else {
            switch skin {
            case "fingerprint": FingerprintPress(progress: progress, active: active)
            case "scanner": ScannerRingsPress(progress: progress, active: active, caption: caption, accent: theme.accent)
            case "radar": RadarPress(progress: progress, active: active, caption: caption, accent: theme.accent)
            case "orb": OrbPress(progress: progress, active: active, caption: caption, accent: theme.accent)
            case "heartbeat": HeartbeatPress(progress: progress, active: active, caption: caption, accent: theme.accent)
            case "nuke": NukePress(verb: verb, progress: progress, active: active)
            default:
                VStack(spacing: 10) {
                    ZStack {
                        ProgressRing(progress: progress, lineWidth: 10).frame(width: 130, height: 130)
                        Image(systemName: progress >= 1 || active ? "lock.open.fill" : verb == .hold ? "hand.point.up.left.fill" : verb == .key ? "key.horizontal.fill" : "cursorarrow.click")
                            .font(.system(size: 40))
                            .contentTransition(.symbolEffect(.replace))
                    }
                    Text(caption).font(.callout)
                }
            }
        }
    }
}

/// Ring that follows `progress` smoothly.
private struct SmoothRing: View {
    var progress: Double
    var color: Color
    var width: CGFloat = 8
    var track: Color = .white.opacity(0.15)
    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: width)
            Circle().trim(from: 0, to: progress).stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round)).rotationEffect(.degrees(-90))
        }
    }
}

// MARK: Era looks

private struct EraPress: View {
    var era: Era
    var verb: PressVerb
    var progress: Double
    var active: Bool
    var caption: String

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                SmoothRing(progress: progress, color: ringColor, width: 8, track: era == .retro ? Color(white: 0.5) : .white.opacity(0.15))
                    .frame(width: 156, height: 156)
                    .shadow(color: era == .aero || era == .ios26 || era == .hacker ? era.tint.opacity(0.7) : .clear, radius: 6)
                if era == .ios6 {
                    HomeButton(pressed: active)
                } else {
                    EraKey(era: era, label: "", symbol: progress >= 1 || active ? "lock.open.fill" : "lock.fill", role: .primary,
                           size: era.mono ? 88 : 110)
                        .scaleEffect(active ? 0.94 : 1)
                        .animation(.spring(duration: 0.25), value: active)
                }
            }
            Text(text)
                .font(era.mono ? .system(size: 15, weight: .bold, design: .monospaced)
                      : era == .ios6 ? .system(size: 16, weight: .bold) : .system(size: 15, weight: era == .ios7 ? .light : .medium))
                .foregroundStyle(era == .hacker ? Era.hackerGreen : .white)
                .shadow(color: era == .ios6 ? .black.opacity(0.7) : .clear, radius: 0, y: -1)
        }
    }

    private var ringColor: Color { era == .ios6 ? Color(white: 0.85) : era.tint }

    private var text: String {
        switch era {
        case .hacker:
            if progress >= 1 { return "ACCESS GRANTED" }
            if active { return verb == .hold ? "BRUTE-FORCING… \(Int(progress * 100))%" : verb == .key ? "DECRYPTING KEY… \(Int(progress * 100))%" : "INJECTING PAYLOAD…" }
            return verb == .hold ? "HOLD TO BREACH" : verb == .key ? "INSERT KEY" : "CLICK TO BREACH"
        case .ios6:
            if progress >= 1 { return "Unlocked" }
            if verb == .key { return caption }
            return verb == .hold ? (active ? "Keep holding…" : "Hold the Home button") : "Press the Home button"
        default:
            return caption
        }
    }
}

/// iPhone 4-era Home button: black glass dish with the rounded-square icon.
private struct HomeButton: View {
    var pressed: Bool
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Color(white: 0.22), Color(white: 0.04)], center: UnitPoint(x: 0.5, y: 0.25), startRadius: 2, endRadius: 80))
            Circle().stroke(LinearGradient(colors: [Color(white: 0.55), Color(white: 0.1), Color(white: 0.35)], startPoint: .top, endPoint: .bottom), lineWidth: 3)
            RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.white.opacity(0.75), lineWidth: 2.5).frame(width: 36, height: 36)
            // Concave dish highlight along the bottom edge.
            Circle().trim(from: 0.15, to: 0.35).stroke(Color.white.opacity(0.18), lineWidth: 2).padding(6)
        }
        .frame(width: 118, height: 118)
        .scaleEffect(pressed ? 0.95 : 1)
        .brightness(pressed ? -0.05 : 0)
        .animation(.spring(duration: 0.2), value: pressed)
    }
}

// MARK: Fingerprint

private struct FingerprintPress: View {
    var progress: Double
    var active: Bool
    private let red = Color(red: 1, green: 0.3, blue: 0.35)
    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle().fill(Color.black.opacity(0.5)).frame(width: 150, height: 150)
                Image(systemName: "touchid").font(.system(size: 92, weight: .thin)).foregroundStyle(.white.opacity(0.25))
                Image(systemName: "touchid").font(.system(size: 92, weight: .thin)).foregroundStyle(red)
                    .mask(alignment: .bottom) { Rectangle().frame(height: 150 * progress) }
                    .shadow(color: red.opacity(active ? 0.8 : 0), radius: 10)
                // Scan line sweeping up and down while scanning.
                if active && progress < 1 {
                    TimelineView(.animation) { t in
                        let y = sin(t.date.timeIntervalSinceReferenceDate * 4) * 55
                        Capsule().fill(red.opacity(0.8)).frame(width: 110, height: 2).shadow(color: red, radius: 6).offset(y: y)
                    }
                }
                Circle().stroke(red.opacity(0.7), lineWidth: 2).frame(width: 150, height: 150)
            }
            Text(progress >= 1 ? "Match" : active ? "Scanning…" : "Rest your finger").font(.callout.monospaced())
        }
    }
}

// MARK: Scanner rings — rings spinning on different axes around the centre

private struct ScannerRingsPress: View {
    var progress: Double
    var active: Bool
    var caption: String
    var accent: Color
    @State private var clock = PhaseClock(4, snap: 360)
    var body: some View {
        VStack(spacing: 14) {
            TimelineView(.animation) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                let boost = 1 + progress * 1.5
                let a = clock.step(t, active: active, rates: [28 * boost, -36 * boost, 44 * boost, -22 * boost])
                ZStack {
                    SmoothRing(progress: progress, color: accent, width: 4, track: .white.opacity(0.08)).frame(width: 186, height: 186)
                    ring(150, 3, accent).rotation3DEffect(.degrees(a[0]), axis: (x: 1, y: 0, z: 0), perspective: 0.4)
                    ring(132, 2.5, accent.opacity(0.85)).rotation3DEffect(.degrees(a[1]), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
                    ring(114, 2, .white.opacity(0.8)).rotation3DEffect(.degrees(a[2]), axis: (x: 1, y: 1, z: 0), perspective: 0.4)
                    ring(96, 1.5, accent.opacity(0.6)).rotation3DEffect(.degrees(a[3]), axis: (x: 1, y: -1, z: 0.3), perspective: 0.4)
                    Circle().fill(RadialGradient(colors: [accent.opacity(0.35 + progress * 0.5), .clear], center: .center, startRadius: 0, endRadius: 46))
                        .frame(width: 92, height: 92)
                        .scaleEffect(1 + 0.06 * sin(t * 4) * clock.energy)
                    Image(systemName: progress >= 1 ? "lock.open.fill" : "touchid").font(.system(size: 40, weight: .light))
                        .foregroundStyle(.white)
                }
                .frame(width: 200, height: 200)
            }
            Text(caption).font(.callout.monospaced())
        }
    }
    private func ring(_ d: CGFloat, _ w: CGFloat, _ c: Color) -> some View {
        Circle().trim(from: 0.04, to: 0.9).stroke(c, style: StrokeStyle(lineWidth: w, lineCap: .round)).frame(width: d, height: d)
    }
}

/// Angles that only advance while `active`. When released they ease back to rest
/// (the nearest multiple of `snap`, or simply stop with `keepGoing`), and `energy` fades 0…1.
final class PhaseClock {
    private var last: Double?
    private(set) var phases: [Double]
    private(set) var energy = 0.0
    let snap: Double?
    let keepGoing: Bool
    init(_ n: Int, snap: Double? = nil, keepGoing: Bool = false) { phases = Array(repeating: 0, count: n); self.snap = snap; self.keepGoing = keepGoing }
    func step(_ t: Double, active: Bool, rates: [Double]) -> [Double] {
        let dt = min(max(t - (last ?? t), 0), 0.1)
        last = t
        energy += ((active ? 1 : 0) - energy) * min(1, dt * 5)
        for i in phases.indices {
            if active { phases[i] += rates[i] * dt }
            else if let snap {
                let target = (phases[i] / snap).rounded() * snap
                phases[i] += (target - phases[i]) * min(1, dt * 4)
            } else if keepGoing, energy > 0.02 { phases[i] += rates[i] * dt * energy }
        }
        return phases
    }
}

// MARK: Radar sweep

private struct RadarPress: View {
    var progress: Double
    var active: Bool
    var caption: String
    var accent: Color
    var body: some View {
        VStack(spacing: 14) {
            TimelineView(.animation) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                let angle = t * (active ? 360 : 120)
                ZStack {
                    Circle().fill(Color.black.opacity(0.45))
                    ForEach([0.33, 0.66, 1.0], id: \.self) { k in Circle().stroke(accent.opacity(0.35), lineWidth: 1).scaleEffect(k) }
                    Rectangle().fill(accent.opacity(0.3)).frame(width: 1)
                    Rectangle().fill(accent.opacity(0.3)).frame(height: 1)
                    // Locked-on area grows with progress.
                    Wedge(fraction: progress).fill(accent.opacity(0.25))
                    // Sweep beam with a fading tail.
                    Circle().fill(AngularGradient(colors: [accent.opacity(0), accent.opacity(0.7)], center: .center,
                                                  startAngle: .degrees(-150), endAngle: .degrees(-90)))
                        .mask(Wedge(fraction: 60.0 / 360, start: -60))
                        .rotationEffect(.degrees(angle))
                    Circle().fill(accent).frame(width: 8, height: 8)
                        .offset(x: 48).rotationEffect(.degrees(37)).opacity(progress > 0.2 ? 1 : 0)
                    Circle().fill(accent).frame(width: 6, height: 6)
                        .offset(x: 66).rotationEffect(.degrees(210)).opacity(progress > 0.6 ? 1 : 0)
                    Circle().stroke(accent, lineWidth: 2)
                    if progress >= 1 { Image(systemName: "lock.open.fill").font(.system(size: 34)).foregroundStyle(.white) }
                }
                .frame(width: 180, height: 180)
            }
            Text(caption).font(.callout.monospaced())
        }
    }
}

/// Pie slice from `start` degrees (0 = up), covering `fraction` of the circle.
private struct Wedge: Shape {
    var fraction: Double
    var start: Double = 0
    func path(in r: CGRect) -> Path {
        Path { p in
            let c = CGPoint(x: r.midX, y: r.midY)
            p.move(to: c)
            p.addArc(center: c, radius: r.width / 2, startAngle: .degrees(start - 90), endAngle: .degrees(start - 90 + 360 * fraction), clockwise: false)
            p.closeSubpath()
        }
    }
}

// MARK: Energy orb

private struct OrbPress: View {
    var progress: Double
    var active: Bool
    var caption: String
    var accent: Color
    @State private var clock = PhaseClock(2)
    var body: some View {
        VStack(spacing: 14) {
            TimelineView(.animation) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                let ph = clock.step(t, active: active, rates: [300, 30 + progress * 200])
                let pulse = sin(ph[0] * .pi / 180) * 0.04 * clock.energy
                ZStack {
                    Circle().fill(RadialGradient(colors: [accent.opacity(0.55), .clear], center: .center, startRadius: 10, endRadius: 100))
                        .scaleEffect(0.75 + progress * 0.45 + pulse)
                    Circle().fill(RadialGradient(colors: [.white, accent, accent.opacity(0.2)], center: UnitPoint(x: 0.42, y: 0.38), startRadius: 2, endRadius: 60))
                        .frame(width: 96 + progress * 30, height: 96 + progress * 30)
                        .shadow(color: accent, radius: 10 + progress * 20)
                        .scaleEffect(1 + pulse)
                    // Sparks orbiting faster as it charges.
                    ForEach(0..<8, id: \.self) { i in
                        Circle().fill(.white.opacity(0.9)).frame(width: 5, height: 5)
                            .offset(x: 80 + 6 * sin(ph[1] / 20 + Double(i)) * clock.energy)
                            .rotationEffect(.degrees(Double(i) * 45 + ph[1]))
                    }
                    SmoothRing(progress: progress, color: .white.opacity(0.85), width: 3, track: .clear).frame(width: 190, height: 190)
                }
                .frame(width: 200, height: 200)
            }
            Text(caption).font(.callout)
        }
    }
}

// MARK: Heartbeat (ECG)

private struct HeartbeatPress: View {
    var progress: Double
    var active: Bool
    var caption: String
    var accent: Color
    @State private var clock = PhaseClock(1, keepGoing: true)
    var body: some View {
        VStack(spacing: 12) {
            TimelineView(.animation) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                let bpm = 60 + progress * 50
                // Phase in beats; only advances while pressed, so idle is a flat line.
                let beats = clock.step(t, active: active, rates: [bpm / 60 * 0.6])[0]
                let amp = clock.energy
                let beat = active ? beats.truncatingRemainder(dividingBy: 1) : 1
                VStack(spacing: 10) {
                    Image(systemName: progress >= 1 ? "heart.fill" : "heart.fill")
                        .font(.system(size: 34)).foregroundStyle(Color(red: 1, green: 0.3, blue: 0.4))
                        .scaleEffect(1 + (beat < 0.15 ? 0.18 * (1 - beat / 0.15) : 0))
                    Canvas { g, size in
                        // Grid
                        for x in stride(from: 0, through: size.width, by: 20) { g.stroke(Path { $0.move(to: CGPoint(x: x, y: 0)); $0.addLine(to: CGPoint(x: x, y: size.height)) }, with: .color(accent.opacity(0.12)), lineWidth: 1) }
                        for y in stride(from: 0, through: size.height, by: 20) { g.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) }, with: .color(accent.opacity(0.12)), lineWidth: 1) }
                        // Trace scrolling left; one beat every `period` points.
                        let period: CGFloat = 110, mid = size.height / 2
                        let shift = CGFloat(beats) * period
                        var p = Path()
                        for xi in stride(from: 0, through: size.width, by: 2) {
                            let ph = (xi + shift).truncatingRemainder(dividingBy: period) / period
                            let y: CGFloat
                            switch ph {
                            case 0.40..<0.45: y = mid + (ph - 0.40) / 0.05 * 10 * amp
                            case 0.45..<0.50: y = mid + (10 - (ph - 0.45) / 0.05 * 55) * amp
                            case 0.50..<0.56: y = mid + (-45 + (ph - 0.50) / 0.06 * 60) * amp
                            case 0.56..<0.60: y = mid + (15 - (ph - 0.56) / 0.04 * 15) * amp
                            case 0.70..<0.80: y = mid - sin((ph - 0.70) / 0.10 * .pi) * 8 * amp
                            default: y = mid
                            }
                            xi == 0 ? p.move(to: CGPoint(x: xi, y: y)) : p.addLine(to: CGPoint(x: xi, y: y))
                        }
                        g.stroke(p, with: .color(accent.opacity(0.35)), style: StrokeStyle(lineWidth: 6, lineJoin: .round))
                        g.stroke(p, with: .color(accent), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                    }
                    .frame(width: 280, height: 110)
                    .background(Color.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
                    HStack {
                        Text(active ? "\(Int(bpm)) BPM" : "-- BPM").font(.callout.monospacedDigit().weight(.semibold))
                        Spacer()
                        ProgressBar(value: progress).frame(width: 150)
                    }
                    .frame(width: 280)
                }
            }
            Text(caption).font(.callout)
        }
    }
}

// MARK: Big red button

private struct NukePress: View {
    var verb: PressVerb
    var progress: Double
    var active: Bool
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(Color(white: 0.2)).frame(width: 170, height: 170)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.yellow.opacity(0.8), style: StrokeStyle(lineWidth: 6, dash: [10, 8])))
                Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.35, blue: 0.3), Color(red: 0.6, green: 0, blue: 0)], center: .topLeading, startRadius: 5, endRadius: 120))
                    .frame(width: 120, height: 120)
                    .scaleEffect(active ? 0.93 : 1)
                    .shadow(color: .black.opacity(0.6), radius: active ? 2 : 8, y: active ? 1 : 5)
                    .animation(.spring(duration: 0.2), value: active)
                SmoothRing(progress: progress, color: .yellow, width: 6).frame(width: 150, height: 150)
            }
            Text(progress >= 1 ? "LAUNCHED" : verb == .hold ? "HOLD TO ARM" : verb == .key ? (active ? "ARMING…" : "INSERT LAUNCH KEY") : "PRESS TO LAUNCH")
                .font(.system(.callout, design: .monospaced).weight(.heavy)).foregroundStyle(.yellow)
        }
    }
}

// MARK: - USB hardware key

/// Unlocks when a registered USB device is plugged in. If it's already plugged in when the method
/// opens, waits a short (adjustable) delay first. With a theme, plays a "verifying" animation.
struct USBKeyMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @Environment(\.methodSkin) var skin
    @State private var progress = 0.0
    @State private var active = false
    @State private var status = ""
    @State private var started = false
    private let timer = Timer.publish(every: 0.4, on: .main, in: .common).autoconnect()

    private var keys: Set<String> { Set(ctx.store.p(.usbKey, "keys").split(separator: ",").map(String.init)) }
    private var present: Bool {
        if UnlockEngine.shared.themeTest != nil { return false }
        let k = keys
        return DeviceCatalog.usbDevices().contains { k.contains($0.id) }
    }

    var body: some View {
        VStack(spacing: 8) {
            if skin == "none" {
                VStack(spacing: 10) {
                    Image(systemName: "key.horizontal.fill").font(.system(size: 50)).symbolEffect(.pulse, isActive: !active)
                    Text(active ? "Key accepted" : "Insert your USB key").font(.title3)
                }
            } else {
                PressFace(skin: skin, verb: .key, progress: progress, active: active)
            }
            Text(status.isEmpty ? " " : status).font(.caption).opacity(0.7)
        }
        .contentShape(Rectangle())
        // In a theme test there's no key: click to play the animation.
        .onTapGesture { if UnlockEngine.shared.themeTest != nil { accept() } }
        .onAppear {
            if present {
                let d = ctx.store.pDouble(.usbKey, "delay", 2)
                status = d > 0 ? "Key already plugged in — unlocking in \(Int(d.rounded()))s" : ""
                ctx.later(d) { if present { accept() } else { status = "" } }
                started = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .fluidDemo)) { n in if n.object as? String == "key" { started = true; accept() } }
        .onReceive(timer) { _ in
            guard !started, present else { return }
            started = true
            accept()
        }
    }

    private func accept() {
        guard !active else { return }
        active = true
        status = ""
        Haptics.tap()
        if skin == "none" { ctx.succeed(); return }
        // Step the progress ourselves (instead of animating to 1) so themes keep showing their
        // "verifying" text the whole time; the success screen that follows says it's unlocked.
        let length = UnlockEngine.demoMode ? 1.8 : max(0.3, ctx.store.pDouble(.usbKey, "animLength", 1.5))
        let steps = max(1, Int(length * 60) - 6)
        for i in 1...steps {
            ctx.later(Double(i) / 60) {
                let x = Double(i) / Double(steps)
                progress = min(0.99, x < 0.5 ? 2 * x * x : 1 - pow(-2 * x + 2, 2) / 2)
            }
        }
        ctx.later(length) { ctx.succeed() }
    }
}

// MARK: - USB key: era progress bars

/// For the USB key, older looks read better as a period progress bar than a big button.
struct EraKeyBar: View {
    static let styled: Set<Era> = [.ios6, .aqua, .aero, .retro, .hacker]
    var era: Era
    var progress: Double
    var active: Bool
    var caption: String
    private let w: CGFloat = 300

    var body: some View {
        VStack(spacing: 16) {
            icon
            bar
            Text(text).font(font).foregroundStyle(textColor)
                .shadow(color: era == .ios6 ? .black.opacity(0.7) : .clear, radius: 0, y: -1)
        }
    }

    private var text: String {
        switch era {
        case .hacker: return active ? "DECRYPTING KEY… \(Int(progress * 100))%" : "INSERT KEY"
        case .retro: return active ? "Verifying key... \(Int(progress * 100))%" : "Please insert your key."
        default: return caption
        }
    }
    private var font: Font {
        switch era {
        case .retro, .hacker: return .system(size: 14, weight: .bold, design: .monospaced)
        case .ios6: return .system(size: 16, weight: .bold)
        case .android: return .system(size: 15, weight: .medium, design: .rounded)
        default: return .system(size: 15, weight: .medium)
        }
    }
    private var textColor: Color { era == .hacker ? Era.hackerGreen : .white }

    @ViewBuilder private var icon: some View {
        let name = active ? "lock.open.fill" : "externaldrive.fill"
        switch era {
        case .hacker:
            Text(active ? "[ KEY ]" : "[ ... ]").font(.system(size: 30, weight: .bold, design: .monospaced)).foregroundStyle(Era.hackerGreen)
        case .retro:
            Image(systemName: name).font(.system(size: 34)).foregroundStyle(.black)
                .frame(width: 64, height: 56).background(Color(white: 0.75)).overlay(RetroBevel())
        default:
            Image(systemName: name).font(.system(size: 44))
                .foregroundStyle(era == .aero ? Color(red: 0.75, green: 1, blue: 0.85) : era == .android ? Color(red: 0.55, green: 0.8, blue: 1) : .white)
                .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
        }
    }

    @ViewBuilder private var bar: some View {
        let p = max(0, min(1, progress))
        switch era {
        case .ios6:
            // UIProgressView, 2012: inset dark track, glossy blue fill.
            ZStack(alignment: .leading) {
                Capsule().fill(LinearGradient(colors: [Color(white: 0.15), Color(white: 0.35)], startPoint: .top, endPoint: .bottom))
                    .overlay(Capsule().stroke(Color.black.opacity(0.6), lineWidth: 1))
                Capsule().fill(LinearGradient(colors: [Color(red: 0.55, green: 0.75, blue: 1), Color(red: 0.15, green: 0.45, blue: 0.95), Color(red: 0.1, green: 0.35, blue: 0.85)], startPoint: .top, endPoint: .bottom))
                    .overlay(Capsule().fill(LinearGradient(colors: [.white.opacity(0.5), .clear], startPoint: .top, endPoint: .center)))
                    .frame(width: max(12, w * p))
            }
            .frame(width: w, height: 12)
            .shadow(color: .white.opacity(0.25), radius: 0, y: 1)
        case .aqua:
            // Classic Mac OS X: lickable blue capsule with moving barber-pole stripes.
            TimelineView(.animation(paused: !active)) { tl in
                let shift = CGFloat(tl.date.timeIntervalSinceReferenceDate * 30).truncatingRemainder(dividingBy: 24)
                ZStack(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [Color(white: 0.75), Color(white: 0.95)], startPoint: .top, endPoint: .bottom))
                        .overlay(Capsule().stroke(Color(white: 0.45), lineWidth: 1))
                    ZStack {
                        LinearGradient(colors: [Color(red: 0.45, green: 0.75, blue: 1), Color(red: 0.05, green: 0.4, blue: 0.9), Color(red: 0.4, green: 0.75, blue: 1)], startPoint: .top, endPoint: .bottom)
                        Canvas { g, size in
                            var x = -24 + shift
                            while x < size.width + 24 {
                                g.fill(Path { q in q.move(to: CGPoint(x: x, y: size.height)); q.addLine(to: CGPoint(x: x + 12, y: size.height)); q.addLine(to: CGPoint(x: x + 24, y: 0)); q.addLine(to: CGPoint(x: x + 12, y: 0)) }, with: .color(.white.opacity(0.22)))
                                x += 24
                            }
                        }
                        LinearGradient(colors: [.white.opacity(0.7), .clear], startPoint: .top, endPoint: .center).padding(.horizontal, 4).padding(.bottom, 8)
                    }
                    .clipShape(Capsule())
                    .frame(width: max(16, w * p))
                }
            }
            .frame(width: w, height: 16)
        case .aero:
            // Windows 7: glassy green bar with a shine sweeping across.
            TimelineView(.animation(paused: !active)) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2) / 2
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3).fill(LinearGradient(colors: [Color(white: 0.92), Color(white: 0.8)], startPoint: .top, endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(white: 0.5), lineWidth: 1))
                    ZStack(alignment: .leading) {
                        LinearGradient(colors: [Color(red: 0.6, green: 0.95, blue: 0.6), Color(red: 0.1, green: 0.75, blue: 0.2), Color(red: 0.2, green: 0.85, blue: 0.3)], startPoint: .top, endPoint: .bottom)
                        LinearGradient(colors: [.clear, .white.opacity(0.6), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 70).offset(x: CGFloat(t) * (w * p + 70) - 70)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                    .frame(width: max(6, w * p)).padding(2)
                }
            }
            .frame(width: w, height: 18)
        case .android:
            // Material linear progress indicator.
            ZStack(alignment: .leading) {
                Capsule().fill(Color(red: 0.55, green: 0.8, blue: 1).opacity(0.25))
                Capsule().fill(Color(red: 0.55, green: 0.8, blue: 1)).frame(width: max(4, w * p))
            }
            .frame(width: w, height: 4)
        case .retro:
            // Windows 95 copy dialog: sunken box with blue blocks.
            let blocks = 20
            HStack(spacing: 2) {
                ForEach(0..<blocks, id: \.self) { i in
                    Rectangle().fill(Double(i) < p * Double(blocks) ? Color(red: 0, green: 0, blue: 0.55) : .clear).frame(width: 11)
                }
            }
            .padding(4)
            .frame(width: w, height: 24, alignment: .leading)
            .background(Color(white: 0.75))
            .overlay(RetroBevel(sunken: true))
        default:
            // Hacker: ASCII bar.
            let n = 24, filled = Int((p * Double(n)).rounded())
            Text("[" + String(repeating: "#", count: filled) + String(repeating: ".", count: n - filled) + "]")
                .font(.system(size: 15, weight: .bold, design: .monospaced)).foregroundStyle(Era.hackerGreen)
        }
    }
}
