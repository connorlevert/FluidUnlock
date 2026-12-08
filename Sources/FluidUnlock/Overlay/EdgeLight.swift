import AppKit
import SwiftUI

/// A soft white glow around the screen edges that lights your face when it's too dark for the camera.
/// Used by camera methods, except the ones that read light levels (Flashlight Blink, Shadow Code).
///
/// Like the card, the windows are created while unlocked and parked on the lock-screen space,
/// invisible and click-through; they're only faded in when needed.
final class EdgeLight {
    static let shared = EdgeLight()
    private var windows: [NSWindow] = []
    private var token: UUID?
    private var watching: MethodID?
    private var darkSince: Date?
    private var lastCheck = Date.distantPast
    private(set) var isOn = false

    /// Methods that judge light levels themselves: an edge light would break them.
    static let excluded: Set<MethodID> = [.lightBlink, .coverCode]

    static func wants(_ m: MethodID?) -> Bool {
        guard let m, SettingsStore.shared.s.edgeLight else { return false }
        // Only on the real lock screen or the visible preview — never for hidden screenshot windows.
        guard UnlockEngine.shared.isLocked || OverlayController.shared.previewOpen else { return false }
        return m.needsCamera && !excluded.contains(m)
    }

    /// Build the glow windows (call while unlocked, before the card windows so the card stays on top).
    func prepare(screens: [NSScreen], level: NSWindow.Level) {
        for w in windows { w.orderOut(nil) }
        windows = screens.map { screen in
            let w = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            w.isOpaque = false
            w.backgroundColor = .clear
            w.hasShadow = false
            w.ignoresMouseEvents = true
            w.level = level
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            w.canBecomeVisibleWithoutLogin = true
            w.isReleasedWhenClosed = false
            w.alphaValue = 0
            w.contentView = NSHostingView(rootView: EdgeGlow())
            w.orderFrontRegardless()
            if SettingsStore.shared.s.useSkyLight { _ = SkyLight.attach(w, level: SettingsStore.shared.s.lockSpaceLevel) }
            return w
        }
    }

    /// Start (or stop) watching the camera for darkness for the method now on the card.
    func watch(_ m: MethodID?) {
        onMain {
            let want = Self.wants(m) ? m : nil
            guard want != self.watching else { return }
            self.watching = want
            self.darkSince = nil
            if let t = self.token { CameraService.shared.unsubscribe(t); self.token = nil }
            self.set(false)
            guard want != nil else { return }
            self.token = CameraService.shared.subscribe { [weak self] pb in self?.frame(pb) }
        }
    }

    /// Camera queue. Once lit, stay lit for this method (the glow itself brightens the picture).
    private func frame(_ pb: CVPixelBuffer) {
        let now = Date()
        guard !isOn, now.timeIntervalSince(lastCheck) > 0.25 else { return }
        lastCheck = now
        let dark = VX.luminance(pb) < 0.18
        if dark {
            if darkSince == nil { darkSince = now }
            // Give auto-exposure a moment before deciding it's really dark.
            if now.timeIntervalSince(darkSince!) > 1.2 { onMain { self.set(true) } }
        } else {
            darkSince = nil
        }
    }

    private func set(_ on: Bool) {
        guard on != isOn else { return }
        isOn = on
        if on { Log.info("Edge light on (too dark for the camera)") }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = on ? 0.6 : 0.3
            for w in windows { w.animator().alphaValue = on ? 1 : 0 }
        }
    }
}

private struct EdgeGlow: View {
    var body: some View {
        GeometryReader { g in
            let band = max(60, min(g.size.width, g.size.height) * 0.09)
            ZStack {
                Rectangle().strokeBorder(Color.white, lineWidth: band * 1.3).blur(radius: band * 0.45)
                Rectangle().strokeBorder(Color.white, lineWidth: band * 0.55)
            }
        }
        .ignoresSafeArea()
    }
}
