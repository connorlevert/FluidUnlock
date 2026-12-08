import SwiftUI

// MARK: PIN

struct PinMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    var body: some View {
        let testing = UnlockEngine.shared.themeTest != nil
        let len = testing ? UnlockEngine.testPIN.count : ctx.store.pInt(.pin, "length", 4)
        // "Require OK": no auto-submit on the last digit; the OK key submits.
        let needOK = ctx.store.pBool(.pin, "requireOK", false)
        CodeEntry(length: needOK ? nil : len, maxLength: max(len, 1), scramble: !testing && ctx.store.pBool(.pin, "scramble", false), prompt: "Enter PIN") { code in
            if testing { if code == UnlockEngine.testPIN { ctx.succeed() } else { ctx.fail("Test code is \(UnlockEngine.testPIN)", attempt: false) } }
            else if ctx.checkDuress(code) { ctx.succeed(UnlockOutcome(duress: true)) }
            else if ctx.store.checkSecret(.pin, "secret", code) { ctx.succeed() }
            else { ctx.fail("Wrong PIN") }
        }
    }
}

// MARK: Password

struct PasswordMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "key.fill").font(.largeTitle).opacity(0.8)
            SecretTextEntry(prompt: "FluidUnlock password") { t in
                if ctx.checkDuress(t) { ctx.succeed(UnlockOutcome(duress: true)) }
                else if ctx.store.checkSecret(.password, "secret", t) { ctx.succeed() }
                else { ctx.fail("Wrong password") }
            }
        }
    }
}

// MARK: Pattern

struct PatternMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    var body: some View {
        let testing = UnlockEngine.shared.themeTest != nil
        let size = testing ? 3 : ctx.store.pInt(.pattern, "size", 3)
        VStack(spacing: 6) {
            Text("Draw your \(size)×\(size) pattern").font(.subheadline).opacity(0.8)
            PatternGrid(size: size) { p in
                let code = PatternMethod.encode(size, p)
                if testing { if code == UnlockEngine.testPattern { ctx.succeed() } else { ctx.fail("Draw an L: down the left, then along the bottom", attempt: false) } }
                else if ctx.store.checkSecret(.pattern, "secret", code) { ctx.succeed() } else { ctx.fail("Wrong pattern") }
            }
            .frame(width: 260, height: 260)
        }
    }
    static func encode(_ size: Int, _ p: [Int]) -> String { "\(size):" + p.map(String.init).joined(separator: "-") }
}

// MARK: Emoji password

enum EmojiBoard {
    static let all = ["🐶", "🍕", "🚀", "🌈", "🎸", "🐙", "🍩", "⚡️", "🦄", "🌵", "🎲", "🧀", "🐸", "🍉", "👻", "🔥"]
}

struct EmojiMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var picked: [String] = []
    @State private var board = EmojiBoard.all
    var body: some View {
        let len = ctx.store.pInt(.emojiPassword, "length", 4)
        VStack(spacing: 8) {
            Text(picked.isEmpty ? "Pick your \(len) emojis" : picked.map { _ in "•" }.joined(separator: " ")).font(.title3)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(44)), count: 8), spacing: 6) {
                ForEach(board, id: \.self) { e in
                    Button { tap(e, len) } label: { Text(e).font(.system(size: 26)).frame(width: 44, height: 40).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8)) }
                        .buttonStyle(.hit)
                }
            }
            Button("Clear") { picked = [] }.font(.caption)
        }
        .onAppear { if ctx.store.pBool(.emojiPassword, "shuffle", true) { board.shuffle() } }
    }
    private func tap(_ e: String, _ len: Int) {
        picked.append(e)
        Synth.shared.click()
        if picked.count == len {
            let code = picked.joined()
            picked = []
            if ctx.store.checkSecret(.emojiPassword, "secret", code) { ctx.succeed() } else { ctx.fail("Wrong emojis") }
        }
    }
}

// MARK: Piano

struct PianoKeys: View {
    var low = 60
    var octaves = 2
    var onNote: (Int) -> Void
    var body: some View {
        let whites = (low..<(low + 12 * octaves)).filter { ![1, 3, 6, 8, 10].contains($0 % 12) }
        GeometryReader { g in
            let w = g.size.width / CGFloat(whites.count)
            ZStack(alignment: .topLeading) {
                HStack(spacing: 1) {
                    ForEach(whites, id: \.self) { n in
                        Button { press(n) } label: { RoundedRectangle(cornerRadius: 4).fill(.white).overlay(alignment: .bottom) { Text(Music.name(n)).font(.system(size: 8)).foregroundStyle(.gray).padding(2) } }
                            .buttonStyle(.hit)
                    }
                }
                ForEach(Array(whites.enumerated()), id: \.offset) { i, n in
                    if [0, 2, 5, 7, 9].contains(n % 12), n + 1 < low + 12 * octaves {
                        Button { press(n + 1) } label: { RoundedRectangle(cornerRadius: 3).fill(.black) }
                            .buttonStyle(.hit)
                            .frame(width: w * 0.6, height: g.size.height * 0.6)
                            .offset(x: w * CGFloat(i + 1) - w * 0.3)
                    }
                }
            }
        }
    }
    private func press(_ n: Int) { Synth.shared.tone(n); onNote(n) }
}

struct PianoMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var notes: [Int] = []
    var body: some View {
        let len = ctx.store.pInt(.pianoMelody, "length", 5)
        VStack(spacing: 8) {
            Text("Play your \(len)-note melody").font(.subheadline)
            SecretChips(count: len, progress: notes.count)
            PianoKeys { n in
                notes.append(n)
                if notes.count == len {
                    let code = notes.map(String.init).joined(separator: "-")
                    notes = []
                    if ctx.store.checkSecret(.pianoMelody, "secret", code) { ctx.later(0.3) { ctx.succeed() } } else { ctx.fail("Wrong melody") }
                }
            }
            .frame(width: 380, height: 120)
        }
    }
}

// MARK: Safe dial

struct SafeDial: View {
    @Binding var value: Int
    @State private var angle: Double = 0
    @State private var lastAngle: Double?
    @Environment(\.theme) var theme
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [.gray, .black], center: .center, startRadius: 5, endRadius: 90))
            ForEach(0..<100, id: \.self) { i in
                Rectangle().fill(.white.opacity(i % 10 == 0 ? 0.9 : 0.4)).frame(width: 1.5, height: i % 10 == 0 ? 10 : 5)
                    .offset(y: -78).rotationEffect(.degrees(Double(i) * 3.6))
            }
            ForEach(0..<10, id: \.self) { i in
                Text("\(i * 10)").font(.system(size: 10, weight: .bold)).fixedSize().offset(y: -62).rotationEffect(.degrees(Double(i) * 36))
            }
        }
        .rotationEffect(.degrees(-angle))
        // The centre readout stays upright and fixed while the dial turns.
        .overlay {
            ZStack {
                Circle().fill(Color.black.opacity(0.6)).frame(width: 60)
                Text(String(format: "%02d", value)).font(.title2.monospacedDigit().bold())
            }
            .allowsHitTesting(false)
        }
        .overlay(alignment: .top) { Image(systemName: "arrowtriangle.down.fill").foregroundStyle(theme.accent).offset(y: -12) }
        .frame(width: 170, height: 170)
        .gesture(DragGesture()
            .onChanged { v in
                let c = CGPoint(x: 85, y: 85)
                let a = atan2(v.location.y - c.y, v.location.x - c.x) * 180 / .pi
                if let l = lastAngle {
                    var d = a - l
                    if d > 180 { d -= 360 }; if d < -180 { d += 360 }
                    angle -= d
                    let nv = (Int((angle / 3.6).rounded()) % 100 + 100) % 100
                    if nv != value { value = nv; Synth.shared.click() }
                }
                lastAngle = a
            }
            .onEnded { _ in lastAngle = nil })
    }
}

struct SafeMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var value = 0
    @State private var combo: [Int] = []
    var body: some View {
        HStack(spacing: 24) {
            SafeDial(value: $value)
            VStack(spacing: 10) {
                SecretChips(count: 3, progress: combo.count)
                Button {
                    combo.append(value)
                    Synth.shared.play([Note(freq: 120, dur: 0.05, wave: .noise, vol: 0.4)])
                    if combo.count == 3 {
                        let code = combo.map(String.init).joined(separator: "-")
                        combo = []
                        if ctx.store.checkSecret(.safeDial, "secret", code) { ctx.succeed() } else { ctx.fail("The vault stays shut") }
                    }
                } label: {
                    // Fixed width so the layout doesn't shift as the number changes.
                    Text("Click in \(String(format: "%02d", value))").monospacedDigit().frame(width: 104)
                }
                .buttonStyle(CardButtonStyle(prominent: true))
                Button("Reset") { combo = [] }.font(.caption)
            }
        }
    }
}

// MARK: Rotary phone

/// Colours and type for a rotary dial skin.
struct RotaryStyle {
    var plate: AnyShapeStyle, rim: Color, hole: AnyShapeStyle, holeStroke: Color, digit: Color
    var center: AnyShapeStyle, centerText: Color, label: String, font: Font.Design, stop: Color, holeShape: Bool = true

    static func make(_ skin: String, accent: Color) -> RotaryStyle {
        func g(_ c: [Color]) -> AnyShapeStyle { AnyShapeStyle(LinearGradient(colors: c, startPoint: .top, endPoint: .bottom)) }
        func f(_ c: Color) -> AnyShapeStyle { AnyShapeStyle(c) }
        switch skin {
        case "bakelite":
            return .init(plate: g([Color(white: 0.16), Color(white: 0.04)]), rim: Color(white: 0.35), hole: f(Color(red: 0.96, green: 0.93, blue: 0.84)), holeStroke: .black,
                         digit: .black, center: f(Color(red: 0.96, green: 0.93, blue: 0.84)), centerText: .black, label: "BELL", font: .serif, stop: Color(white: 0.75))
        case "candy":
            return .init(plate: g([Color(red: 0.95, green: 0.2, blue: 0.25), Color(red: 0.65, green: 0.05, blue: 0.1)]), rim: .white.opacity(0.6), hole: f(.white.opacity(0.92)),
                         holeStroke: .white, digit: Color(red: 0.7, green: 0.05, blue: 0.1), center: f(.white), centerText: .red, label: "HELLO", font: .rounded, stop: .white)
        default: break
        }
        guard let era = Era(skin: skin) else {
            return .init(plate: f(Color.black.opacity(0.5)), rim: .white.opacity(0.15), hole: f(Color.white.opacity(0.15)), holeStroke: .clear,
                         digit: .white, center: f(accent.opacity(0.4)), centerText: .white, label: "", font: .default, stop: .white.opacity(0.6))
        }
        switch era {
        case .ios6:
            return .init(plate: g([Color(white: 0.55), Color(white: 0.22)]), rim: Color(white: 0.8), hole: g([Color(white: 0.12), Color(white: 0.3)]), holeStroke: .white.opacity(0.4),
                         digit: .white, center: g([Color(white: 0.85), Color(white: 0.55)]), centerText: .black.opacity(0.7), label: "iPhone", font: .default, stop: Color(white: 0.9))
        case .ios7:
            return .init(plate: f(Color.white.opacity(0.12)), rim: .white.opacity(0.7), hole: f(Color.clear), holeStroke: .white,
                         digit: .white, center: f(Color.clear), centerText: .white, label: "", font: .default, stop: .white)
        case .ios26:
            return .init(plate: g([.white.opacity(0.28), .white.opacity(0.08)]), rim: .white.opacity(0.55), hole: g([.white.opacity(0.35), .white.opacity(0.12)]), holeStroke: .white.opacity(0.5),
                         digit: .white, center: g([.white.opacity(0.45), .white.opacity(0.15)]), centerText: .white, label: "", font: .rounded, stop: .white.opacity(0.8))
        case .aqua:
            return .init(plate: g([Color(white: 0.95), Color(white: 0.78)]), rim: Color(white: 0.6), hole: g([Color(red: 0.55, green: 0.8, blue: 1), Color(red: 0.05, green: 0.4, blue: 0.9)]),
                         holeStroke: Color(red: 0.0, green: 0.25, blue: 0.6), digit: .white, center: g([Color(red: 0.6, green: 0.85, blue: 1), Color(red: 0.1, green: 0.45, blue: 0.95)]),
                         centerText: .white, label: "Aqua", font: .default, stop: Color(white: 0.5))
        case .aero:
            return .init(plate: g([Color(red: 0.55, green: 0.85, blue: 1).opacity(0.7), Color(red: 0.2, green: 0.6, blue: 0.4).opacity(0.7)]), rim: .white.opacity(0.8),
                         hole: g([.white.opacity(0.9), Color(red: 0.75, green: 0.95, blue: 0.8)]), holeStroke: .white, digit: Color(red: 0.05, green: 0.35, blue: 0.25),
                         center: g([.white, Color(red: 0.6, green: 0.9, blue: 1)]), centerText: Color(red: 0.05, green: 0.3, blue: 0.5), label: "aero", font: .rounded, stop: .white)
        case .android:
            return .init(plate: f(Color(red: 0.12, green: 0.13, blue: 0.16)), rim: Color(red: 0.55, green: 0.8, blue: 1), hole: f(Color(red: 0.2, green: 0.22, blue: 0.27)),
                         holeStroke: .clear, digit: Color(red: 0.75, green: 0.88, blue: 1), center: f(Color(red: 0.55, green: 0.8, blue: 1)), centerText: .black, label: "", font: .rounded, stop: Color(red: 0.55, green: 0.8, blue: 1))
        case .retro:
            return .init(plate: f(Color(white: 0.75)), rim: .black, hole: f(Color.white), holeStroke: .black, digit: .black,
                         center: f(Color(red: 0, green: 0, blue: 0.55)), centerText: .white, label: "DIAL", font: .monospaced, stop: .black, holeShape: false)
        case .hacker:
            return .init(plate: f(Color.black), rim: Era.hackerGreen, hole: f(Color.black), holeStroke: Era.hackerGreen, digit: Era.hackerGreen,
                         center: f(Color.black), centerText: Era.hackerGreen, label: "> _", font: .monospaced, stop: Era.hackerGreen, holeShape: false)
        }
    }
}

struct RotaryDial: View {
    var onDigit: (Int) -> Void
    @State private var spin: Double = 0
    @State private var busy = false
    @Environment(\.theme) var theme
    @Environment(\.methodSkin) var skin
    var body: some View {
        let st = RotaryStyle.make(skin, accent: theme.accent)
        ZStack {
            ZStack {
                Circle().fill(st.plate)
                Circle().stroke(st.rim, lineWidth: 2)
                ForEach(0..<10, id: \.self) { i in
                    let digit = (i + 1) % 10
                    Button { dial(digit) } label: {
                        ZStack {
                            if st.holeShape {
                                Circle().fill(st.hole); Circle().stroke(st.holeStroke, lineWidth: 1.5)
                            } else {
                                Rectangle().fill(st.hole); Rectangle().stroke(st.holeStroke, lineWidth: 1.5)
                            }
                            Text("\(digit)").font(.system(size: 15, weight: .bold, design: st.font)).foregroundStyle(st.digit)
                                .rotationEffect(.degrees(Double(i) * 28 + 30 - spin))
                        }
                        .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.hit)
                    .offset(y: -62)
                    .rotationEffect(.degrees(-Double(i) * 28 - 30))
                }
                Circle().fill(st.center).frame(width: 54)
                    .overlay(Text(st.label).font(.system(size: 10, weight: .semibold, design: st.font)).foregroundStyle(st.centerText))
            }
            .rotationEffect(.degrees(spin))
            // Finger stop (doesn't turn).
            Capsule().fill(st.stop).frame(width: 6, height: 20).offset(y: -80).rotationEffect(.degrees(60))
        }
        .frame(width: 170, height: 170)
    }
    private func dial(_ d: Int) {
        guard !busy else { return }
        busy = true
        let deg = Double((d == 0 ? 10 : d)) * 28 + 20
        withAnimation(.easeIn(duration: 0.35)) { spin = deg }
        let clicks = d == 0 ? 10 : d
        after(0.4) {
            for k in 0..<clicks { after(Double(k) * 0.07) { Synth.shared.play([Note(freq: 90, dur: 0.02, wave: .square, vol: 0.3)]) } }
            withAnimation(.linear(duration: Double(clicks) * 0.07)) { spin = 0 }
            after(Double(clicks) * 0.07) { busy = false; onDigit(d) }
        }
    }
}

struct RotaryMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var digits = ""
    var body: some View {
        let testing = UnlockEngine.shared.themeTest != nil
        let len = testing ? UnlockEngine.testRotary.count : ctx.store.pInt(.rotaryDial, "length", 4)
        HStack(spacing: 24) {
            RotaryDial { d in
                digits += "\(d)"
                if digits.count == len {
                    let c = digits; digits = ""
                    if testing { if c == UnlockEngine.testRotary { ctx.succeed() } else { ctx.fail("Test number is \(UnlockEngine.testRotary)", attempt: false) }; return }
                    if ctx.store.checkSecret(.rotaryDial, "secret", c) { ctx.succeed() } else { ctx.fail("Wrong number. Please hang up and try again.") }
                }
            }
            VStack { Text("Dial your number").font(.subheadline); DotsView(filled: digits.count, total: len) }
        }
    }
}

// MARK: Simon says

struct SimonMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var seq: [Int] = []
    @State private var lit: Int?
    @State private var input: [Int] = []
    @State private var showing = true
    private let colors: [Color] = [.green, .red, .yellow, .blue]
    private let tones = [64, 69, 73, 76]

    var body: some View {
        VStack(spacing: 8) {
            Text(showing ? "Watch…" : "Your turn (\(input.count)/\(seq.count))").font(.subheadline)
            LazyVGrid(columns: [GridItem(.fixed(90)), GridItem(.fixed(90))], spacing: 8) {
                ForEach(0..<4, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 16).fill(colors[i].opacity(lit == i ? 1 : 0.35)).frame(height: 70)
                        .onTapGesture { tap(i) }
                }
            }
        }
        .onAppear(perform: start)
    }

    private func start() {
        let n = ctx.store.pInt(.simonSays, "length", 5)
        seq = (0..<n).map { _ in Int.random(in: 0..<4) }
        input = []
        showing = true
        for (k, c) in seq.enumerated() {
            ctx.later(0.6 + Double(k) * 0.6) { lit = c; Synth.shared.tone(tones[c], dur: 0.3) }
            ctx.later(0.6 + Double(k) * 0.6 + 0.4) { lit = nil }
        }
        ctx.later(0.6 + Double(n) * 0.6) { showing = false }
    }

    private func tap(_ i: Int) {
        guard !showing else { return }
        Synth.shared.tone(tones[i], dur: 0.2)
        lit = i; ctx.later(0.15) { lit = nil }
        input.append(i)
        if input.last != seq[input.count - 1] { ctx.fail("Wrong colour – watch again", attempt: false); ctx.later(0.8, start); return }
        if input.count == seq.count { ctx.succeed() }
    }
}

// MARK: Slide / hold / any key

