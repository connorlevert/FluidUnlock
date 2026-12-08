import SwiftUI

/// Native views (live camera, Force Touch pad) can't live inside the rasterised, scaled method — they'd be
/// blurry or show as placeholders. A LiveSlot reserves their spot; FitToSpace then draws the real native
/// view at that spot, at full resolution, *behind* the crisp rasterised method.
enum LiveKind {
    case camera
    case pressure((Bool) -> Void)

    @ViewBuilder var view: some View {
        switch self {
        case .camera: CameraPreview()
        case .pressure(let onTap): PressurePad(onTap: onTap)
        }
    }
}

struct LiveSlotItem {
    var anchor: Anchor<CGRect>
    var radius: CGFloat
    var kind: LiveKind
}

struct LiveSlotKey: PreferenceKey {
    static let defaultValue: [LiveSlotItem] = []
    static func reduce(value: inout [LiveSlotItem], nextValue: () -> [LiveSlotItem]) { value += nextValue() }
}

private struct LiveSlotsHostedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// True inside FitToSpace's crisp mode: LiveSlots only reserve space and FitToSpace draws them.
    var liveSlotsHosted: Bool {
        get { self[LiveSlotsHostedKey.self] }
        set { self[LiveSlotsHostedKey.self] = newValue }
    }
}

struct LiveSlot: View {
    var kind: LiveKind
    var radius: CGFloat = 0
    @Environment(\.liveSlotsHosted) private var hosted

    var body: some View {
        if hosted {
            Color.clear.anchorPreference(key: LiveSlotKey.self, value: .bounds) { [LiveSlotItem(anchor: $0, radius: radius, kind: kind)] }
        } else {
            kind.view.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }
}

/// Draws the native views for every LiveSlot at their final (scaled) positions.
struct LiveSlotHost: View {
    var items: [LiveSlotItem]
    var scale: CGFloat
    var body: some View {
        GeometryReader { p in
            ForEach(items.indices, id: \.self) { i in
                let r = p[items[i].anchor]
                items[i].kind.view
                    .frame(width: r.width, height: r.height)
                    .clipShape(RoundedRectangle(cornerRadius: items[i].radius * scale, style: .continuous))
                    .position(x: r.midX, y: r.midY)
            }
        }
    }
}
