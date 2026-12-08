import SwiftUI
import AppKit

// MARK: - Keyboard capture

/// Routes key events to the method on screen. Fed by the card's KeyFeeder view (normal use) and by
/// LockInputBridge (lock screen). Pure SwiftUI on the receiving side, so methods can be rasterised crisply.
final class KeyRouter {
    static let shared = KeyRouter()
    final class Box { var onKey: ((NSEvent) -> Void)?; var onKeyUp: ((NSEvent) -> Void)? }
    private var stack: [Box] = []
    func push(_ b: Box) { stack.removeAll { $0 === b }; stack.append(b) }
    func remove(_ b: Box) { stack.removeAll { $0 === b } }
    @discardableResult func dispatch(_ e: NSEvent) -> Bool {
        guard let b = stack.last else { return false }
        switch e.type {
        case .keyDown: b.onKey?(e)
        case .keyUp: b.onKeyUp?(e)
        default: return false
        }
        return true
    }
}

/// Invisible: registers a key handler while on screen.
struct KeyCatcher: View {
    var onKey: (NSEvent) -> Void
    var onKeyUp: ((NSEvent) -> Void)? = nil
    @State private var box = KeyRouter.Box()
    var body: some View {
        box.onKey = onKey
        box.onKeyUp = onKeyUp
        return Color.clear
            .onAppear { KeyRouter.shared.push(box) }
            .onDisappear { KeyRouter.shared.remove(box) }
    }
}

/// The one real NSView that takes keyboard focus in the card window and hands keys to KeyRouter.
final class KeyFeederView: NSView {
    override var acceptsFirstResponder: Bool { true }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        DispatchQueue.main.async { [weak self] in self?.window?.makeFirstResponder(self) }
    }
    override func keyDown(with event: NSEvent) { if !KeyRouter.shared.dispatch(event) { super.keyDown(with: event) } }
    override func keyUp(with event: NSEvent) { if !KeyRouter.shared.dispatch(event) { super.keyUp(with: event) } }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // Cmd+V etc. while the card has focus.
        event.modifierFlags.contains(.command) && KeyRouter.shared.dispatch(event)
    }
}

struct KeyFeeder: NSViewRepresentable {
    func makeNSView(context: Context) -> KeyFeederView { KeyFeederView() }
    func updateNSView(_ v: KeyFeederView, context: Context) {}
}

/// Simple bar (pure SwiftUI, so it rasterises crisply).
struct ProgressBar: View {
    var value: Double
    var total: Double = 1
    @Environment(\.theme) var theme
    var body: some View {
        let f = total > 0 ? min(1, max(0, value / total)) : 0
        Capsule().fill(Color.white.opacity(0.15))
            .overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(theme.accent).frame(width: g.size.width * f) } }
            .frame(height: 6)
            .animation(.easeOut(duration: 0.15), value: f)
    }
}

/// Text entry drawn in SwiftUI and fed by KeyRouter, so it works on the lock screen.
struct CardTextField: View {
    @Binding var text: String
    var prompt: String
    var secure = false
    var monospaced = false
    var onSubmit: () -> Void
    @Environment(\.theme) var theme
    var body: some View {
        HStack(spacing: 1) {
            if text.isEmpty {
                Caret()
                Text(prompt).opacity(0.4)
            } else {
                Text(secure ? String(repeating: "•", count: text.count) : text)
                    .lineLimit(1).truncationMode(.head)
                Caret()
            }
            Spacer(minLength: 0)
        }
        .font(monospaced ? .body.monospaced() : .body)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .frame(width: 300)
        .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(theme.accent.opacity(0.5), lineWidth: 1))
        .background(KeyCatcher { e in TextKeys.apply(e, to: &text, submit: onSubmit) })
    }
}

enum TextKeys {
    static func apply(_ e: NSEvent, to text: inout String, submit: () -> Void) {
        switch e.keyCode {
        case 51: if !text.isEmpty { text.removeLast() }; Synth.shared.click(); return
        case 36, 76: submit(); return
        case 53, 123, 124, 125, 126, 48: return
        default: break
        }
        if e.modifierFlags.contains(.command) {
            if e.charactersIgnoringModifiers == "v", let p = NSPasteboard.general.string(forType: .string) { text += p }
            if e.charactersIgnoringModifiers == "a" || e.charactersIgnoringModifiers == "x" { text = "" }
            return
        }
        guard let c = e.characters, !c.isEmpty, c.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) else { return }
        text += c
        Synth.shared.click()
    }
}

private struct Caret: View {
    @Environment(\.theme) var theme
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { tl in
            let on = Int(tl.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
            Rectangle().fill(theme.accent).frame(width: 2, height: 18).opacity(on ? 1 : 0)
        }
    }
}

/// Plain button whose whole frame is clickable (not just the glyphs).
struct HitButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
extension ButtonStyle where Self == HitButtonStyle { static var hit: HitButtonStyle { HitButtonStyle() } }

// MARK: - Dots / keypad

struct DotsView: View {
    var filled: Int
    var total: Int
    @Environment(\.theme) var theme
    var body: some View {
        if max(total, filled) > 16 {
            HStack(spacing: 8) {
                ProgressBar(value: Double(min(filled, total)), total: Double(max(total, 1))).frame(width: 160).tint(theme.accent)
                Text("\(filled) / \(total)").font(.callout.monospacedDigit())
            }
        } else {
            HStack(spacing: 10) {
                ForEach(0..<max(total, filled), id: \.self) { i in
                    Circle().fill(i < filled ? theme.accent : Color.white.opacity(0.2)).frame(width: 12, height: 12)
                }
            }
            .animation(.easeOut(duration: 0.12), value: filled)
        }
    }
}

struct Keypad: View {
    @Binding var text: String
    var maxLength = 12
    var scramble = false
    var onSubmit: () -> Void
    @State private var order: [Int] = Array(1...9) + [0]
    @Environment(\.theme) var theme
    @Environment(\.methodSkin) var skin

    var body: some View {
        keys
            .onAppear { if scramble { order = (0...9).shuffled() } }
            .background(KeyCatcher { e in
                if let c = e.characters, c.count == 1, c.first!.isNumber { press(c) }
                else if e.keyCode == 51 { backspace() }
                else if e.keyCode == 36 || e.keyCode == 76 { onSubmit() }
            })
    }

    @ViewBuilder private var keys: some View {
        switch skin {
        case _ where Era(skin: skin) != nil:
            EraKeypad(era: Era(skin: skin)!, order: order, press: press, backspace: backspace, submit: onSubmit)
        case "ios-legacy":
            VStack(spacing: 14) {
                ForEach(0..<3, id: \.self) { r in
                    HStack(spacing: 22) { ForEach(0..<3, id: \.self) { c in tap("\(order[r * 3 + c])") { IOSKey(digit: "\(order[r * 3 + c])") } } }
                }
                HStack(spacing: 22) {
                    Button(action: backspace) { Text("Delete").font(.system(size: 15)).frame(width: 76, height: 76) }.buttonStyle(.hit)
                    tap("\(order[9])") { IOSKey(digit: "\(order[9])") }
                    Button(action: onSubmit) { Text("OK").font(.system(size: 15, weight: .semibold)).frame(width: 76, height: 76) }.buttonStyle(.hit)
                }
            }
        case "atm":
            HStack(alignment: .top, spacing: 14) {
                Grid(horizontalSpacing: 8, verticalSpacing: 10) {
                    ForEach(0..<3, id: \.self) { r in
                        GridRow { ForEach(0..<3, id: \.self) { c in tap("\(order[r * 3 + c])") { ATMKey(label: "\(order[r * 3 + c])") } } }
                    }
                    GridRow { Color.clear.frame(width: 64, height: 46); tap("\(order[9])") { ATMKey(label: "\(order[9])") }; Color.clear.frame(width: 64, height: 46) }
                }
                VStack(spacing: 10) {
                    Button { text = ""; Synth.shared.click() } label: { ATMKey(label: "CANCEL", color: .red) }.buttonStyle(.hit)
                    Button(action: backspace) { ATMKey(label: "CLEAR", color: Color(red: 0.85, green: 0.7, blue: 0)) }.buttonStyle(.hit)
                    Color.clear.frame(width: 64, height: 46)
                    Button(action: onSubmit) { ATMKey(label: "ENTER", color: Color(red: 0, green: 0.6, blue: 0.25)) }.buttonStyle(.hit)
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 10).fill(LinearGradient(colors: [Color(white: 0.45), Color(white: 0.25)], startPoint: .top, endPoint: .bottom)))
        case "retro":
            VStack(spacing: 10) {
                HStack(spacing: 14) {
                    Button(action: backspace) { RetroKey(digit: "C") }.buttonStyle(.hit)
                    Button(action: onSubmit) { Image(systemName: "phone.fill").foregroundStyle(.green).frame(width: 62, height: 40)
                        .background(Ellipse().fill(Color(white: 0.2))).overlay(Ellipse().stroke(Color(white: 0.5), lineWidth: 1)) }.buttonStyle(.hit)
                }
                ForEach(0..<3, id: \.self) { r in
                    HStack(spacing: 10) { ForEach(0..<3, id: \.self) { c in tap("\(order[r * 3 + c])") { RetroKey(digit: "\(order[r * 3 + c])") } } }
                }
                HStack(spacing: 10) {
                    RetroKey(digit: "*").opacity(0.5)
                    tap("\(order[9])") { RetroKey(digit: "\(order[9])") }
                    RetroKey(digit: "#").opacity(0.5)
                }
            }
        default:
            let cols = Array(repeating: GridItem(.fixed(58), spacing: 10), count: 3)
            LazyVGrid(columns: cols, spacing: 8) {
                ForEach(0..<9, id: \.self) { i in key("\(order[i])") }
                Button(action: backspace) { Image(systemName: "delete.left").frame(width: 58, height: 40) }
                    .buttonStyle(.hit)
                key("\(order[9])")
                Button(action: onSubmit) { Image(systemName: "arrow.right.circle.fill").font(.title2).foregroundStyle(theme.accent).frame(width: 58, height: 40) }
                    .buttonStyle(.hit)
            }
        }
    }

    private func tap<L: View>(_ d: String, @ViewBuilder _ label: () -> L) -> some View {
        Button { press(d) } label: { label() }.buttonStyle(.hit)
    }

    private func backspace() { if !text.isEmpty { text.removeLast(); Synth.shared.click() } }

    private func press(_ d: String) {
        guard text.count < maxLength else { return }
        text += d
        Synth.shared.click()
    }

    private func key(_ d: String) -> some View {
        Button { press(d) } label: {
            Text(d).font(.title2.weight(.medium)).frame(width: 58, height: 40)
                .glassOr(theme, fill: AnyShapeStyle(Color.white.opacity(0.12)), in: Capsule(), interactive: true)
        }
        .buttonStyle(.hit)
    }
}

/// Generic numeric code entry used by PIN, time PIN, battery PIN, bypass codes, etc.
struct CodeEntry: View {
    var length: Int?          // auto-submit when reached
    var maxLength = 12
    var scramble = false
    var prompt: String
    var check: (String) -> Void
    @State private var code = ""
    @Environment(\.methodSkin) var skin

    var body: some View {
        VStack(spacing: Era(skin: skin) != nil ? 18 : 10) {
            switch skin {
            case "atm":
                LCDDisplay(text: String(repeating: "*", count: min(code.count, 40)) + (code.count > 40 ? "…\(code.count)" : ""),
                           caption: "PLEASE ENTER YOUR PIN", green: false)
            case "retro":
                LCDDisplay(text: String(repeating: "*", count: min(code.count, 40)) + (code.count > 40 ? "…\(code.count)" : ""),
                           caption: prompt.uppercased(), green: true)
            case _ where Era(skin: skin) != nil:
                EraCodeDisplay(era: Era(skin: skin)!, prompt: prompt, filled: code.count, total: length ?? max(4, code.count))
            default:
                Text(prompt).font(.subheadline).opacity(0.8)
                DotsView(filled: code.count, total: length ?? max(4, code.count))
            }
            Keypad(text: $code, maxLength: maxLength, scramble: scramble) { submit() }
        }
        .onChange(of: code) { _, v in if let l = length, v.count == l { submit() } }
    }

    private func submit() {
        guard !code.isEmpty else { return }
        let c = code
        code = ""
        check(c)
    }
}

/// Hollow circles that fill in, passcode-style.
struct IOSDots: View {
    var filled: Int
    var total: Int
    var body: some View {
        if total > 16 {
            DotsView(filled: filled, total: total)
        } else {
            HStack(spacing: 18) {
                ForEach(0..<total, id: \.self) { i in
                    Circle().strokeBorder(.white, lineWidth: 1.3).background(Circle().fill(i < filled ? Color.white : .clear))
                        .frame(width: 13, height: 13)
                }
            }
        }
    }
}

// MARK: - On-screen keyboard (for when the lock screen won't give us real key focus)

struct OnScreenKeyboard: View {
    @Binding var text: String
    var onSubmit: () -> Void
    @State private var shift = false
    @State private var symbols = false

    private var rows: [[String]] {
        symbols ? [["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"], ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""], [".", ",", "?", "!", "'", "#", "%", "*", "+", "="]]
                : [["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"], ["a", "s", "d", "f", "g", "h", "j", "k", "l"], ["z", "x", "c", "v", "b", "n", "m"]]
    }

    var body: some View {
        VStack(spacing: 5) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(row, id: \.self) { k in
                        key(shift ? k.uppercased() : k) { text += shift ? k.uppercased() : k; shift = false }
                    }
                }
            }
            HStack(spacing: 4) {
                key(shift ? "⇧" : "⇪", width: 40) { shift.toggle() }
                key(symbols ? "abc" : "123", width: 44) { symbols.toggle() }
                key("space", width: 150) { text += " " }
                key("⌫", width: 40) { if !text.isEmpty { text.removeLast() } }
                key("⏎", width: 44, onSubmit)
            }
        }
        .font(.system(size: 13, weight: .medium))
    }

    private func key(_ label: String, width: CGFloat = 30, _ action: @escaping () -> Void) -> some View {
        Button { action(); Synth.shared.click() } label: {
            Text(label).frame(width: width, height: 28).background(Color.white.opacity(0.13), in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.hit)
    }
}

/// Text secret entry: real SecureField + optional on-screen keyboard.
struct SecretTextEntry: View {
    var prompt: String
    var secure = true
    var check: (String) -> Void
    @State private var text = ""
    @State private var showKeyboard = true   // physical typing can't reach the card on the lock screen

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                CardTextField(text: $text, prompt: prompt, secure: secure, onSubmit: submit)
                Button { showKeyboard.toggle() } label: { Image(systemName: "keyboard").frame(width: 30, height: 30) }
                Button(action: submit) { Image(systemName: "arrow.right.circle.fill").font(.title2).frame(width: 30, height: 30) }
            }
            if showKeyboard { OnScreenKeyboard(text: $text, onSubmit: submit) }
        }
    }

    private func submit() {
        guard !text.isEmpty else { return }
        let t = text
        text = ""
        check(t)
    }
}

// MARK: - Pattern grid (1×1 … 50×50)

struct PatternGrid: View {
    var size: Int
    var onComplete: ([Int]) -> Void
    @State private var path: [Int] = []
    @State private var finger: CGPoint?
    @Environment(\.theme) var theme
    @Environment(\.methodSkin) var skin

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let step = side / CGFloat(size)
            let center = { (i: Int) in CGPoint(x: step * (CGFloat(i % size) + 0.5), y: step * (CGFloat(i / size) + 0.5)) }
            ZStack {
                let st = PatternSkinStyle.make(skin, accent: theme.accent)
                let path = self.path, finger = self.finger   // read in body so the Canvas redraws while drawing
                Canvas { g, _ in
                    if let era = Era(skin: skin) {
                        EraPattern.draw(&g, era: era, size: size, step: step, path: path, finger: finger, center: center)
                        return
                    }
                    // Line first, dots on top. Canvas keeps 50×50 (2,500 dots) smooth.
                    var line = Path()
                    for (k, i) in path.enumerated() { k == 0 ? line.move(to: center(i)) : line.addLine(to: center(i)) }
                    if let f = finger, !path.isEmpty { line.addLine(to: f) }
                    let lw = st.lineWidth(step)
                    if st.glow { g.stroke(line, with: .color(st.line.opacity(0.35)), style: StrokeStyle(lineWidth: lw * 3.5, lineCap: .round, lineJoin: .round)) }
                    g.stroke(line, with: .color(st.line), style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round))
                    let on = Set(path)
                    let d = max(2, step * st.dotScale)
                    for i in 0..<(size * size) {
                        let c = center(i)
                        let lit = on.contains(i)
                        let r = CGRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d)
                        if st.glow && lit {
                            let gr = r.insetBy(dx: -d * 0.6, dy: -d * 0.6)
                            g.fill(Path(ellipseIn: gr), with: .color(st.dotOn.opacity(0.3)))
                        }
                        let shape = st.star ? PatternSkinStyle.starPath(in: lit ? r.insetBy(dx: -d * 0.3, dy: -d * 0.3) : r) : Path(ellipseIn: r)
                        g.fill(shape, with: .color(lit ? st.dotOn : st.dot))
                        if st.ring && lit {
                            let rr = r.insetBy(dx: -step * 0.16, dy: -step * 0.16)
                            g.stroke(Path(ellipseIn: rr), with: .color(st.dotOn), lineWidth: max(1.5, step * 0.03))
                        }
                    }
                }
            }
            .frame(width: side, height: side)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    finger = v.location
                    let col = Int(v.location.x / step), row = Int(v.location.y / step)
                    guard col >= 0, col < size, row >= 0, row < size else { return }
                    let i = row * size + col
                    let c = center(i)
                    guard hypot(c.x - v.location.x, c.y - v.location.y) < step * 0.38, !path.contains(i) else { return }
                    if let last = path.last { for mid in between(last, i) where !path.contains(mid) { path.append(mid) } }
                    path.append(i)
                    Haptics.align()
                }
                .onEnded { _ in
                    finger = nil
                    let p = path
                    after(0.25) { path = [] }
                    if p.count >= 1 { onComplete(p) }
                })
        }
        .aspectRatio(1, contentMode: .fit)
    }

    /// Dots exactly on the straight line between two dots (so skipping over one includes it).
    private func between(_ a: Int, _ b: Int) -> [Int] {
        let (r1, c1, r2, c2) = (a / size, a % size, b / size, b % size)
        let dr = r2 - r1, dc = c2 - c1
        let g = gcd(abs(dr), abs(dc))
        guard g > 1 else { return [] }
        return (1..<g).map { k in (r1 + dr / g * k) * size + (c1 + dc / g * k) }
    }

    private func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
}

// MARK: - Doodle canvas + $1 unistroke recogniser

struct DoodleCanvas: View {
    var onComplete: ([CGPoint]) -> Void
    @State private var points: [CGPoint] = []
    @Environment(\.theme) var theme

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.07))
            Path { p in
                guard let f = points.first else { return }
                p.move(to: f)
                for pt in points.dropFirst() { p.addLine(to: pt) }
            }
            .stroke(theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            if points.isEmpty { Text("Click and drag to draw").opacity(0.4) }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { points.append($0.location) }
            .onEnded { _ in
                let p = points
                after(0.4) { points = [] }
                if p.count > 10 { onComplete(p) }
            })
    }
}

enum DollarOne {
    static let n = 64
    static let size: Double = 250

    static func normalize(_ pts: [CGPoint]) -> [CGPoint] {
        var p = resample(pts, n)
        let c = centroid(p)
        let angle = atan2(c.y - p[0].y, c.x - p[0].x)
        p = rotate(p, by: -angle)
        p = scale(p)
        let c2 = centroid(p)
        return p.map { CGPoint(x: $0.x - c2.x, y: $0.y - c2.y) }
    }

    /// 0…1 similarity.
    static func score(_ candidate: [CGPoint], _ template: [CGPoint]) -> Double {
        guard candidate.count == template.count, !candidate.isEmpty else { return 0 }
        let phi = 0.5 * (-1 + sqrt(5.0))
        var a = -Double.pi / 4, b = Double.pi / 4
        var x1 = phi * a + (1 - phi) * b, x2 = (1 - phi) * a + phi * b
        var f1 = dist(rotate(candidate, by: x1), template), f2 = dist(rotate(candidate, by: x2), template)
        while abs(b - a) > 0.035 {
            if f1 < f2 { b = x2; x2 = x1; f2 = f1; x1 = phi * a + (1 - phi) * b; f1 = dist(rotate(candidate, by: x1), template) }
            else { a = x1; x1 = x2; f1 = f2; x2 = (1 - phi) * a + phi * b; f2 = dist(rotate(candidate, by: x2), template) }
        }
        let d = min(f1, f2)
        return 1 - d / (0.5 * sqrt(2 * size * size))
    }

    static func encode(_ p: [CGPoint]) -> String { p.map { String(format: "%.1f,%.1f", $0.x, $0.y) }.joined(separator: ";") }
    static func decode(_ s: String) -> [CGPoint] {
        s.split(separator: ";").compactMap { pair in
            let c = pair.split(separator: ",").compactMap { Double($0) }
            return c.count == 2 ? CGPoint(x: c[0], y: c[1]) : nil
        }
    }

    private static func resample(_ pts: [CGPoint], _ n: Int) -> [CGPoint] {
        var pts = pts
        let total = zip(pts, pts.dropFirst()).reduce(0.0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
        let interval = total / Double(n - 1)
        var D = 0.0
        var out = [pts[0]]
        var i = 1
        while i < pts.count {
            let d = hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y)
            if D + d >= interval, d > 0 {
                let t = (interval - D) / d
                let q = CGPoint(x: pts[i - 1].x + t * (pts[i].x - pts[i - 1].x), y: pts[i - 1].y + t * (pts[i].y - pts[i - 1].y))
                out.append(q)
                pts.insert(q, at: i)
                D = 0
            } else { D += d }
            i += 1
        }
        while out.count < n { out.append(pts.last!) }
        return Array(out.prefix(n))
    }

    private static func centroid(_ p: [CGPoint]) -> CGPoint {
        CGPoint(x: p.map(\.x).reduce(0, +) / CGFloat(p.count), y: p.map(\.y).reduce(0, +) / CGFloat(p.count))
    }

    private static func rotate(_ p: [CGPoint], by a: Double) -> [CGPoint] {
        let c = centroid(p)
        return p.map { pt in
            CGPoint(x: (pt.x - c.x) * cos(a) - (pt.y - c.y) * sin(a) + c.x, y: (pt.x - c.x) * sin(a) + (pt.y - c.y) * cos(a) + c.y)
        }
    }

    private static func scale(_ p: [CGPoint]) -> [CGPoint] {
        let xs = p.map(\.x), ys = p.map(\.y)
        let w = max(1, xs.max()! - xs.min()!), h = max(1, ys.max()! - ys.min()!)
        return p.map { CGPoint(x: $0.x * size / w, y: $0.y * size / h) }
    }

    private static func dist(_ a: [CGPoint], _ b: [CGPoint]) -> Double {
        zip(a, b).reduce(0.0) { $0 + hypot($1.0.x - $1.1.x, $1.0.y - $1.1.y) } / Double(a.count)
    }
}

// MARK: - Force Touch pressure pad

final class PressurePadView: NSView {
    var onTap: ((Bool) -> Void)?        // true = hard (force click)
    private var maxStage = 0
    private var downAt = Date()
    override func mouseDown(with event: NSEvent) { maxStage = 1; downAt = Date(); needsDisplay = true }
    override func pressureChange(with event: NSEvent) {
        if event.stage > maxStage { maxStage = event.stage; if maxStage >= 2 { Haptics.align() } }
    }
    override func mouseUp(with event: NSEvent) {
        let hard = maxStage >= 2 || Date().timeIntervalSince(downAt) > 0.55 // long press = hard on mice
        onTap?(hard)
        maxStage = 0
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.withAlphaComponent(0.08).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 16, yRadius: 16).fill()
    }
}

struct PressurePad: NSViewRepresentable {
    var onTap: (Bool) -> Void
    func makeNSView(context: Context) -> PressurePadView {
        let v = PressurePadView()
        v.pressureConfiguration = NSPressureConfiguration(pressureBehavior: .primaryDeepClick)
        v.onTap = onTap
        return v
    }
    func updateNSView(_ v: PressurePadView, context: Context) { v.onTap = onTap }
}

// MARK: - Misc

struct ProgressRing: View {
    var progress: Double
    var lineWidth: CGFloat = 8
    @Environment(\.theme) var theme
    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.15), lineWidth: lineWidth)
            Circle().trim(from: 0, to: progress).stroke(theme.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)).rotationEffect(.degrees(-90))
        }
        .animation(.linear(duration: 0.1), value: progress)
    }
}

struct LevelMeter: View {
    var level: Double  // 0…1
    var threshold: Double? = nil
    @Environment(\.theme) var theme
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule().fill(LinearGradient(colors: [.green, .yellow, .red], startPoint: .leading, endPoint: .trailing))
                    .frame(width: g.size.width * max(0, min(1, level)))
                if let t = threshold {
                    Rectangle().fill(.white).frame(width: 2).offset(x: g.size.width * t)
                }
            }
        }
        .frame(height: 12)
    }
}

struct SequenceChips: View {
    var items: [String]
    var progress: Int
    @Environment(\.theme) var theme
    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, s in
                Text(s).font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 4)
                    .background(i < progress ? theme.accent.opacity(0.5) : Color.white.opacity(0.1), in: Capsule())
            }
        }
    }
}

struct SecretChips: View {
    var count: Int
    var progress: Int
    @Environment(\.theme) var theme
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Circle().fill(i < progress ? theme.accent : Color.white.opacity(0.2)).frame(width: 10, height: 10)
            }
        }
    }
}
