import SwiftUI

// MARK: - Skin plumbing

private struct MethodSkinKey: EnvironmentKey { static let defaultValue = "default" }
extension EnvironmentValues {
    /// Visual skin of the current method ("default" unless the user picked one in Settings).
    var methodSkin: String { get { self[MethodSkinKey.self] } set { self[MethodSkinKey.self] = newValue } }
}

enum Skins {
    static func options(for m: MethodID) -> [(id: String, title: String)] {
        switch m {
        case .slideToUnlock:
            return [("default", "FluidUnlock")] + eras + []
        case .pin:
            return [("default", "FluidUnlock")] + eras + [("atm", "ATM"), ("retro", "Retro phone")]
        case .pattern:
            return [("default", "FluidUnlock")] + eras + [("neon", "Neon"), ("constellation", "Constellation")]
        case .rotaryDial:
            return [("default", "FluidUnlock")] + eras + [("bakelite", "Black Bakelite"), ("candy", "Candy red 60s")]
        case .usbKey:
            return [("none", "None (unlock instantly)"), ("default", "FluidUnlock")] + eras + pressExtras
        case .holdToUnlock, .pressAnyKey:
            return [("default", "FluidUnlock")] + eras + pressExtras
        default:
            return []
        }
    }
    /// Extra looks for Hold to Unlock and Click to Unlock.
    static let pressExtras: [(id: String, title: String)] = [("fingerprint", "Fingerprint scanner"), ("scanner", "Scanner rings"),
        ("radar", "Radar sweep"), ("orb", "Energy orb"), ("heartbeat", "Heartbeat"), ("nuke", "Big red button")]
    /// The classic looks every skinnable method offers.
    static let eras: [(id: String, title: String)] = Era.allCases.map { ($0.rawValue, $0.title) }
    /// Older saved skin ids ("ios", "ring") show as their era in pickers.
    static func normalized(_ skin: String) -> String { Era(skin: skin)?.rawValue ?? skin }
    static func hasSkins(_ m: MethodID) -> Bool { !options(for: m).isEmpty }
}

struct SkinPicker: View {
    var method: MethodID
    @EnvironmentObject var store: SettingsStore
    var body: some View {
        HStack {
            picker
            Button("Test all themes") { UnlockEngine.shared.startThemeTest(method) }
                .help("Opens the preview and walks through every theme. Uses a test code, not your real one.")
        }
    }
    private var picker: some View {
        Picker("Skin", selection: Binding(get: { Skins.normalized(store.p(method, "skin", "default")) }, set: { store.setP(method, "skin", $0) })) {
            ForEach(Skins.options(for: method), id: \.id) { Text($0.title).tag($0.id) }
        }
        .frame(width: 320)
    }
}

/// Sweeping highlight, like the old "slide to unlock" text.
struct Shimmer: ViewModifier {
    var base: Color = .gray
    func body(content: Content) -> some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.2) / 2.2
            content
                .foregroundStyle(base)
                .overlay {
                    LinearGradient(stops: [.init(color: .clear, location: max(0, t * 1.6 - 0.45)),
                                           .init(color: .white, location: max(0.0001, t * 1.6 - 0.25)),
                                           .init(color: .clear, location: max(0.0002, t * 1.6 - 0.05))],
                                   startPoint: .leading, endPoint: .trailing)
                        .mask(content)
                }
        }
    }
}

// MARK: - Slide to unlock

struct SlideMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @Environment(\.methodSkin) var skin
    var body: some View { SlideSkinned(skin: skin) { ctx.succeed() } }
}

/// A slide-to-unlock control in any skin (also used by the "slide to unlock first" screen).
struct SlideSkinned: View {
    var skin: String
    var onDone: () -> Void
    var body: some View {
        switch skin {
        case "ios6": SlideIOS6(onDone: onDone)
        case "ios7": SlideIOS7(onDone: onDone)
        case "ios26": SlideIOS26(onDone: onDone)
        case "ring", "android": SlideRing(onDone: onDone)
        case "aqua": SlideAqua(onDone: onDone)
        case "aero": SlideAero(onDone: onDone)
        case "retroOS": SlideRetro(onDone: onDone)
        case "hacker": SlideHacker(onDone: onDone)
        default: SlideDefault(onDone: onDone)
        }
    }
}

/// Shared drag logic for horizontal sliders.
private struct SlideTrack<Track: View, Knob: View>: View {
    var width: CGFloat
    var knobWidth: CGFloat
    var height: CGFloat
    var inset: CGFloat = 3
    var onDone: () -> Void
    @ViewBuilder var track: (_ progress: Double) -> Track
    @ViewBuilder var knob: () -> Knob
    @State private var x: CGFloat = 0
    private var travel: CGFloat { width - knobWidth - inset * 2 }

    var body: some View {
        ZStack(alignment: .leading) {
            track(Double(x / max(travel, 1)))
            knob()
                .frame(width: knobWidth, height: height - inset * 2)
                .offset(x: inset + x)
                .gesture(DragGesture()
                    .onChanged { v in
                        let nx = min(max(0, v.translation.width), travel)
                        if Int(nx / 30) != Int(x / 30) { Haptics.align() }
                        x = nx
                    }
                    .onEnded { _ in
                        if x > travel - 8 { onDone() } else { withAnimation(.spring(duration: 0.35)) { x = 0 } }
                    })
        }
        .frame(width: width, height: height)
    }
}

private struct SlideDefault: View {
    var onDone: () -> Void
    @Environment(\.theme) var theme
    var body: some View {
        SlideTrack(width: 300, knobWidth: 46, height: 52, onDone: onDone) { p in
            ZStack {
                Capsule().fill(Color.white.opacity(0.12))
                Text("slide to unlock").font(.title3).modifier(Shimmer(base: .white.opacity(0.55))).opacity(1 - p)
            }
        } knob: {
            Circle().fill(theme.accent).overlay(Image(systemName: "arrow.right").bold())
        }
    }
}

/// Glossy black bar, dark inset track and a silver knob.
private struct SlideIOS6: View {
    var onDone: () -> Void
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4)
                .fill(LinearGradient(colors: [Color(white: 0.24), Color(white: 0.06), Color(white: 0.0)], startPoint: .top, endPoint: .bottom))
                .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1) }
                .frame(width: 360, height: 96)
            SlideTrack(width: 312, knobWidth: 74, height: 58, inset: 3, onDone: onDone) { p in
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(LinearGradient(colors: [Color(white: 0.02), Color(white: 0.16)], startPoint: .top, endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(white: 0.3), lineWidth: 1))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.black, lineWidth: 1).padding(1))
                    Text("slide to unlock")
                        .font(.system(size: 23, weight: .regular, design: .default))
                        .modifier(Shimmer(base: Color(white: 0.45)))
                        .padding(.leading, 64)
                        .opacity(1 - p * 1.6)
                }
            } knob: {
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(colors: [Color(white: 1), Color(white: 0.86), Color(white: 0.72)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(white: 0.55), lineWidth: 1))
                    .overlay(Image(systemName: "arrow.right").font(.system(size: 26, weight: .heavy)).foregroundStyle(Color(white: 0.55)))
                    .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
            }
        }
    }
}

/// No track: the text itself slides, with a chevron.
private struct SlideIOS7: View {
    var onDone: () -> Void
    @State private var x: CGFloat = 0
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "chevron.right").font(.system(size: 22, weight: .light))
            Text("slide to unlock").font(.system(size: 26, weight: .light))
        }
        .modifier(Shimmer(base: .white.opacity(0.6)))
        .offset(x: x)
        .opacity(1 - Double(x / 260))
        .frame(width: 340, height: 70)
        .contentShape(Rectangle())
        .gesture(DragGesture()
            .onChanged { x = max(0, $0.translation.width) }
            .onEnded { _ in if x > 150 { onDone() } else { withAnimation(.spring) { x = 0 } } })
    }
}

/// Lock in a circle — drag it out to the ring.
private struct SlideRing: View {
    var onDone: () -> Void
    @State private var drag: CGSize = .zero
    @State private var active = false
    private let r: CGFloat = 110
    var body: some View {
        let d = hypot(drag.width, drag.height)
        ZStack {
            Circle().stroke(Color.white.opacity(active ? 0.6 : 0), lineWidth: 2).frame(width: r * 2, height: r * 2)
            Image(systemName: "lock.open.fill").font(.system(size: 26)).foregroundStyle(.white.opacity(active ? 0.9 : 0))
                .offset(x: r)
            Circle()
                .fill(Color.white.opacity(active ? 0.15 : 0))
                .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 2))
                .overlay(Image(systemName: "lock.fill").font(.system(size: 26)))
                .frame(width: 74, height: 74)
                .offset(drag)
                .gesture(DragGesture()
                    .onChanged { v in
                        active = true
                        let len = hypot(v.translation.width, v.translation.height)
                        let k = len > r ? r / len : 1
                        drag = CGSize(width: v.translation.width * k, height: v.translation.height * k)
                    }
                    .onEnded { _ in
                        if d > r * 0.92 { onDone() }
                        withAnimation(.spring) { drag = .zero; active = false }
                    })
        }
        .frame(width: r * 2 + 80, height: r * 2 + 20)
    }
}

/// Glossy blue gel knob on a pinstriped track.
private struct SlideAqua: View {
    var onDone: () -> Void
    var body: some View {
        SlideTrack(width: 320, knobWidth: 90, height: 46, inset: 3, onDone: onDone) { p in
            ZStack {
                Capsule().fill(LinearGradient(colors: [Color(white: 0.93), Color(white: 0.8)], startPoint: .top, endPoint: .bottom))
                    .overlay(Capsule().stroke(Color(white: 0.55), lineWidth: 1))
                Text("slide to unlock").font(.system(size: 15, weight: .medium)).foregroundStyle(Color(white: 0.35))
                    .padding(.leading, 80).opacity(1 - p * 1.5)
            }
        } knob: {
            Capsule()
                .fill(LinearGradient(colors: [Color(red: 0.55, green: 0.8, blue: 1), Color(red: 0.05, green: 0.38, blue: 0.9), Color(red: 0.4, green: 0.75, blue: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(alignment: .top) {
                    Capsule().fill(LinearGradient(colors: [.white.opacity(0.85), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom))
                        .frame(height: 16).padding(.horizontal, 8).padding(.top, 2)
                }
                .overlay(Capsule().stroke(Color(red: 0.05, green: 0.25, blue: 0.6), lineWidth: 1))
                .overlay(Image(systemName: "chevron.right.2").font(.system(size: 14, weight: .bold)).foregroundStyle(.white).offset(y: 2))
        }
    }
}

// MARK: - PIN skins (used by Keypad / CodeEntry)

enum PinSkinStyle {
    static let letters: [String: String] = ["1": "", "2": "ABC", "3": "DEF", "4": "GHI", "5": "JKL", "6": "MNO", "7": "PQRS", "8": "TUV", "9": "WXYZ", "0": "+"]
}

/// Big round passcode keys with letters.
struct IOSKey: View {
    var digit: String
    var body: some View {
        VStack(spacing: 0) {
            Text(digit).font(.system(size: 34, weight: .light))
            Text(PinSkinStyle.letters[digit] ?? "").font(.system(size: 9, weight: .semibold)).kerning(2).opacity(0.85)
                .frame(height: 10)
        }
        .frame(width: 76, height: 76)
        .background(Circle().fill(Color.white.opacity(0.16)))
    }
}

struct ATMKey: View {
    var label: String
    var color: Color? = nil
    var body: some View {
        Text(label)
            .font(.system(size: color == nil ? 24 : 12, weight: .heavy, design: .rounded))
            .foregroundStyle(color == nil ? Color(white: 0.12) : .white)
            .frame(width: 64, height: 46)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(color.map { AnyShapeStyle($0.gradient) } ?? AnyShapeStyle(LinearGradient(colors: [Color(white: 0.95), Color(white: 0.7)], startPoint: .top, endPoint: .bottom)))
                    .shadow(color: .black.opacity(0.7), radius: 0, x: 0, y: 3)
            )
    }
}

struct RetroKey: View {
    var digit: String
    var body: some View {
        VStack(spacing: -2) {
            Text(digit).font(.system(size: 22, weight: .bold, design: .rounded))
            Text(PinSkinStyle.letters[digit] ?? "").font(.system(size: 8, weight: .bold)).opacity(0.7)
        }
        .foregroundStyle(Color(white: 0.9))
        .frame(width: 62, height: 40)
        .background(Ellipse().fill(LinearGradient(colors: [Color(white: 0.35), Color(white: 0.15)], startPoint: .top, endPoint: .bottom)))
        .overlay(Ellipse().stroke(Color(white: 0.5), lineWidth: 1))
    }
}

/// LCD-style display used by the ATM and retro skins.
struct LCDDisplay: View {
    var text: String
    var caption: String
    var green = true
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(caption).font(.system(size: 11, weight: .bold, design: .monospaced)).opacity(0.75)
            Text(text.isEmpty ? "_" : text).font(.system(size: 24, weight: .bold, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.3)
        }
        .foregroundStyle(green ? Color(red: 0.1, green: 0.2, blue: 0.05) : Color(red: 0.3, green: 1, blue: 0.5))
        .padding(10)
        .frame(width: 220, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 6).fill(green ? Color(red: 0.62, green: 0.74, blue: 0.4) : Color(red: 0.02, green: 0.12, blue: 0.08)))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.black.opacity(0.6), lineWidth: 2))
    }
}

// MARK: - Pattern skin colours

struct PatternSkinStyle {
    var dot: Color
    var dotOn: Color
    var line: Color
    var lineWidth: (CGFloat) -> CGFloat
    var dotScale: CGFloat
    var ring: Bool
    var glow: Bool
    var star: Bool

    static func make(_ skin: String, accent: Color) -> PatternSkinStyle {
        switch skin {
        case "ios6":
            return PatternSkinStyle(dot: Color(white: 0.75), dotOn: Era.ios6.tint, line: Era.ios6.tint.opacity(0.75),
                                    lineWidth: { max(3, $0 * 0.1) }, dotScale: 0.22, ring: true, glow: false, star: false)
        case "ios7":
            return PatternSkinStyle(dot: .white.opacity(0.7), dotOn: .white, line: .white.opacity(0.75),
                                    lineWidth: { max(1.5, $0 * 0.035) }, dotScale: 0.12, ring: true, glow: false, star: false)
        case "ios26":
            return PatternSkinStyle(dot: .white.opacity(0.28), dotOn: .white.opacity(0.95), line: .white.opacity(0.55),
                                    lineWidth: { max(3, $0 * 0.11) }, dotScale: 0.3, ring: true, glow: true, star: false)
        case "aqua":
            return PatternSkinStyle(dot: Color(white: 0.85), dotOn: Era.aqua.tint, line: Era.aqua.tint.opacity(0.8),
                                    lineWidth: { max(4, $0 * 0.13) }, dotScale: 0.26, ring: true, glow: false, star: false)
        case "aero":
            return PatternSkinStyle(dot: Color(red: 0.55, green: 0.9, blue: 1).opacity(0.8), dotOn: Era.aero.tint, line: Era.aero.tint.opacity(0.85),
                                    lineWidth: { max(4, $0 * 0.12) }, dotScale: 0.28, ring: true, glow: true, star: false)
        case "retroOS":
            return PatternSkinStyle(dot: Color(white: 0.75), dotOn: Color(red: 0, green: 0, blue: 0.55), line: Color(red: 0, green: 0, blue: 0.55),
                                    lineWidth: { max(4, $0 * 0.1) }, dotScale: 0.24, ring: false, glow: false, star: false)
        case "hacker":
            return PatternSkinStyle(dot: Era.hackerGreen.opacity(0.35), dotOn: Era.hackerGreen, line: Era.hackerGreen.opacity(0.85),
                                    lineWidth: { max(2, $0 * 0.05) }, dotScale: 0.16, ring: true, glow: true, star: false)
        case "android":
            return PatternSkinStyle(dot: .white.opacity(0.55), dotOn: Color(red: 0.2, green: 0.71, blue: 0.9), line: Color(red: 0.2, green: 0.71, blue: 0.9).opacity(0.55),
                                    lineWidth: { max(3, $0 * 0.1) }, dotScale: 0.14, ring: true, glow: false, star: false)
        case "neon":
            return PatternSkinStyle(dot: Color(red: 0, green: 0.95, blue: 1).opacity(0.5), dotOn: Color(red: 1, green: 0.17, blue: 0.84), line: Color(red: 1, green: 0.17, blue: 0.84),
                                    lineWidth: { max(2, $0 * 0.06) }, dotScale: 0.22, ring: false, glow: true, star: false)
        case "constellation":
            return PatternSkinStyle(dot: .white.opacity(0.6), dotOn: Color(red: 1, green: 0.86, blue: 0.45), line: Color(red: 1, green: 0.86, blue: 0.45).opacity(0.7),
                                    lineWidth: { max(1, $0 * 0.025) }, dotScale: 0.16, ring: false, glow: true, star: true)
        default:
            return PatternSkinStyle(dot: .white.opacity(0.35), dotOn: accent, line: accent.opacity(0.8),
                                    lineWidth: { max(3, $0 * 0.12) }, dotScale: 0.28, ring: false, glow: false, star: false)
        }
    }

    static func starPath(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY), R = r.width / 2, rr = R * 0.42
        for k in 0..<10 {
            let a = Double(k) * .pi / 5 - .pi / 2
            let rad = k % 2 == 0 ? R : rr
            let pt = CGPoint(x: c.x + CGFloat(cos(a)) * rad, y: c.y + CGFloat(sin(a)) * rad)
            k == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        p.closeSubpath()
        return p
    }
}


// MARK: - Card buttons

/// Pure-SwiftUI button look for everything inside the card, so buttons scale crisply with the method
/// (native bordered buttons truncate and blur when scaled).
struct CardButtonStyle: ButtonStyle {
    var prominent = false
    @Environment(\.theme) var theme
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(prominent ? .semibold : .medium))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 16).padding(.vertical, 8)
            .contentShape(Capsule())
            .foregroundStyle(prominent ? Color.white : theme.text)
            .glassOr(theme, fill: AnyShapeStyle(prominent ? theme.accent.opacity(0.85) : Color.white.opacity(0.14)), in: Capsule(), interactive: true)
            .background(prominent && theme.glass ? Capsule().fill(theme.accent.opacity(0.55)) : nil)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}
