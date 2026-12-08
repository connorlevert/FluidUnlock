import SwiftUI

/// Classic OS looks shared by every method that has skins (Slide, Hold, PIN, Pattern).
enum Era: String, CaseIterable {
    case ios6, ios7, ios26, aqua, aero, android
    case retro = "retroOS", hacker

    /// Monospaced, blocky eras.
    var mono: Bool { self == .retro || self == .hacker }
    static let hackerGreen = Color(red: 0.2, green: 1, blue: 0.45)

    /// Skin ids saved before eras existed map onto them.
    init?(skin: String) {
        switch skin {
        case "ios": self = .ios7
        case "ring": self = .android
        default: self.init(rawValue: skin)
        }
    }

    var title: String {
        switch self {
        case .ios6: return "iOS 6"
        case .ios7: return "iOS 7"
        case .ios26: return "iOS 26 (Liquid Glass)"
        case .aqua: return "Aqua"
        case .aero: return "Frutiger Aero"
        case .android: return "Android"
        case .retro: return "Retro (90s desktop)"
        case .hacker: return "Hacker terminal"
        }
    }

    /// Main colour for progress rings, pattern lines, highlights.
    var tint: Color {
        switch self {
        case .ios6: return Color(red: 0.25, green: 0.55, blue: 1)
        case .ios7: return .white
        case .ios26: return Color(white: 0.97)
        case .aqua: return Color(red: 0.1, green: 0.45, blue: 0.95)
        case .aero: return Color(red: 0.3, green: 0.85, blue: 0.45)
        case .android: return Color(red: 0.55, green: 0.8, blue: 1)
        case .retro: return Color(red: 0, green: 0, blue: 0.55)
        case .hacker: return Era.hackerGreen
        }
    }
}

enum EraKeyRole { case digit, action, primary }

/// One key/button drawn in an era's style.
struct EraKey: View {
    var era: Era
    var label: String
    var sub: String? = nil
    var symbol: String? = nil
    var role: EraKeyRole = .digit
    var size: CGFloat = 72

    var body: some View {
        content
            .frame(width: width, height: height)
            .background { background }
            .overlay { overlay }
            .compositingGroup()
            .shadow(color: shadow, radius: era == .aero ? 6 : 2, y: era == .ios6 || era == .aqua ? 1.5 : 2)
    }

    private var width: CGFloat { era == .ios6 || era.mono ? size * 1.25 : size }
    private var height: CGFloat { era == .ios6 || era.mono ? size * 0.72 : (era == .aqua ? size * 0.7 : size) }

    @ViewBuilder private var content: some View {
        let fg = foreground
        VStack(spacing: 0) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: size * 0.3, weight: .semibold))
            } else {
                Text(label).font(labelFont).lineLimit(1).minimumScaleFactor(0.5)
            }
            if let sub, role == .digit, era != .aqua, era != .android, !era.mono {
                Text(sub).font(.system(size: size * 0.12, weight: .semibold)).kerning(1.5).opacity(0.8).frame(height: size * 0.14)
            }
        }
        .foregroundStyle(fg)
        .shadow(color: era == .ios6 || era == .aero ? .black.opacity(0.5) : .clear, radius: 0, y: -1)
    }

    private var labelFont: Font {
        let big = role == .digit
        switch era {
        case .ios6: return .system(size: big ? size * 0.42 : size * 0.22, weight: .bold)
        case .ios7, .ios26: return .system(size: big ? size * 0.46 : size * 0.2, weight: big ? .light : .regular)
        case .aqua: return .system(size: big ? size * 0.32 : size * 0.18, weight: .medium)
        case .aero: return .system(size: big ? size * 0.4 : size * 0.19, weight: .semibold, design: .rounded)
        case .android: return .system(size: big ? size * 0.4 : size * 0.2, weight: .medium)
        case .retro: return .system(size: big ? size * 0.34 : size * 0.18, weight: .bold, design: .monospaced)
        case .hacker: return .system(size: big ? size * 0.36 : size * 0.18, weight: .bold, design: .monospaced)
        }
    }

    private var foreground: Color {
        switch era {
        case .aqua: return role == .primary ? .white : Color(white: 0.12)
        case .android: return role == .primary ? Color(red: 0, green: 0.2, blue: 0.35) : Color(red: 0.88, green: 0.93, blue: 1)
        case .retro: return role == .primary ? .white : .black
        case .hacker: return role == .primary ? .black : Era.hackerGreen
        default: return .white
        }
    }

    private var shadow: Color {
        switch era {
        case .ios7, .android, .retro: return .clear
        case .hacker: return Era.hackerGreen.opacity(0.5)
        case .aero: return Color(red: 0, green: 0.3, blue: 0.5).opacity(0.5)
        default: return .black.opacity(0.45)
        }
    }

    @ViewBuilder private var background: some View {
        switch era {
        case .ios6:
            RoundedRectangle(cornerRadius: 5)
                .fill(LinearGradient(colors: role == .primary
                                     ? [Color(red: 0.45, green: 0.65, blue: 1), Color(red: 0.12, green: 0.35, blue: 0.85)]
                                     : [Color(white: 0.4), Color(white: 0.2), Color(white: 0.12)], startPoint: .top, endPoint: .bottom))
        case .ios7:
            Circle().stroke(Color.white.opacity(role == .digit ? 0.9 : 0), lineWidth: 1.5)
        case .ios26:
            Circle().fill(LinearGradient(colors: [.white.opacity(role == .primary ? 0.45 : 0.22), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom))
        case .aqua:
            Capsule().fill(LinearGradient(colors: role == .primary
                                          ? [Color(red: 0.55, green: 0.8, blue: 1), Color(red: 0.05, green: 0.38, blue: 0.9), Color(red: 0.45, green: 0.78, blue: 1)]
                                          : [Color(white: 0.98), Color(white: 0.8), Color(white: 0.93)], startPoint: .top, endPoint: .bottom))
        case .aero:
            Circle().fill(RadialGradient(colors: role == .primary
                                         ? [Color(red: 0.6, green: 1, blue: 0.55), Color(red: 0.1, green: 0.6, blue: 0.25)]
                                         : [Color(red: 0.55, green: 0.9, blue: 1), Color(red: 0.05, green: 0.45, blue: 0.8)],
                                         center: UnitPoint(x: 0.5, y: 0.85), startRadius: 2, endRadius: size * 0.7))
        case .android:
            RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                .fill(role == .primary ? Color(red: 0.62, green: 0.82, blue: 1) : Color(red: 0.2, green: 0.25, blue: 0.32))
        case .retro:
            Rectangle().fill(role == .primary ? Era.retro.tint : Color(white: 0.75))
        case .hacker:
            Rectangle().fill(role == .primary ? Era.hackerGreen : Color.black)
        }
    }

    @ViewBuilder private var overlay: some View {
        switch era {
        case .ios6:
            RoundedRectangle(cornerRadius: 5).stroke(Color.black.opacity(0.8), lineWidth: 1)
                .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.25)).frame(height: 1).padding(.horizontal, 3).padding(.top, 1) }
        case .ios26:
            // Glass rim: bright top-left edge fading round the bottom, plus a soft specular spot.
            Circle().stroke(LinearGradient(colors: [.white.opacity(0.85), .white.opacity(0.08), .white.opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
            Ellipse().fill(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.55, height: size * 0.22).offset(y: -size * 0.3).blur(radius: 1.5)
        case .aqua:
            Capsule().fill(LinearGradient(colors: [.white.opacity(0.9), .white.opacity(0.15)], startPoint: .top, endPoint: .bottom))
                .frame(height: height * 0.42).padding(.horizontal, height * 0.25).frame(maxHeight: .infinity, alignment: .top).padding(.top, 2)
            Capsule().stroke(role == .primary ? Color(red: 0.05, green: 0.25, blue: 0.6) : Color(white: 0.5), lineWidth: 1)
        case .aero:
            Ellipse().fill(LinearGradient(colors: [.white.opacity(0.85), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.72, height: size * 0.42).frame(maxHeight: .infinity, alignment: .top).padding(.top, size * 0.05)
            Circle().stroke(Color.white.opacity(0.7), lineWidth: 1.2)
        case .retro:
            RetroBevel()
        case .hacker:
            Rectangle().stroke(Era.hackerGreen, lineWidth: 1.5)
        default:
            EmptyView()
        }
    }
}

/// Raised 3D edge: light top/left, dark bottom/right (90s desktop buttons). `sunken` flips it.
struct RetroBevel: View {
    var sunken = false
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let light = Color.white, dark = Color(white: 0.3), black = Color.black
            ZStack {
                Path { p in p.move(to: CGPoint(x: 0, y: h)); p.addLine(to: .zero); p.addLine(to: CGPoint(x: w, y: 0)) }
                    .stroke(sunken ? dark : light, lineWidth: 2)
                Path { p in p.move(to: CGPoint(x: w, y: 0)); p.addLine(to: CGPoint(x: w, y: h)); p.addLine(to: CGPoint(x: 0, y: h)) }
                    .stroke(sunken ? light : black, lineWidth: 2)
                Path { p in p.move(to: CGPoint(x: w - 2, y: 2)); p.addLine(to: CGPoint(x: w - 2, y: h - 2)); p.addLine(to: CGPoint(x: 2, y: h - 2)) }
                    .stroke(sunken ? Color(white: 0.85) : dark, lineWidth: 1.5)
            }
        }
    }
}

/// A full PIN pad in an era's style.
struct EraKeypad: View {
    var era: Era
    var order: [Int]
    var press: (String) -> Void
    var backspace: () -> Void
    var submit: () -> Void

    var body: some View {
        let tight = era == .ios6 || era.mono
        let gapX: CGFloat = tight ? 6 : 20, gapY: CGFloat = tight ? 6 : 14
        let content = VStack(spacing: gapY) {
            ForEach(0..<3, id: \.self) { r in
                HStack(spacing: gapX) { ForEach(0..<3, id: \.self) { c in digit(order[r * 3 + c]) } }
            }
            HStack(spacing: gapX) {
                Button(action: backspace) { EraKey(era: era, label: era == .hacker ? "DEL" : era == .retro ? "Clear" : "Delete", symbol: era == .android || era == .aero ? "delete.left" : nil, role: .action) }.buttonStyle(.hit)
                digit(order[9])
                Button(action: submit) { EraKey(era: era, label: era == .hacker ? "EXEC" : "OK", symbol: era == .android || era == .aero ? "checkmark" : nil, role: .primary) }.buttonStyle(.hit)
            }
        }
        if era == .ios6 {
            content.padding(8).background(RoundedRectangle(cornerRadius: 8).fill(Color(white: 0.08)))
        } else if era == .retro {
            content.padding(10).background(Color(white: 0.75)).overlay(RetroBevel())
        } else {
            content
        }
    }

    private func digit(_ d: Int) -> some View {
        Button { press("\(d)") } label: { EraKey(era: era, label: "\(d)", sub: PinSkinStyle.letters["\(d)"]) }.buttonStyle(.hit)
    }
}

/// Slide-to-unlock tracks for the newer eras.
struct SlideIOS26: View {
    var onDone: () -> Void
    var body: some View {
        EraSlideTrack(width: 320, knob: 58, height: 66, onDone: onDone) { p in
            ZStack {
                Capsule().fill(LinearGradient(colors: [.white.opacity(0.2), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                Capsule().stroke(LinearGradient(colors: [.white.opacity(0.8), .white.opacity(0.1), .white.opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
                Text("slide to unlock").font(.system(size: 20, weight: .regular)).modifier(Shimmer(base: .white.opacity(0.6))).padding(.leading, 40).opacity(1 - p * 1.4)
            }
        } knobView: {
            EraKey(era: .ios26, label: "", symbol: "chevron.right", role: .primary, size: 58)
        }
    }
}

struct SlideAero: View {
    var onDone: () -> Void
    var body: some View {
        EraSlideTrack(width: 330, knob: 60, height: 64, onDone: onDone) { p in
            ZStack {
                Capsule().fill(LinearGradient(colors: [Color(red: 0.55, green: 0.85, blue: 1), Color(red: 0.1, green: 0.5, blue: 0.85)], startPoint: .top, endPoint: .bottom))
                Capsule().fill(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.05)], startPoint: .top, endPoint: .center)).padding(3)
                Capsule().stroke(Color.white.opacity(0.8), lineWidth: 1.2)
                Text("slide to unlock").font(.system(size: 19, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                    .shadow(color: Color(red: 0, green: 0.25, blue: 0.5).opacity(0.7), radius: 1, y: 1).padding(.leading, 44).opacity(1 - p * 1.4)
            }
        } knobView: {
            EraKey(era: .aero, label: "", symbol: "arrow.right", role: .primary, size: 56)
        }
    }
}

struct SlideRetro: View {
    var onDone: () -> Void
    var body: some View {
        EraSlideTrack(width: 330, knob: 36, knobWidth: 60, height: 44, onDone: onDone) { p in
            ZStack {
                Rectangle().fill(Color(white: 0.75)).overlay(RetroBevel(sunken: true))
                Text("Slide to unlock").font(.system(size: 15, weight: .bold, design: .monospaced)).foregroundStyle(.black)
                    .padding(.leading, 60).opacity(1 - p * 1.4)
            }
        } knobView: {
            EraKey(era: .retro, label: "", symbol: "arrowtriangle.right.fill", role: .action, size: 50).frame(width: 60, height: 36)
        }
    }
}

struct SlideHacker: View {
    var onDone: () -> Void
    var body: some View {
        EraSlideTrack(width: 340, knob: 50, height: 50, onDone: onDone) { p in
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.black).overlay(Rectangle().stroke(Era.hackerGreen, lineWidth: 1.5))
                Rectangle().fill(Era.hackerGreen.opacity(0.25)).frame(width: 340 * p)
                Text("> drag to breach_").font(.system(size: 16, weight: .bold, design: .monospaced)).foregroundStyle(Era.hackerGreen)
                    .padding(.leading, 64).opacity(1 - p * 1.4)
            }
            .shadow(color: Era.hackerGreen.opacity(0.5), radius: 5)
        } knobView: {
            Text(">>").font(.system(size: 18, weight: .black, design: .monospaced)).foregroundStyle(.black)
                .frame(width: 44, height: 44).background(Era.hackerGreen)
        }
    }
}

/// Drag a knob along a track to the end.
private struct EraSlideTrack<Track: View, Knob: View>: View {
    var width: CGFloat
    var knob: CGFloat
    var knobWidth: CGFloat? = nil
    var height: CGFloat
    var onDone: () -> Void
    @ViewBuilder var track: (Double) -> Track
    @ViewBuilder var knobView: () -> Knob
    @State private var x: CGFloat = 0
    var body: some View {
        let kw = knobWidth ?? knob
        let inset = (height - knob) / 2, travel = width - kw - inset * 2
        ZStack(alignment: .leading) {
            track(Double(x / max(travel, 1)))
            knobView()
                .frame(width: kw, height: knob)
                .offset(x: inset + x)
                .gesture(DragGesture()
                    .onChanged { v in
                        let nx = min(max(0, v.translation.width), travel)
                        if Int(nx / 30) != Int(x / 30) { Haptics.align() }
                        x = nx
                    }
                    .onEnded { _ in if x > travel - 8 { onDone() } else { withAnimation(.spring(duration: 0.35)) { x = 0 } } })
        }
        .frame(width: width, height: height)
    }
}

/// Prompt + entered-digit display in an era's style.
struct EraCodeDisplay: View {
    var era: Era
    var prompt: String
    var filled: Int
    var total: Int
    var body: some View {
        let title = prompt == "Enter PIN" ? "Enter Passcode" : prompt
        VStack(spacing: 12) {
            switch era {
            case .ios6:
                Text(title).font(.system(size: 18, weight: .bold)).shadow(color: .black.opacity(0.6), radius: 0, y: -1)
                if total <= 8 {
                    HStack(spacing: 10) {
                        ForEach(0..<total, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 4).fill(LinearGradient(colors: [Color(white: 0.85), .white], startPoint: .top, endPoint: .bottom))
                                .overlay(Circle().fill(Color.black).frame(width: 11).opacity(i < filled ? 1 : 0))
                                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.black.opacity(0.5), lineWidth: 1))
                                .frame(width: 44, height: 40)
                        }
                    }
                } else { DotsView(filled: filled, total: total) }
            case .aqua:
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(filled == 0 ? " " : String(repeating: "•", count: min(filled, 24)))
                    .font(.system(size: 18, weight: .bold)).foregroundStyle(Color(white: 0.15))
                    .frame(width: 230, height: 26)
                    .background(RoundedRectangle(cornerRadius: 3).fill(.white))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(red: 0.35, green: 0.6, blue: 0.95), lineWidth: 2.5).padding(-2))
            case .aero:
                Text(title).font(.system(size: 18, weight: .semibold, design: .rounded)).shadow(color: Color(red: 0, green: 0.3, blue: 0.5), radius: 2)
                HStack(spacing: 12) {
                    ForEach(0..<min(total, 16), id: \.self) { i in
                        Circle().fill(i < filled ? AnyShapeStyle(RadialGradient(colors: [Color(red: 0.7, green: 1, blue: 0.6), Color(red: 0.1, green: 0.6, blue: 0.25)], center: .top, startRadius: 1, endRadius: 12)) : AnyShapeStyle(Color.white.opacity(0.25)))
                            .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 1)).frame(width: 15, height: 15)
                    }
                }
            case .android:
                Text(title).font(.system(size: 17, weight: .medium))
                HStack(spacing: 12) {
                    ForEach(0..<min(total, 16), id: \.self) { i in
                        Circle().fill(i < filled ? era.tint : Color.white.opacity(0.2)).frame(width: 12, height: 12)
                    }
                }
            case .ios7, .ios26:
                Text(title).font(.system(size: 19, weight: era == .ios7 ? .light : .regular))
                IOSDots(filled: filled, total: total)
            case .retro:
                Text(title).font(.system(size: 14, weight: .bold, design: .monospaced))
                Text(String(repeating: "*", count: min(filled, 24)) + " ")
                    .font(.system(size: 18, weight: .bold, design: .monospaced)).foregroundStyle(.black)
                    .frame(width: 230, height: 28, alignment: .leading).padding(.leading, 6)
                    .background(Color.white).overlay(RetroBevel(sunken: true))
            case .hacker:
                TimelineView(.periodic(from: .now, by: 0.5)) { t in
                    let blink = Int(t.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
                    VStack(alignment: .leading, spacing: 4) {
                        Text("> AUTH REQUIRED").opacity(0.7)
                        Text("> ACCESS CODE: " + String(repeating: "*", count: min(filled, 24)) + (blink ? "█" : " "))
                    }
                    .font(.system(size: 16, weight: .bold, design: .monospaced)).foregroundStyle(Era.hackerGreen)
                    .shadow(color: Era.hackerGreen.opacity(0.6), radius: 4)
                    .frame(width: 280, alignment: .leading)
                }
            }
        }
    }
}

// MARK: - Pattern lock drawn in each era's style

enum EraPattern {
    static func draw(_ g: inout GraphicsContext, era: Era, size: Int, step: CGFloat, path: [Int], finger: CGPoint?, center: (Int) -> CGPoint) {
        var line = Path()
        for (k, i) in path.enumerated() { k == 0 ? line.move(to: center(i)) : line.addLine(to: center(i)) }
        if let f = finger, !path.isEmpty { line.addLine(to: f) }
        drawLine(&g, era: era, line: line, step: step)
        let on = Set(path)
        for i in 0..<(size * size) { drawDot(&g, era: era, c: center(i), step: step, lit: on.contains(i)) }
    }

    private static func circle(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
    private static func lg(_ colors: [Color], _ c: CGPoint, _ r: CGFloat) -> GraphicsContext.Shading {
        .linearGradient(Gradient(colors: colors), startPoint: CGPoint(x: c.x, y: c.y - r), endPoint: CGPoint(x: c.x, y: c.y + r))
    }
    private static func rg(_ colors: [Color], _ c: CGPoint, _ r: CGFloat, _ off: CGFloat = 0.4) -> GraphicsContext.Shading {
        .radialGradient(Gradient(colors: colors), center: CGPoint(x: c.x, y: c.y + r * off), startRadius: 0, endRadius: r * 1.4)
    }
    /// Glossy highlight across the top of a round dot.
    private static func gloss(_ g: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat, _ a: Double = 0.85) {
        let e = Path(ellipseIn: CGRect(x: c.x - r * 0.62, y: c.y - r * 0.9, width: r * 1.24, height: r * 0.8))
        g.fill(e, with: .linearGradient(Gradient(colors: [.white.opacity(a), .white.opacity(0.05)]),
                                        startPoint: CGPoint(x: c.x, y: c.y - r * 0.9), endPoint: CGPoint(x: c.x, y: c.y - r * 0.1)))
    }

    private static func drawLine(_ g: inout GraphicsContext, era: Era, line: Path, step: CGFloat) {
        func stroke(_ c: Color, _ w: CGFloat, cap: CGLineCap = .round, dash: [CGFloat] = []) {
            g.stroke(line, with: .color(c), style: StrokeStyle(lineWidth: max(1, w), lineCap: cap, lineJoin: cap == .round ? .round : .miter, dash: dash))
        }
        switch era {
        case .ios6:
            stroke(Color(red: 0.02, green: 0.15, blue: 0.45), step * 0.14)
            stroke(Era.ios6.tint, step * 0.1)
            stroke(.white.opacity(0.35), step * 0.025)
        case .ios7:
            stroke(.white.opacity(0.85), max(2, step * 0.025))
        case .ios26:
            stroke(.white.opacity(0.18), step * 0.2)
            stroke(.white.opacity(0.55), step * 0.07)
        case .aqua:
            stroke(Color(red: 0.02, green: 0.22, blue: 0.6), step * 0.15)
            stroke(Era.aqua.tint, step * 0.12)
            stroke(.white.opacity(0.55), step * 0.03)
        case .aero:
            stroke(Era.aero.tint.opacity(0.3), step * 0.28)
            stroke(Era.aero.tint.opacity(0.85), step * 0.11)
            stroke(.white.opacity(0.7), step * 0.03)
        case .android:
            stroke(Color(red: 0.2, green: 0.71, blue: 0.9).opacity(0.55), step * 0.1)
        case .retro:
            stroke(Era.retro.tint, step * 0.09, cap: .square)
        case .hacker:
            stroke(Era.hackerGreen.opacity(0.25), step * 0.12)
            stroke(Era.hackerGreen, max(2, step * 0.03), cap: .butt, dash: [step * 0.08, step * 0.05])
        }
    }

    private static func drawDot(_ g: inout GraphicsContext, era: Era, c: CGPoint, step: CGFloat, lit: Bool) {
        switch era {
        case .ios6:
            // Brushed-metal ring with a dark well that lights up blue.
            let R = step * 0.24, r = step * 0.13
            g.fill(circle(c, R), with: lg([Color(white: 0.95), Color(white: 0.55), Color(white: 0.8)], c, R))
            g.stroke(circle(c, R), with: .color(.black.opacity(0.6)), lineWidth: 1)
            g.fill(circle(c, r), with: lit ? rg([Color(red: 0.6, green: 0.85, blue: 1), Color(red: 0.05, green: 0.35, blue: 0.9)], c, r) : lg([Color(white: 0.05), Color(white: 0.3)], c, r))
            if lit { gloss(&g, c, r, 0.7) }
        case .ios7:
            let r = step * 0.16
            if lit { g.fill(circle(c, r), with: .color(.white)) }
            g.stroke(circle(c, r), with: .color(.white.opacity(lit ? 1 : 0.8)), lineWidth: max(1.2, step * 0.012))
        case .ios26:
            let r = step * 0.22
            if lit { g.fill(circle(c, r * 1.35), with: .color(.white.opacity(0.12))) }
            g.fill(circle(c, r), with: lg([.white.opacity(lit ? 0.6 : 0.22), .white.opacity(lit ? 0.3 : 0.05)], c, r))
            g.stroke(circle(c, r), with: .linearGradient(Gradient(colors: [.white.opacity(0.9), .white.opacity(0.1), .white.opacity(0.45)]),
                                                         startPoint: CGPoint(x: c.x - r, y: c.y - r), endPoint: CGPoint(x: c.x + r, y: c.y + r)), lineWidth: 1.2)
            gloss(&g, c, r, 0.4)
        case .aqua:
            // Gel sphere: graphite when idle, Aqua blue when hit.
            let r = step * 0.2
            g.fill(circle(c, r), with: lit ? rg([Color(red: 0.55, green: 0.85, blue: 1), Color(red: 0.03, green: 0.35, blue: 0.9)], c, r)
                                          : rg([Color(white: 0.92), Color(white: 0.55)], c, r))
            g.stroke(circle(c, r), with: .color(lit ? Color(red: 0.02, green: 0.22, blue: 0.6) : Color(white: 0.4)), lineWidth: 1)
            gloss(&g, c, r)
        case .aero:
            // Shiny bubble with a halo when lit.
            let r = step * 0.22
            if lit { g.fill(circle(c, r * 1.6), with: .radialGradient(Gradient(colors: [Era.aero.tint.opacity(0.45), .clear]), center: c, startRadius: r * 0.8, endRadius: r * 1.6)) }
            g.fill(circle(c, r), with: lit ? rg([Color(red: 0.75, green: 1, blue: 0.6), Color(red: 0.1, green: 0.6, blue: 0.25)], c, r)
                                          : rg([Color(red: 0.6, green: 0.92, blue: 1), Color(red: 0.05, green: 0.45, blue: 0.8)], c, r))
            g.stroke(circle(c, r), with: .color(.white.opacity(0.75)), lineWidth: 1.2)
            gloss(&g, c, r)
        case .android:
            let blue = Color(red: 0.2, green: 0.71, blue: 0.9)
            g.fill(circle(c, step * 0.06), with: .color(lit ? blue : .white.opacity(0.6)))
            if lit {
                g.fill(circle(c, step * 0.28), with: .color(blue.opacity(0.12)))
                g.stroke(circle(c, step * 0.28), with: .color(blue), lineWidth: max(1.5, step * 0.02))
            }
        case .retro:
            // Square 3D buttons that press in (navy) when hit.
            let s = step * 0.34
            let r = CGRect(x: c.x - s / 2, y: c.y - s / 2, width: s, height: s)
            g.fill(Path(r), with: .color(lit ? Era.retro.tint : Color(white: 0.75)))
            var tl = Path(); tl.move(to: CGPoint(x: r.minX, y: r.maxY)); tl.addLine(to: r.origin); tl.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            var br = Path(); br.move(to: CGPoint(x: r.maxX, y: r.minY)); br.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); br.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            g.stroke(tl, with: .color(lit ? .black : .white), lineWidth: 2)
            g.stroke(br, with: .color(lit ? .white : .black), lineWidth: 2)
        case .hacker:
            // [ ] brackets that fill with a glowing block.
            let s = step * 0.3
            let r = CGRect(x: c.x - s / 2, y: c.y - s / 2, width: s, height: s)
            let green = Era.hackerGreen
            var br = Path()
            let k = s * 0.25
            br.move(to: CGPoint(x: r.minX + k, y: r.minY)); br.addLine(to: CGPoint(x: r.minX, y: r.minY)); br.addLine(to: CGPoint(x: r.minX, y: r.maxY)); br.addLine(to: CGPoint(x: r.minX + k, y: r.maxY))
            br.move(to: CGPoint(x: r.maxX - k, y: r.minY)); br.addLine(to: CGPoint(x: r.maxX, y: r.minY)); br.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); br.addLine(to: CGPoint(x: r.maxX - k, y: r.maxY))
            if lit { g.fill(circle(c, s * 0.9), with: .radialGradient(Gradient(colors: [green.opacity(0.35), .clear]), center: c, startRadius: 0, endRadius: s * 0.9)) }
            g.stroke(br, with: .color(green.opacity(lit ? 1 : 0.55)), lineWidth: max(1.5, step * 0.02))
            let inner = r.insetBy(dx: s * 0.28, dy: s * 0.28)
            g.fill(Path(inner), with: .color(lit ? green : green.opacity(0.2)))
        }
    }
}
