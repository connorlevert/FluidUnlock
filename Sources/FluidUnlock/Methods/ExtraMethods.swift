import SwiftUI
import AppKit
import IOKit.ps

// MARK: - Short/long code timing (shared by Shadow Code and Charger Rhythm)

/// Turns on/off events into a code: a short "on" is ".", a long one "-". Submits after `idle` seconds off.
final class PulseCode {
    let dashAfter: Double
    let idle: Double
    private(set) var built = ""
    private(set) var isOn = false
    private(set) var onSince = Date()
    private var lastEvent = Date()
    init(dashAfter: Double, idle: Double) { self.dashAfter = dashAfter; self.idle = idle }

    /// Feed the current state. Returns a finished code when the user has gone quiet.
    func update(_ on: Bool, now: Date = Date()) -> String? {
        if on != isOn {
            if isOn { built += now.timeIntervalSince(onSince) < dashAfter ? "." : "-"; lastEvent = now }
            isOn = on
            if on { onSince = now }
        }
        if !isOn, !built.isEmpty, now.timeIntervalSince(lastEvent) > idle {
            let c = built; built = ""; return c
        }
        return nil
    }
    func reset() { built = ""; lastEvent = Date() }
}

/// Dots and dashes as big glyphs.
struct PulseCodeText: View {
    var code: String
    var body: some View {
        Text(code.isEmpty ? " " : code.map { $0 == "." ? "•" : "–" }.joined(separator: " ")).font(.title.monospaced())
    }
}

// MARK: - Blink / Wink code

enum WinkToken: String, CaseIterable, Identifiable {
    case left, right, double
    var id: String { rawValue }
    var title: String {
        switch self {
        case .left: return "Left wink"
        case .right: return "Right wink"
        case .double: return "Double blink"
        }
    }
    var glyph: String {
        switch self {
        case .left: return "😉 L"
        case .right: return "R 😉"
        case .double: return "😌😌"
        }
    }
}

/// Watches both eyes. A one-eyed close is a wink; two quick full blinks are a double blink.
/// Single natural blinks are ignored.
final class WinkModel: FrameModel {
    @Published var status = "Look at the camera, eyes open (calibrating)…"
    @Published var lastSeen: WinkToken?
    @Published var eyes: (Bool, Bool) = (false, false)
    var swap = false
    var onToken: ((WinkToken) -> Void)?
    private var baseL: [Double] = [], baseR: [Double] = []
    private var winkL = 0, winkR = 0, both = 0
    private var lastBlink = Date.distantPast
    override init() { super.init(); interval = 0.04 }

    override func process(_ pb: CVPixelBuffer) {
        guard let f = VX.faces(pb, landmarks: true).max(by: { $0.boundingBox.width < $1.boundingBox.width }), let m = FaceMetrics(f) else {
            onMain { self.status = "No face found" }; return
        }
        var l = m.leftEye, r = m.rightEye
        if swap { Swift.swap(&l, &r) }
        if baseL.count < 12 {
            baseL.append(l); baseR.append(r)
            if baseL.count == 12 { onMain { self.status = "Ready — wink or double blink" } }
            return
        }
        let bl = baseL.reduce(0, +) / Double(baseL.count), br = baseR.reduce(0, +) / Double(baseR.count)
        let lc = l < bl * 0.6, rc = r < br * 0.6
        onMain { self.eyes = (lc, rc) }
        if lc && rc { both += 1 }
        else if lc { winkL += 1 }
        else if rc { winkR += 1 }
        else {
            // Eyes open again: decide what that closure was.
            var token: WinkToken?
            if winkL >= 2 && winkL > both { token = .left }
            else if winkR >= 2 && winkR > both { token = .right }
            else if both >= 1 {
                let now = Date()
                if now.timeIntervalSince(lastBlink) < 0.9 { token = .double; lastBlink = .distantPast } else { lastBlink = now }
            }
            winkL = 0; winkR = 0; both = 0
            // Slowly follow lighting / distance changes while eyes are open.
            baseL.append(l); baseR.append(r)
            if baseL.count > 40 { baseL.removeFirst(); baseR.removeFirst() }
            if let token {
                onMain { self.lastSeen = token; self.status = "Seen: \(token.title)"; self.onToken?(token) }
            }
        }
    }
}

struct WinkCodeMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @StateObject private var model = WinkModel()
    @State private var progress = 0
    @State private var entered: [WinkToken] = []
    @State private var sequence: [WinkToken] = []
    var body: some View {
        HStack(spacing: 16) {
            CameraBubble(size: 140)
            VStack(alignment: .leading, spacing: 8) {
                Text("Wink your code").font(.headline)
                Text(model.status).font(.callout).opacity(0.8)
                HStack(spacing: 10) {
                    eye("L", model.eyes.0); eye("R", model.eyes.1)
                }
                SecretChips(count: sequence.count, progress: progress)
            }
        }
        .onAppear {
            sequence = ctx.store.p(.winkCode, "template", "left,double,right").split(separator: ",").compactMap { WinkToken(rawValue: String($0)) }
            if sequence.isEmpty { sequence = [.left, .right] }
            model.swap = ctx.store.pBool(.winkCode, "swap", false)
            // Collect a full sequence, then check it; only the count is shown.
            model.onToken = { t in
                entered.append(t)
                progress = entered.count
                Haptics.align()
                guard entered.count >= sequence.count else { return }
                let ok = entered == sequence
                entered = []; progress = 0
                if ok { ctx.succeed() } else { ctx.fail("Wrong wink code", attempt: true) }
            }
            model.start()
        }
        .onDisappear { model.stop() }
    }
    private func eye(_ s: String, _ closed: Bool) -> some View {
        Label(s, systemImage: closed ? "eye.slash.fill" : "eye.fill").font(.caption.monospaced()).opacity(closed ? 1 : 0.5)
    }
}

/// Live test in Settings: shows what the camera reads so you can check left/right.
struct WinkLivePreview: View {
    @EnvironmentObject var store: SettingsStore
    @StateObject private var model = WinkModel()
    @State private var log: [WinkToken] = []
    @State private var on = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Test with the camera", isOn: $on)
            if on {
                Text(model.status).foregroundStyle(.secondary)
                Text(log.isEmpty ? "Nothing yet" : log.map(\.title).joined(separator: " → "))
            }
        }
        .onChange(of: on) { _, v in
            if v { model.swap = store.pBool(.winkCode, "swap", false); model.onToken = { t in log = Array((log + [t]).suffix(6)) }; model.start() } else { model.stop() }
        }
        .onDisappear { model.stop() }
    }
}

// MARK: - Shadow code (cover the camera)

final class CoverModel: FrameModel {
    @Published var covered = false
    @Published var code = ""
    @Published var level = 1.0
    var onCode: ((String) -> Void)?
    private let pulse = PulseCode(dashAfter: 0.7, idle: 2.0)
    private var base = 0.0
    private var warmup = 0
    private var pending = 0
    private var state = false
    override init() { super.init(); interval = 0.04 }

    override func process(_ pb: CVPixelBuffer) {
        let l = VX.luminance(pb)
        if warmup < 20 { warmup += 1; base = warmup == 1 ? l : base + (l - base) / Double(warmup); return }
        let rel = l / max(base, 0.02)
        // Hysteresis so a half-covered lens doesn't flicker.
        let want = state ? rel < 0.55 : rel < 0.3
        if want != state { pending += 1; if pending >= 2 { state = want; pending = 0 } } else { pending = 0 }
        if !state { base += (l - base) * 0.03 }
        // Covered for ages = not a code (laptop closed, hand resting). Start over.
        if state, Date().timeIntervalSince(pulse.onSince) > 5 { pulse.reset() }
        let done = pulse.update(state)
        let c = pulse.built, s = state, lv = min(1, rel)
        onMain {
            self.covered = s; self.code = c; self.level = lv
            if let done { self.onCode?(done) }
        }
    }
}

struct CoverCodeMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @StateObject private var model = CoverModel()
    var body: some View {
        HStack(spacing: 16) {
            CameraBubble(size: 130)
            VStack(alignment: .leading, spacing: 8) {
                Text("Cover the camera in your pattern").font(.headline)
                Text("quick cover = dot, hold ¾ s = dash").font(.caption).opacity(0.7)
                HStack(spacing: 8) {
                    Image(systemName: model.covered ? "hand.raised.fill" : "sun.max.fill")
                        .foregroundStyle(model.covered ? Color.white : Color.yellow).frame(width: 20)
                    ProgressBar(value: model.level).frame(width: 140)
                }
                PulseCodeText(code: model.code)
            }
        }
        .onAppear {
            model.onCode = { c in
                if c == ctx.store.p(.coverCode, "template") { ctx.succeed() } else { ctx.fail("Wrong shadow code (\(c))") }
            }
            model.start()
        }
        .onDisappear { model.stop() }
    }
}

// MARK: - Charger plug rhythm

enum PowerState {
    /// True when the Mac is running on the charger (MagSafe or USB-C).
    static var onCharger: Bool {
        guard let snap = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(snap)?.takeUnretainedValue() else { return false }
        return (type as String) == "AC Power"
    }
}

struct ChargerRhythmMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var plugged = PowerState.onCharger
    @State private var code = ""
    @State private var pulse = PulseCode(dashAfter: 2.0, idle: 3.0)
    @State private var ignoreFirst = false
    private let timer = Timer.publish(every: 0.15, on: .main, in: .common).autoconnect()

    private var mode: String { ctx.store.p(.chargerRhythm, "mode", "rhythm") }

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: plugged ? "powerplug.fill" : "powerplug")
                .font(.system(size: 46)).foregroundStyle(plugged ? Color.green : Color.white.opacity(0.6))
                .symbolEffect(.bounce, value: plugged)
            Text(plugged ? "Charger connected" : "On battery").font(.headline)
            if mode == "state" {
                let target = ctx.store.pInt(.chargerRhythm, "level", 50)
                Text("Plug in the charger with the battery above \(target)%").font(.callout).opacity(0.8)
                Text("Battery \(SystemInfo.batteryPercent.map { "\($0)%" } ?? "—")").font(.caption.monospacedDigit())
            } else {
                Text("Plug and unplug in your rhythm — quick plug = dot, leave it 2 s = dash").font(.caption).opacity(0.7)
                PulseCodeText(code: code)
            }
        }
        .onAppear {
            // Already plugged in: that first unplug isn't part of the code.
            ignoreFirst = plugged
            _ = pulse.update(false)
        }
        .onReceive(timer) { _ in
            plugged = PowerState.onCharger
            if mode == "state" {
                if plugged, (SystemInfo.batteryPercent ?? 0) >= ctx.store.pInt(.chargerRhythm, "level", 50) { ctx.succeed() }
                return
            }
            if ignoreFirst { if !plugged { ignoreFirst = false }; return }
            let done = pulse.update(plugged)
            code = pulse.built
            if let done {
                if done == ctx.store.p(.chargerRhythm, "template") { ctx.succeed() } else { ctx.fail("Wrong plug rhythm (\(done))") }
            }
        }
    }
}

// MARK: - Word Guess (Wordle-style)

enum WordBank {
    static let answers = """
    apple brave chair dance eagle flame grape house input jelly knife lemon magic night ocean piano queen river stone tiger \
    umbra vivid whale xenon yacht zebra bacon cloud dream earth frost ghost happy irony joker koala laser mango noble olive \
    pearl quilt robot sugar toast unity vapor water youth zesty alarm beach candy daisy elbow fairy giant honey igloo juice \
    kayak lunar medal nurse orbit pizza quiet radio salad table ultra vocal wheat young blaze crisp drift ember flint glove \
    hatch ivory jumbo karma latch maple nerdy oasis plaza quest raven shine thump urban vault wrist yeast angle bloom crane \
    delta event flock grind heart index joint knelt lucky mirth north opera pride quart roast swirl trail unzip venom witty \
    sunny storm spice smile sleep shark scale rainy proud plant panda music mouse movie metal light laugh kites jolly lodge
    """.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init).filter { $0.count == 5 }

    /// Real-word check with the system dictionary. If the checker isn't available, any 5 letters are allowed.
    static func isWord(_ w: String) -> Bool {
        if answers.contains(w) { return true }
        let r = NSSpellChecker.shared.checkSpelling(of: w, startingAt: 0)
        return r.location == NSNotFound
    }
}

enum LetterMark { case none, absent, present, correct }

struct WordleMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @Environment(\.theme) var theme
    @State private var answer = WordBank.answers.randomElement()!
    @State private var guesses: [String] = []
    @State private var current = ""
    @State private var shake = false

    var body: some View {
        HStack(alignment: .center, spacing: 22) {
            VStack(spacing: 4) {
                ForEach(0..<6, id: \.self) { row in
                    HStack(spacing: 4) {
                        ForEach(0..<5, id: \.self) { col in tile(row, col) }
                    }
                    .offset(x: shake && row == guesses.count ? 6 : 0)
                }
            }
            keyboard
        }
    }

    private func letters(_ row: Int) -> [Character] {
        if row < guesses.count { return Array(guesses[row]) }
        if row == guesses.count { return Array(current) }
        return []
    }

    private func tile(_ row: Int, _ col: Int) -> some View {
        let ls = letters(row)
        let ch = col < ls.count ? String(ls[col]).uppercased() : ""
        let mark = row < guesses.count ? Self.marks(guesses[row], answer)[col] : .none
        return Text(ch).font(.system(size: 18, weight: .bold, design: .rounded))
            .frame(width: 34, height: 34)
            .background(color(mark), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.white.opacity(mark == .none ? (ch.isEmpty ? 0.15 : 0.45) : 0), lineWidth: 1.5))
    }

    private func color(_ m: LetterMark) -> Color {
        switch m {
        case .none: return .clear
        case .absent: return Color.white.opacity(0.14)
        case .present: return Color(red: 0.8, green: 0.65, blue: 0.15)
        case .correct: return Color(red: 0.3, green: 0.65, blue: 0.3)
        }
    }

    /// Untried keys are light; letters not in the word go dark grey with faded text.
    private func keyColor(_ m: LetterMark?) -> Color {
        switch m {
        case .absent: return Color(white: 0.12)
        case .present, .correct: return color(m!)
        default: return Color.white.opacity(0.22)
        }
    }

    private var keyMarks: [Character: LetterMark] {
        var d: [Character: LetterMark] = [:]
        func rank(_ m: LetterMark) -> Int { [.none: 0, .absent: 1, .present: 2, .correct: 3][m] ?? 0 }
        for g in guesses {
            for (c, m) in zip(g, Self.marks(g, answer)) where rank(m) > rank(d[c] ?? .none) { d[c] = m }
        }
        return d
    }

    private var keyboard: some View {
        let rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
        let km = keyMarks
        return VStack(spacing: 5) {
            ForEach(rows, id: \.self) { r in
                HStack(spacing: 4) {
                    if r == "zxcvbnm" { key("⏎", 44) { submit() } }
                    ForEach(Array(r), id: \.self) { c in
                        key(String(c).uppercased(), 26, mark: km[c]) { if current.count < 5 { current.append(c) } }
                    }
                    if r == "zxcvbnm" { key("⌫", 40) { if !current.isEmpty { current.removeLast() } } }
                }
            }
        }
        .font(.system(size: 13, weight: .semibold))
    }

    private func key(_ label: String, _ w: CGFloat, mark: LetterMark? = nil, _ action: @escaping () -> Void) -> some View {
        Button { action(); Synth.shared.click() } label: {
            Text(label).frame(width: w, height: 32)
                .foregroundStyle(mark == .absent ? Color.white.opacity(0.35) : Color.white)
                .background(keyColor(mark), in: RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.hit)
    }

    private func submit() {
        guard current.count == 5 else { nudge(); return }
        guard WordBank.isWord(current) else { ctx.fail("Not in the word list", attempt: false); nudge(); return }
        guesses.append(current)
        let g = current
        current = ""
        if g == answer { Haptics.align(); ctx.later(0.6) { ctx.succeed() }; return }
        if guesses.count >= 6 {
            ctx.fail("It was \(answer.uppercased()). New word!", attempt: false)
            ctx.later(1.2) { guesses = []; answer = WordBank.answers.randomElement()! }
        }
    }

    private func nudge() {
        withAnimation(.default.repeatCount(3, autoreverses: true).speed(4)) { shake = true }
        ctx.later(0.3) { shake = false }
    }

    /// Standard Wordle colouring, handling repeated letters.
    static func marks(_ guess: String, _ answer: String) -> [LetterMark] {
        let g = Array(guess), a = Array(answer)
        var res = [LetterMark](repeating: .absent, count: 5)
        var left: [Character: Int] = [:]
        for i in 0..<5 { if g[i] == a[i] { res[i] = .correct } else { left[a[i], default: 0] += 1 } }
        for i in 0..<5 where res[i] != .correct {
            if let n = left[g[i]], n > 0 { res[i] = .present; left[g[i]] = n - 1 }
        }
        return res
    }
}

// MARK: - Minesweeper

struct MinesweeperMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @Environment(\.theme) var theme
    @State private var n = 8
    @State private var mineCount = 10
    @State private var mines: Set<Int> = []
    @State private var open: Set<Int> = []
    @State private var flags: Set<Int> = []
    @State private var flagMode = false
    @State private var boom: Int?
    @State private var started = false

    var body: some View {
        let cell = min(30, 300 / CGFloat(n))
        HStack(alignment: .center, spacing: 18) {
            VStack(spacing: 2) {
                ForEach(0..<n, id: \.self) { r in
                    HStack(spacing: 2) {
                        ForEach(0..<n, id: \.self) { c in tile(r * n + c, size: cell) }
                    }
                }
            }
            .padding(6)
            .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 12) {
                Label("\(max(0, mineCount - flags.count))", systemImage: "flag.fill").font(.title3.monospacedDigit())
                Button { flagMode.toggle(); Synth.shared.click() } label: {
                    Label(flagMode ? "Flagging" : "Digging", systemImage: flagMode ? "flag.fill" : "hand.point.up.left.fill")
                        .frame(width: 110, height: 32)
                        .background(flagMode ? Color.orange.opacity(0.8) : Color.white.opacity(0.15), in: Capsule())
                }
                .buttonStyle(.hit)
                Text("Clear every safe square").font(.caption).opacity(0.7)
            }
        }
        .onAppear(perform: reset)
    }

    private func tile(_ i: Int, size: CGFloat) -> some View {
        let isOpen = open.contains(i)
        return Button { tap(i) } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 3)
                    .fill(isOpen ? (i == boom ? Color.red.opacity(0.8) : Color.white.opacity(0.06)) : Color.white.opacity(0.22))
                if isOpen {
                    if mines.contains(i) { Text("💣").font(.system(size: size * 0.55)) }
                    else if let k = Optional(count(i)), k > 0 {
                        Text("\(k)").font(.system(size: size * 0.55, weight: .heavy, design: .rounded)).foregroundStyle(numberColor(k))
                    }
                } else if flags.contains(i) {
                    Image(systemName: "flag.fill").font(.system(size: size * 0.45)).foregroundStyle(.orange)
                }
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(.hit)
    }

    private func numberColor(_ k: Int) -> Color {
        [Color(red: 0.4, green: 0.7, blue: 1), .green, Color(red: 1, green: 0.4, blue: 0.4), Color(red: 0.7, green: 0.5, blue: 1),
         .orange, .cyan, .pink, .white][min(k, 8) - 1]
    }

    private func neighbours(_ i: Int) -> [Int] {
        let r = i / n, c = i % n
        var out: [Int] = []
        for dr in -1...1 { for dc in -1...1 where !(dr == 0 && dc == 0) {
            let rr = r + dr, cc = c + dc
            if rr >= 0, rr < n, cc >= 0, cc < n { out.append(rr * n + cc) }
        } }
        return out
    }

    private func count(_ i: Int) -> Int { neighbours(i).filter { mines.contains($0) }.count }

    private func reset() {
        n = max(5, min(16, ctx.store.pInt(.minesweeper, "size", 8)))
        mineCount = max(1, min(n * n - 9, ctx.store.pInt(.minesweeper, "mines", 10)))
        mines = []; open = []; flags = []; boom = nil; started = false; flagMode = false
    }

    private func tap(_ i: Int) {
        guard boom == nil, !open.contains(i) else { return }
        Synth.shared.click()
        if flagMode {
            if flags.contains(i) { flags.remove(i) } else { flags.insert(i) }
            return
        }
        guard !flags.contains(i) else { return }
        if !started {
            // First click is always safe, and opens an area.
            let safe = Set([i] + neighbours(i))
            mines = Set((0..<(n * n)).filter { !safe.contains($0) }.shuffled().prefix(mineCount))
            started = true
        }
        if mines.contains(i) {
            boom = i
            open.formUnion(mines)
            Haptics.failure()
            ctx.fail("💥 Boom! New minefield…", attempt: false)
            ctx.later(1.4) { reset() }
            return
        }
        // Flood-fill empty squares.
        var stack = [i]
        while let j = stack.popLast() {
            guard !open.contains(j), !flags.contains(j) else { continue }
            open.insert(j)
            if count(j) == 0 { stack.append(contentsOf: neighbours(j).filter { !open.contains($0) }) }
        }
        if open.count == n * n - mines.count {
            Haptics.align()
            flags = mines
            ctx.later(0.4) { ctx.succeed() }
        }
    }
}
