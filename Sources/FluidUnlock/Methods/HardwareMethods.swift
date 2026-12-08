import SwiftUI
import LocalAuthentication

// MARK: - Touch ID

struct TouchIDMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var status = "Touch the sensor"
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "touchid").font(.system(size: 60)).foregroundStyle(.pink)
            Text(status).font(.headline)
            Button("Try again", action: auth).font(.caption)
            Text("Tip: the native lock screen already accepts Touch ID too.").font(.caption2).opacity(0.5)
        }
        .onAppear(perform: auth)
    }
    private func auth() {
        let c = LAContext()
        var err: NSError?
        guard c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) else { status = "Touch ID unavailable"; return }
        c.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "unlock with FluidUnlock") { ok, e in
            onMain { if ok { ctx.succeed() } else { status = e?.localizedDescription ?? "Failed" } }
        }
    }
}

// MARK: - Morse

enum Morse {
    static let table: [String: Character] = [
        ".-": "A", "-...": "B", "-.-.": "C", "-..": "D", ".": "E", "..-.": "F", "--.": "G", "....": "H", "..": "I", ".---": "J",
        "-.-": "K", ".-..": "L", "--": "M", "-.": "N", "---": "O", ".--.": "P", "--.-": "Q", ".-.": "R", "...": "S", "-": "T",
        "..-": "U", "...-": "V", ".--": "W", "-..-": "X", "-.--": "Y", "--..": "Z", "-----": "0", ".----": "1", "..---": "2",
        "...--": "3", "....-": "4", ".....": "5", "-....": "6", "--...": "7", "---..": "8", "----.": "9",
    ]
    static func encode(_ s: String) -> String {
        let rev = Dictionary(uniqueKeysWithValues: table.map { ($1, $0) })
        return s.uppercased().compactMap { rev[$0] }.joined(separator: " ")
    }
}

struct MorseMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var symbol = ""
    @State private var word = ""
    @State private var downAt: Date?
    @State private var lastUp = Date()
    @State private var pressed = false
    let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    var body: some View {
        let unit = ctx.store.pDouble(.morse, "unit", 0.22)
        VStack(spacing: 8) {
            Text("Tap your word in Morse — spacebar or the pad").font(.subheadline)
            Text(ctx.store.s.showHints ? word + "▏" : String(repeating: "•", count: word.count) + "▏").font(.title.monospaced())
            Text(symbol.isEmpty ? " " : symbol).font(.title2.monospaced()).opacity(0.7)
            RoundedRectangle(cornerRadius: 18).fill(pressed ? Color.white.opacity(0.35) : Color.white.opacity(0.1))
                .frame(width: 220, height: 70)
                .overlay(Text("TAP").font(.headline).opacity(0.6))
                .gesture(DragGesture(minimumDistance: 0).onChanged { _ in if !pressed { down() } }.onEnded { _ in up(unit) })
            HStack {
                Button("Clear") { word = ""; symbol = "" }
                Button("Enter") { submit() }
            }.font(.caption)
        }
        .background(KeyCatcher(onKey: { e in
            if e.keyCode == 49, !e.isARepeat, !pressed { down() }
            if e.keyCode == 36 { submit() }
        }, onKeyUp: { e in if e.keyCode == 49 { up(unit) } }))
        .onReceive(timer) { _ in
            guard !pressed else { return }
            let gap = Date().timeIntervalSince(lastUp)
            if !symbol.isEmpty, gap > unit * 3 {
                if let c = Morse.table[symbol] { word.append(c) } else { word.append("?") }
                symbol = ""
            }
            if !word.isEmpty, symbol.isEmpty, gap > unit * 10 { submit() }
        }
    }

    private func down() {
        pressed = true; downAt = Date()
        Synth.shared.play([Note(freq: 700, dur: 0.06, wave: .sine, vol: 0.2)])
    }

    private func up(_ unit: Double) {
        guard let d = downAt else { return }
        pressed = false
        symbol += Date().timeIntervalSince(d) < unit * 2 ? "." : "-"
        lastUp = Date()
        downAt = nil
    }

    private func submit() {
        if !symbol.isEmpty, let c = Morse.table[symbol] { word.append(c); symbol = "" }
        guard !word.isEmpty else { return }
        let w = word; word = ""
        if ctx.store.checkSecret(.morse, "secret", w.uppercased()) { ctx.succeed() } else { ctx.fail("Wrong word") }
    }
}

// MARK: - Konami

struct KonamiMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var entered: [String] = []
    private let code = ["↑", "↑", "↓", "↓", "←", "→", "←", "→", "B", "A"]

    var body: some View {
        VStack(spacing: 10) {
            SequenceChips(items: code.indices.map { $0 < entered.count ? entered[$0] : "·" }, progress: entered.count)
            HStack(spacing: 30) {
                VStack(spacing: 2) {
                    pad("↑", "arrowtriangle.up.fill")
                    HStack(spacing: 2) { pad("←", "arrowtriangle.left.fill"); Color.clear.frame(width: 38, height: 38); pad("→", "arrowtriangle.right.fill") }
                    pad("↓", "arrowtriangle.down.fill")
                }
                HStack(spacing: 10) {
                    round("B").offset(y: 12)
                    round("A").offset(y: -12)
                }
            }
        }
    }

    private func pad(_ k: String, _ sym: String) -> some View {
        Button { press(k) } label: { Image(systemName: sym).frame(width: 38, height: 38).background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 6)) }.buttonStyle(.hit)
    }
    private func round(_ k: String) -> some View {
        Button { press(k) } label: { Text(k).font(.title2.bold()).frame(width: 50, height: 50).background(Color.red.opacity(0.7), in: Circle()) }.buttonStyle(.hit)
    }

    private func press(_ k: String) {
        Synth.shared.play([Note(freq: 600 + Double(entered.count) * 60, dur: 0.05, wave: .square, vol: 0.2)])
        entered.append(k)
        if entered.last != code[entered.count - 1] { entered = k == code[0] ? [k] : []; ctx.fail("Nope.", attempt: false); return }
        if entered.count == code.count { Synth.shared.entrance(.arcade, volume: 0.5); ctx.succeed() }
    }
}

// MARK: - Doodle / signature

struct DoodleMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var lastScore: Double?
    var body: some View {
        VStack(spacing: 6) {
            Text("Draw your secret shape").font(.subheadline)
            DoodleCanvas { pts in
                let tpl = DollarOne.decode(ctx.store.p(.doodle, "template"))
                let sc = DollarOne.score(DollarOne.normalize(pts), tpl)
                lastScore = sc
                if sc >= ctx.store.pDouble(.doodle, "threshold", 0.8) { ctx.succeed() } else { ctx.fail("Doesn't look right") }
            }
            .frame(width: 320, height: 180)
            if ctx.store.s.showHints, let s = lastScore { Text("similarity \(Int(s * 100))%").font(.caption2).opacity(0.6) }
        }
    }
}

// MARK: - Force Touch pressure code

struct ForcePressureMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var code = ""
    @State private var last = Date()
    let timer = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()
    var body: some View {
        VStack(spacing: 8) {
            Text("Tap your code: light taps & hard Force Clicks").font(.subheadline)
            Text(code.isEmpty ? " " : code.map { $0 == "F" ? "●" : "○" }.joined(separator: " ")).font(.title2)
            LiveSlot(kind: .pressure { hard in
                code += hard ? "F" : "L"
                last = Date()
                Synth.shared.play([Note(freq: hard ? 300 : 900, dur: 0.05, wave: .sine, vol: 0.3)])
            }, radius: 16)
            .frame(width: 260, height: 110)
            .overlay(Text("press here").opacity(0.4).allowsHitTesting(false))
            Text("(or hold over ½ s for a hard press)").font(.caption2).opacity(0.5)
        }
        .onReceive(timer) { _ in
            guard !code.isEmpty, Date().timeIntervalSince(last) > 1.5 else { return }
            let c = code; code = ""
            if c == ctx.store.p(.forcePressure, "template") { ctx.succeed() } else { ctx.fail("Wrong pressure code") }
        }
    }
}

// MARK: - Lid angle

enum LidZone: String, CaseIterable, Identifiable {
    case low, mid, high
    var id: String { rawValue }
    var title: String {
        switch self {
        case .low: return "Mostly closed (30–70°)"
        case .mid: return "Upright (70–105°)"
        case .high: return "Wide open (>105°)"
        }
    }
    static func zone(_ a: Double) -> LidZone? {
        if a < 30 { return nil }
        if a < 70 { return .low }
        if a < 105 { return .mid }
        return .high
    }
}

struct LidAngleMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var angle: Double?
    @State private var visited: [LidZone] = []
    @State private var zoneSince = Date()
    @State private var pending: LidZone?
    let timer = Timer.publish(every: 0.15, on: .main, in: .common).autoconnect()

    var body: some View {
        let tpl = ctx.store.p(.lidAngle, "template").split(separator: ",").compactMap { LidZone(rawValue: String($0)) }
        VStack(spacing: 8) {
            Image(systemName: "laptopcomputer").font(.system(size: 44)).rotation3DEffect(.degrees((angle ?? 100) - 100), axis: (1, 0, 0))
            Text(angle.map { "\(Int($0))°" } ?? "Lid sensor not found on this Mac").font(.title.monospacedDigit())
            Text("Move the lid through your secret positions").font(.caption)
            SecretChips(count: tpl.count, progress: matchedPrefix(tpl))
        }
        .onReceive(timer) { _ in
            angle = LidAngleSensor.shared.angle
            guard let a = angle, let z = LidZone.zone(a) else { return }
            if z != pending { pending = z; zoneSince = Date(); return }
            guard Date().timeIntervalSince(zoneSince) > 0.6, visited.last != z else { return }
            visited.append(z)
            if visited.count > tpl.count { visited.removeFirst(visited.count - tpl.count) }
            if visited == tpl { ctx.succeed() }
        }
    }

    private func matchedPrefix(_ tpl: [LidZone]) -> Int {
        for n in stride(from: min(visited.count, tpl.count), through: 1, by: -1) where Array(visited.suffix(n)) == Array(tpl.prefix(n)) { return n }
        return 0
    }
}

// MARK: - Brightness + volume

struct BrightnessVolumeMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var b: Double?
    @State private var v: Double?
    @State private var held = 0
    let timer = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()
    var body: some View {
        VStack(spacing: 10) {
            Text("Set brightness and volume to the secret levels").font(.subheadline)
            HStack(spacing: 30) {
                gauge("sun.max.fill", b)
                gauge("speaker.wave.2.fill", v)
            }
            ProgressBar(value: Double(held), total: 5).frame(width: 160)
        }
        .onReceive(timer) { _ in
            b = SystemInfo.brightness; v = SystemInfo.volume
            let tb = ctx.store.pDouble(.brightnessVolume, "brightness", -1), tv = ctx.store.pDouble(.brightnessVolume, "volume", -1)
            let tol = ctx.store.pDouble(.brightnessVolume, "tolerance", 4) / 100
            let okB = tb < 0 || (b.map { abs($0 - tb) <= tol } ?? false)
            let okV = tv < 0 || (v.map { abs($0 - tv) <= tol } ?? false)
            held = okB && okV ? held + 1 : 0
            if held >= 5 { ctx.succeed() }
        }
    }
    private func gauge(_ sym: String, _ val: Double?) -> some View {
        VStack {
            Image(systemName: sym).font(.title)
            Text(val.map { "\(Int(($0 * 100).rounded()))%" } ?? "–").font(.title3.monospacedDigit())
        }
    }
}

// MARK: - Keyboard smash

struct SmashMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var hits: [Date] = []
    @State private var pop = false
    var body: some View {
        let target = ctx.store.pInt(.keyboardSmash, "count", 30)
        let window = ctx.store.pDouble(.keyboardSmash, "seconds", 3)
        let recent = hits.filter { Date().timeIntervalSince($0) < window }.count
        VStack(spacing: 10) {
            Text("CLICK \(target) TIMES IN \(Int(window))s").font(.title2.weight(.black))
            Button { hit(target, window) } label: {
                VStack(spacing: 4) {
                    Image(systemName: "cursorarrow.click.2").font(.system(size: 30, weight: .bold))
                    Text("\(recent)").font(.system(size: 52, weight: .black).monospacedDigit()).contentTransition(.numericText())
                }
                .frame(width: 220, height: 150)
                .background(Color.white.opacity(pop ? 0.3 : 0.12), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .scaleEffect(pop ? 0.96 : 1)
                .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .buttonStyle(.hit)
            ProgressBar(value: Double(recent) / Double(max(1, target))).frame(width: 220)
        }
    }
    private func hit(_ target: Int, _ window: Double) {
        hits.append(Date())
        hits = hits.filter { Date().timeIntervalSince($0) < window }
        pop = true
        withAnimation(.spring(duration: 0.15)) { pop = false }
        Synth.shared.play([Note(freq: 500 + Double(hits.count) * 25, dur: 0.03, wave: .square, vol: 0.12)])
        if hits.count >= target { ctx.succeed() }
    }
}
