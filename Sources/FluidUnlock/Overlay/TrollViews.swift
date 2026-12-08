import SwiftUI

struct TrollView: View {
    var kind: TrollKind
    @EnvironmentObject var engine: UnlockEngine

    var body: some View {
        ZStack {
            switch kind {
            case .fakeCrash: FakeCrashView()
            case .hackerTerminal: HackerTerminalView()
            case .selfDestruct: SelfDestructView()
            case .siren: SirenView()
            case .fakeUpdate: FakeUpdateView()
            case .glitch: GlitchView()
            }
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Button("dismiss") { engine.endTroll() }
                        .buttonStyle(.plain).font(.caption2).opacity(0.25).padding(10)
                }
            }
        }
        .ignoresSafeArea()
        .onAppear { after(12) { if engine.activeTroll == kind { engine.endTroll() } } }
    }
}

private struct FakeCrashView: View {
    @State private var pct = 0
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(hex: "#0A4BB5")
            VStack(alignment: .leading, spacing: 24) {
                Text(":(").font(.system(size: 140, weight: .light))
                Text("Your Mac ran into a problem it can't explain, mostly because of you. We're just collecting some error info about the person who typed that, and then we'll restart.")
                    .font(.system(size: 26, weight: .light)).frame(maxWidth: 900, alignment: .leading)
                Text("\(pct)% complete").font(.system(size: 26, weight: .light))
                Text("Stop code: WRONG_PASSWORD_DETECTED_BY_A_VERY_JUDGEMENTAL_MAC").font(.system(size: 15))
            }
            .foregroundStyle(.white)
            .padding(120)
        }
        .onReceive(Timer.publish(every: 0.35, on: .main, in: .common).autoconnect()) { _ in pct = min(100, pct + Int.random(in: 0...9)) }
    }
}

private struct HackerTerminalView: View {
    @State private var lines: [String] = []
    private let script = [
        "> initiating countermeasures…", "> tracing intruder ip ........ FOUND", "> accessing webcam ............ OK",
        "> uploading face to interpol .. 12%", "> uploading face to interpol .. 47%", "> uploading face to interpol .. 100%",
        "> notifying owner via satellite… sent", "> encrypting home directory with ROT26 ……… done",
        "> deploying tiny robot lawyers …", "> calculating embarrassment index: 9001", "> YOU HAVE BEEN LOGGED.",
    ]
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, l in Text(l) }
                Text(String((0..<80).map { _ in "01ABCDEF#$%&"[Int.random(in: 0..<12)] }))
                    .opacity(0.5)
            }
            .font(.system(size: 18, design: .monospaced)).foregroundStyle(.green).padding(60)
        }
        .onReceive(Timer.publish(every: 0.6, on: .main, in: .common).autoconnect()) { _ in
            if lines.count < script.count { lines.append(script[lines.count]) }
        }
    }
}

private extension String {
    subscript(i: Int) -> Character { self[index(startIndex, offsetBy: i)] }
}

private struct SelfDestructView: View {
    @State private var n = 10
    @State private var flash = false
    var body: some View {
        ZStack {
            (flash ? Color.red : Color.black).animation(.easeInOut(duration: 0.25), value: flash)
            VStack(spacing: 20) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 90))
                Text("SELF-DESTRUCT SEQUENCE ENGAGED").font(.system(size: 40, weight: .black, design: .monospaced))
                Text(n > 0 ? "\(n)" : "💥 just kidding").font(.system(size: 160, weight: .black, design: .monospaced)).monospacedDigit()
                Text("Unauthorized access detected").font(.title2.monospaced())
            }
            .foregroundStyle(.white)
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            flash.toggle()
            if n > 0 { n -= 1; Synth.shared.play([Note(freq: 880, dur: 0.15, wave: .square, vol: 0.4)]) }
        }
    }
}

private struct SirenView: View {
    @State private var on = false
    @EnvironmentObject var store: SettingsStore
    var body: some View {
        ZStack {
            LinearGradient(colors: on ? [.red, .blue] : [.blue, .red], startPoint: .leading, endPoint: .trailing)
                .animation(.linear(duration: 0.3), value: on)
            VStack(spacing: 16) {
                Image(systemName: "light.beacon.max.fill").font(.system(size: 120))
                Text(store.s.sirenText.uppercased()).font(.system(size: 54, weight: .black)).multilineTextAlignment(.center)
            }
            .foregroundStyle(.white).padding(40)
        }
        .onReceive(Timer.publish(every: 0.3, on: .main, in: .common).autoconnect()) { _ in on.toggle() }
    }
}

private struct FakeUpdateView: View {
    @State private var pct = 0.0
    var body: some View {
        ZStack {
            Color.black
            VStack(spacing: 24) {
                Image(systemName: "gearshape.2.fill").font(.system(size: 80))
                ProgressView(value: pct).frame(width: 300).tint(.white)
                Text("Installing update 1 of 4,812…").font(.callout).foregroundStyle(.gray)
                Text("About \(Int.random(in: 40...900)) hours remaining").font(.caption).foregroundStyle(.gray)
            }
            .foregroundStyle(.white)
        }
        .onReceive(Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()) { _ in
            pct = pct > 0.97 ? 0.03 : pct + Double.random(in: 0...0.03)
        }
    }
}

private struct GlitchView: View {
    @State private var seed = 0
    var body: some View {
        Canvas { ctx, size in
            var rng = SystemRandomNumberGenerator()
            for _ in 0..<60 {
                let h = CGFloat.random(in: 2...40, using: &rng)
                let y = CGFloat.random(in: 0...size.height, using: &rng)
                let colors: [Color] = [.red, .green, .blue, .white, .black, .cyan, .pink]
                ctx.fill(Path(CGRect(x: CGFloat.random(in: -100...100, using: &rng), y: y, width: size.width, height: h)),
                         with: .color(colors.randomElement(using: &rng)!.opacity(0.8)))
            }
            ctx.draw(Text("ACCESS DENIED").font(.system(size: 90, weight: .black, design: .monospaced)).foregroundColor(.white),
                     at: CGPoint(x: size.width / 2 + CGFloat(seed % 7 - 3) * 4, y: size.height / 2))
        }
        .background(Color.black)
        .id(seed)
        .onReceive(Timer.publish(every: 0.08, on: .main, in: .common).autoconnect()) { _ in seed += 1 }
    }
}
