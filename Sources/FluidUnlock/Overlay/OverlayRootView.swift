import SwiftUI

struct Theme {
    var accent: Color
    var text: Color
    var secondary: Color
    var fontDesign: Font.Design
    var cardFill: AnyShapeStyle
    var border: Color
    /// Default theme: use Liquid Glass (macOS 26+) for the card and controls.
    var glass = false

    static func current(_ s: AppSettings) -> Theme {
        let accent = Color(hex: s.accentHex)
        switch s.theme {
        case .glass:
            return Theme(accent: accent, text: .white, secondary: .white.opacity(0.7), fontDesign: .rounded,
                         cardFill: AnyShapeStyle(.ultraThinMaterial), border: .white.opacity(0.25), glass: true)
        case .neon:
            return Theme(accent: Color(hex: "#FF2BD6"), text: Color(hex: "#E8FFFF"), secondary: Color(hex: "#00F0FF"), fontDesign: .rounded,
                         cardFill: AnyShapeStyle(Color.black.opacity(0.75)), border: Color(hex: "#00F0FF"))
        case .terminal:
            return Theme(accent: Color(hex: "#33FF66"), text: Color(hex: "#33FF66"), secondary: Color(hex: "#1FAA44"), fontDesign: .monospaced,
                         cardFill: AnyShapeStyle(Color.black.opacity(0.85)), border: Color(hex: "#33FF66").opacity(0.6))
        case .minimal:
            return Theme(accent: accent, text: .white, secondary: .white.opacity(0.6), fontDesign: .default,
                         cardFill: AnyShapeStyle(Color.clear), border: .clear)
        case .sunset:
            return Theme(accent: Color(hex: "#FFB347"), text: .white, secondary: .white.opacity(0.8), fontDesign: .serif,
                         cardFill: AnyShapeStyle(LinearGradient(colors: [Color(hex: "#FF5F6D").opacity(0.75), Color(hex: "#FFC371").opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)),
                         border: .white.opacity(0.3))
        case .vaporwave:
            return Theme(accent: Color(hex: "#01CDFE"), text: Color(hex: "#FFFB96"), secondary: Color(hex: "#FF71CE"), fontDesign: .monospaced,
                         cardFill: AnyShapeStyle(LinearGradient(colors: [Color(hex: "#B967FF").opacity(0.7), Color(hex: "#05FFA1").opacity(0.4)], startPoint: .top, endPoint: .bottom)),
                         border: Color(hex: "#FF71CE"))
        }
    }
}

private struct ThemeKey: EnvironmentKey { static let defaultValue = Theme.current(AppSettings()) }
extension EnvironmentValues {
    var theme: Theme { get { self[ThemeKey.self] } set { self[ThemeKey.self] = newValue } }
}

struct OverlayRootView: View {
    @EnvironmentObject var engine: UnlockEngine
    @EnvironmentObject var store: SettingsStore
    var screenHeight: CGFloat
    var isPreview = false

    var body: some View {
        let theme = Theme.current(store.s)
        ZStack {
            if !isPreview && (!engine.isLocked || engine.preview) {
                Color.clear
            } else if let troll = engine.activeTroll {
                TrollView(kind: troll).transition(.opacity)
            } else {
                card(theme)
            }
        }
        .environment(\.theme, theme)
        .tint(theme.accent)
        .foregroundStyle(theme.text)
        .fontDesign(theme.fontDesign)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private let radius: CGFloat = 34

    @ViewBuilder
    private func card(_ theme: Theme) -> some View {
        VStack(spacing: 0) {
            header(theme)
            ZStack {
                if engine.successFlash {
                    UnlockSuccessView(theme: theme)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                } else if let blocked = engine.blockedReason {
                    Label(blocked, systemImage: "location.slash.fill").multilineTextAlignment(.center).padding()
                } else if engine.lockedOut {
                    FitToSpace(fill: store.s.contentFill) { LockoutView() }
                } else if engine.screen == .start {
                    ClickToStartView(theme: theme).transition(.opacity)
                } else if engine.screen == .picker {
                    MethodPickerGrid(theme: theme).transition(.opacity)
                } else if let ctx = engine.context, let m = engine.current {
                    FitToSpace(fill: store.s.contentFill) {
                        MethodRouter(method: m).environmentObject(ctx)
                    }
                    .id(engine.session)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.96)), removal: .opacity))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.spring(duration: 0.35), value: engine.session)
            .animation(.spring(duration: 0.35), value: engine.screen)
            .animation(.spring(duration: 0.3), value: engine.successFlash)
            footer(theme)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KeyFeeder().frame(width: 1, height: 1).opacity(0))
        // Liquid Glass card (default theme). Card opacity applies to themed surfaces only; the method stays fully opaque.
        .background {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            if theme.glass {
                Color.clear.glassOr(theme, fill: theme.cardFill, in: shape, clear: store.s.clearGlass)
            } else {
                shape.fill(theme.cardFill).opacity(store.s.cardOpacity)
                    .overlay(shape.strokeBorder(theme.border, lineWidth: 0.75))
            }
        }
        .shadow(color: theme.accent.opacity(store.s.theme == .neon ? 0.5 : 0), radius: 18)
        .padding(4)
    }

    @ViewBuilder
    private func header(_ theme: Theme) -> some View {
        HStack(spacing: 8) {
            if engine.screen == .method, engine.pickerAvailable {
                Button { engine.showPicker(); Synth.shared.click() } label: {
                    Image(systemName: "square.grid.3x3.fill").frame(width: 26, height: 24)
                }
                .buttonStyle(.hit).foregroundStyle(theme.secondary).help("All methods")
            }
            if engine.screen == .method, let m = engine.current {
                Image(systemName: m.symbol).foregroundStyle(theme.accent)
                Text(m.title).font(.system(.subheadline, design: theme.fontDesign).weight(.semibold))
                if let t = engine.themeTestSkinTitle {
                    Text("· \(t)").font(.system(.subheadline, design: theme.fontDesign)).foregroundStyle(theme.secondary)
                }
            } else if engine.screen == .picker {
                Image(systemName: "square.grid.3x3.fill").foregroundStyle(theme.accent)
                Text("Choose a method").font(.system(.subheadline, design: theme.fontDesign).weight(.semibold))
            }
            if engine.stepCount > 1 {
                HStack(spacing: 4) {
                    ForEach(0..<engine.stepCount, id: \.self) { i in
                        Capsule().fill(i <= engine.stepIndex ? theme.accent : theme.secondary.opacity(0.3)).frame(width: i == engine.stepIndex ? 16 : 6, height: 6)
                    }
                }
                .animation(.spring, value: engine.stepIndex)
            }
            Spacer()
            if let r = engine.relaxedReason {
                Label(r, systemImage: "checkmark.shield.fill").font(.caption2.weight(.medium))
                    .padding(.horizontal, 8).padding(.vertical, 3).background(Color.green.opacity(0.25), in: Capsule())
            }
            if engine.preview {
                Button { OverlayController.shared.closePreview() } label: { Image(systemName: "xmark.circle.fill").font(.title3) }
                    .buttonStyle(.hit).foregroundStyle(theme.secondary).help("Close preview")
            }
        }
        .frame(height: 24)
        .opacity(0.9)
    }

    @ViewBuilder
    private func footer(_ theme: Theme) -> some View {
        VStack(spacing: 8) {
            Group {
                if let b = engine.banner {
                    Text(b)
                } else if let ctx = engine.context {
                    FooterMessage(ctx: ctx)
                }
            }
            .font(.callout).foregroundStyle(theme.secondary).lineLimit(2).multilineTextAlignment(.center)
            .frame(minHeight: 18)
            if engine.screen == .method, engine.stepIndex == 0, engine.choices.count > 1, store.s.showSwitcher {
                // Wraps onto extra rows and shrinks icons so every method stays on the card.
                WrapFit {
                    ForEach(engine.choices) { m in
                        Button { engine.select(m); Synth.shared.click() } label: {
                            Image(systemName: m.symbol)
                                .font(.system(size: 13, weight: .medium))
                                .frame(maxWidth: .infinity, minHeight: 28, maxHeight: 28)
                                .background(engine.current == m ? theme.accent.opacity(0.3) : Color.clear, in: Capsule())
                                .foregroundStyle(engine.current == m ? theme.text : theme.secondary)
                        }
                        .buttonStyle(.hit)
                        .help(m.title)
                    }
                }
                .padding(3)
                .glassOr(theme, fill: AnyShapeStyle(Color.white.opacity(0.06)), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// Lays items out in rows: full size when they fit on one row, otherwise narrower and wrapped, never off the card.
struct WrapFit: Layout {
    var item = CGSize(width: 34, height: 28)
    var minWidth: CGFloat = 26

    private func grid(_ width: CGFloat, _ n: Int) -> (cols: Int, w: CGFloat) {
        guard n > 0, width.isFinite, width > 0 else { return (max(1, n), item.width) }
        let w = max(minWidth, min(item.width, width / CGFloat(n)))
        return (max(1, min(n, Int(width / w))), w)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let n = subviews.count
        // SwiftUI may ask with no width or an infinite one: then lay everything out on one row.
        let full = CGFloat(max(1, n)) * item.width
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? full
        let g = grid(width, n)
        let rows = (n + g.cols - 1) / g.cols
        return CGSize(width: CGFloat(g.cols) * g.w, height: CGFloat(rows) * item.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let n = subviews.count
        let g = grid(bounds.width, n)
        for (i, v) in subviews.enumerated() {
            let row = i / g.cols, col = i % g.cols
            let inRow = min(g.cols, n - row * g.cols)
            let x0 = bounds.midX - CGFloat(inRow) * g.w / 2
            v.place(at: CGPoint(x: x0 + CGFloat(col) * g.w, y: bounds.minY + CGFloat(row) * item.height),
                    proposal: ProposedViewSize(width: g.w, height: item.height))
        }
    }
}

/// "Click / slide to unlock": nothing (camera, mic…) runs until it is passed.
private struct ClickToStartView: View {
    @EnvironmentObject var engine: UnlockEngine
    @EnvironmentObject var store: SettingsStore
    var theme: Theme

    var body: some View {
        if store.s.startStyle == "slide" { slide } else if store.s.startClickSkin != "default" { themedClick } else { click }
    }

    @State private var progress = 0.0
    @State private var active = false
    private var themedClick: some View {
        FitToSpace(fill: min(store.s.contentFill, 0.7)) {
            PressFace(skin: store.s.startClickSkin, verb: .click, progress: progress, active: active)
                .contentShape(Rectangle())
                .onTapGesture {
                    guard !active else { return }
                    active = true
                    withAnimation(.easeInOut(duration: 0.4)) { progress = 1 }
                    after(0.45) { go() }
                }
        }
    }

    private var click: some View {
        Button { go() } label: {
            VStack(spacing: 14) {
                Image(systemName: "lock.fill").font(.system(size: 44, weight: .semibold)).foregroundStyle(theme.accent)
                    .frame(width: 100, height: 100)
                    .background(theme.accent.opacity(0.15), in: Circle())
                Text("Click to unlock").font(.title3.weight(.semibold))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.hit)
    }

    private var slide: some View {
        FitToSpace(fill: min(store.s.contentFill, 0.6)) {
            SlideSkinned(skin: store.s.startSkin) { go() }
        }
    }

    private func go() { Synth.shared.click(); engine.startTapped() }
}

/// Grid of every available method, sized so all of them fit on the card.
private struct MethodPickerGrid: View {
    @EnvironmentObject var engine: UnlockEngine
    var theme: Theme
    var body: some View {
        GeometryReader { g in
            let items = engine.choices
            let n = max(1, items.count)
            // Pick the column count that gives the biggest tiles.
            let best = (1...n).map { c -> (Int, CGFloat) in
                let rows = (n + c - 1) / c
                return (c, min(g.size.width / CGFloat(c), g.size.height / CGFloat(rows) / 0.85))
            }.max { $0.1 < $1.1 }!
            let cols = best.0, cellW = g.size.width / CGFloat(cols)
            let rows = (n + cols - 1) / cols
            let cellH = min(g.size.height / CGFloat(rows), cellW * 0.85)
            let icon = min(cellW, cellH) * 0.34
            VStack(spacing: 0) {
                ForEach(0..<rows, id: \.self) { r in
                    HStack(spacing: 0) {
                        // Safe slice: the list can change (or empty) while the grid is animating out.
                        ForEach(Array(items.dropFirst(r * cols).prefix(cols))) { m in
                            Button { engine.select(m); Synth.shared.click() } label: {
                                VStack(spacing: icon * 0.25) {
                                    Image(systemName: m.symbol).font(.system(size: icon, weight: .medium)).foregroundStyle(theme.accent)
                                    Text(m.title).font(.system(size: max(9, min(15, icon * 0.42)), weight: .medium))
                                        .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.7)
                                }
                                .padding(4)
                                .frame(width: cellW - 6, height: cellH - 6)
                                .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: min(18, cellH * 0.2), style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: min(18, cellH * 0.2), style: .continuous))
                            }
                            .buttonStyle(.hit)
                            .frame(width: cellW, height: cellH)
                        }
                    }
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .padding(.vertical, 6)
    }
}

/// Shown inside the card the moment a method passes: the lock springs open inside a ripple.
private struct UnlockSuccessView: View {
    var theme: Theme
    @State private var open = false
    @State private var ripple = false
    var body: some View {
        VStack(spacing: 14) {
            padlock
            Text("Unlocked").font(.title3.weight(.semibold)).foregroundStyle(.white)
                .opacity(open ? 1 : 0).offset(y: open ? 0 : 6)
        }
        .onAppear {
            withAnimation(.spring(duration: 0.45, bounce: 0.35)) { open = true }
            withAnimation(.easeOut(duration: 0.9)) { ripple = true }
        }
    }
    private var padlock: some View {
        ZStack {
            Circle().stroke(theme.accent.opacity(0.5), lineWidth: 2)
                .frame(width: 120, height: 120)
                .scaleEffect(ripple ? 2.2 : 0.8).opacity(ripple ? 0 : 1)
            Circle().fill(theme.accent.opacity(0.18)).frame(width: 120, height: 120)
                .scaleEffect(open ? 1 : 0.6)
            Image(systemName: open ? "lock.open.fill" : "lock.fill")
                .font(.system(size: 54, weight: .semibold))
                .foregroundStyle(theme.accent)
                .contentTransition(.symbolEffect(.replace))
        }
    }
}

extension View {
    /// Liquid Glass when the theme asks for it and the OS supports it; otherwise the theme's fill.
    @ViewBuilder
    func glassOr<S: Shape>(_ theme: Theme, fill: AnyShapeStyle, in shape: S, interactive: Bool = false, tint: Color? = nil, clear: Bool = false) -> some View {
        if theme.glass, #available(macOS 26.0, *) {
            let base: Glass = clear ? .clear : .regular
            self.glassEffect((interactive ? base.interactive() : base).tint(tint), in: shape)
        } else {
            self.background(fill, in: shape)
        }
    }
}

/// Lays a method out at its natural size, then scales it to fill the available space (tiny … huge).
struct FitToSpace<Content: View>: View {
    var fill: Double
    /// Rasterise the method at its final size (sharp when scaled up). Off for live camera views.
    var crisp = true
    @ViewBuilder var content: Content
    @State private var natural: CGSize = .zero
    @Environment(\.displayScale) private var displayScale
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { g in
            // Leave a margin so shadows, offsets and shake never touch the card edge.
            let availW = max(1, g.size.width * min(fill, 1) - 12), availH = max(1, g.size.height * min(fill, 1) - 12)
            let w = max(1, natural.width), h = max(1, natural.height)
            let fit = natural == .zero ? 0.001 : min(availW / w, availH / h, 8)
            let scale = UserDefaults.standard.integer(forKey: "debugRenderMode") == 2 ? min(fit, 1) : fit
            content
                // Render at the final resolution so text, symbols and Canvas drawings stay sharp after scaling.
                // Liquid Glass can't be rasterised; inside a crisp method fall back to the plain fills.
                .environment(\.theme, crisp ? { var t = theme; t.glass = false; return t }() : theme)
                .environment(\.displayScale, displayScale * max(1, scale))
                .environment(\.liveSlotsHosted, crisp)
                .padding(8)
                // Measure the method itself (not the design box below), so scaling uses its true bounds.
                // Only ever grow: a method whose size wobbles (changing numbers, messages) must not rescale and jitter.
                .onGeometryChange(for: CGSize.self) { $0.size } action: { n in
                    natural = CGSize(width: max(natural.width, n.width), height: max(natural.height, n.height))
                }
                // Flexible views (GeometryReader, maxWidth: .infinity…) get a sensible design size.
                .frame(idealWidth: 420, idealHeight: 300)
                .fixedSize()
                .scaleEffect(scale)
                .opacity(natural == .zero ? 0 : 1)
                .frame(width: g.size.width, height: g.size.height)
                // Rasterise *after* scaling, over the whole area, so everything is drawn at its final size (sharp).
                .modifier(CrispRaster(enabled: crisp && UserDefaults.standard.integer(forKey: "debugRenderMode") == 0))
                // Live camera / Force Touch views, drawn natively at full resolution behind the method.
                .backgroundPreferenceValue(LiveSlotKey.self) { LiveSlotHost(items: $0, scale: scale) }
        }
        .clipped()
    }
}

private struct FooterMessage: View {
    @ObservedObject var ctx: ChallengeContext
    @Environment(\.theme) var theme
    var body: some View {
        Text(ctx.message).shake(ctx.shakeCount)
    }
}

private struct LockoutView: View {
    @EnvironmentObject var engine: UnlockEngine
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let left = Int((engine.lockoutUntil ?? ctx.date).timeIntervalSince(ctx.date).rounded(.up))
            VStack(spacing: 6) {
                Image(systemName: "hourglass").font(.largeTitle)
                Text("Too many attempts").font(.headline)
                Text(left > 0 ? "Try again in \(left)s" : "Ready").monospacedDigit()
                if left <= 0 { Button("Continue") { engine.lockoutUntil = nil; engine.retryCurrent() } }
            }
        }
    }
}

/// Desktop preview: a fake lock screen so you can see where the card sits.
struct PreviewLockScreen: View {
    @EnvironmentObject var engine: UnlockEngine
    @EnvironmentObject var store: SettingsStore
    var screenSize: CGSize

    var body: some View {
        ZStack(alignment: .top) {
            backdrop
            VStack(spacing: 0) {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    VStack(spacing: 2) {
                        Text(ctx.date.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(.title3.weight(.semibold))
                        Text(ctx.date.formatted(.dateTime.hour().minute())).font(.system(size: 96, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(.white.opacity(0.9))
                }
                .padding(.top, screenSize.height * 0.07)
                Spacer()
            }
            OverlayRootView(screenHeight: screenSize.height, isPreview: true)
                .frame(width: screenSize.width * store.s.cardWidthFraction,
                       height: screenSize.height * (store.s.bandBottom - store.s.bandTop))
                .offset(y: screenSize.height * store.s.bandTop)
            VStack(spacing: 8) {
                Spacer()
                Circle().fill(.white.opacity(0.25)).frame(width: 56, height: 56)
                    .overlay(Image(systemName: "person.fill").font(.title).foregroundStyle(.white))
                Text(NSFullUserName()).foregroundStyle(.white).font(.headline)
                Capsule().fill(.white.opacity(0.2)).frame(width: 190, height: 28)
                    .overlay(Text("Enter Password").font(.caption).foregroundStyle(.white.opacity(0.6)))
                Text("Preview — press Close Preview to exit").font(.caption2).foregroundStyle(.white.opacity(0.5)).padding(.top, 20)
            }
            .padding(.bottom, screenSize.height * 0.06)
        }
        .frame(width: screenSize.width, height: screenSize.height)
    }

    @ViewBuilder
    private var backdrop: some View {
        if let url = NSScreen.main.flatMap({ NSWorkspace.shared.desktopImageURL(for: $0) }), let img = NSImage(contentsOf: url) {
            Image(nsImage: img).resizable().aspectRatio(contentMode: .fill).frame(width: screenSize.width, height: screenSize.height).blur(radius: 30).clipped()
        } else {
            LinearGradient(colors: [.indigo, .purple, .black], startPoint: .top, endPoint: .bottom)
        }
    }
}

private struct CrispRaster: ViewModifier {
    var enabled: Bool
    func body(content: Content) -> some View {
        if enabled { content.drawingGroup() } else { content }
    }
}
