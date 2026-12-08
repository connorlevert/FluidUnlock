import AppKit
import SwiftUI

final class OverlayPanel: NSWindow {
    /// While locked our app can't really become active, so pretend to be key: SwiftUI then treats
    /// forwarded clicks/keys normally (buttons fire, text fields focus).
    var forceKey = false
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override var isKeyWindow: Bool { forceKey || super.isKeyWindow }
}

/// Hosting view that reacts to the very first click (our window is never "active" on the lock screen).
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Places the FluidUnlock card in the empty band between the lock-screen clock and the password field.
///
/// The windows are created at launch (while unlocked) and moved onto a private SkyLight space that sits
/// above the lock screen. They stay there permanently, invisible and click-through, and are faded in
/// when the Mac locks. Creating windows *after* the lock does not reliably reach the lock screen.
final class OverlayController {
    static let shared = OverlayController()
    private var panels: [(NSWindow, CGDirectDisplayID)] = []
    private var previewWindow: NSWindow?
    /// The visible Preview Overlay window is open (not the hidden screenshot window).
    var previewOpen: Bool { previewWindow != nil }
    private var fullscreen = false
    private var sleeping = false
    private(set) var visible = false

    private var store: SettingsStore { .shared }

    private static let topLevel = NSWindow.Level(rawValue: Int(Int32.max - 2))

    func bandRect(for screen: NSScreen) -> NSRect {
        let f = screen.frame
        let s = store.s
        let top = f.maxY - f.height * s.bandTop
        let bottom = f.maxY - f.height * s.bandBottom
        let width = f.width * max(0.2, min(0.98, s.cardWidthFraction))
        return NSRect(x: f.midX - width / 2, y: bottom, width: width, height: max(120, top - bottom))
    }

    private var targetScreens: [NSScreen] {
        store.s.allScreens ? NSScreen.screens : [NSScreen.screens.first].compactMap { $0 }
    }

    private func displayID(_ s: NSScreen) -> CGDirectDisplayID {
        (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    /// Build the persistent lock-screen windows. Call while unlocked (at launch and when screens change).
    func prepare() {
        for (w, _) in panels { w.orderOut(nil) }
        panels = []
        EdgeLight.shared.prepare(screens: targetScreens, level: NSWindow.Level(rawValue: Self.topLevel.rawValue - 1))
        for screen in targetScreens {
            let w = OverlayPanel(contentRect: bandRect(for: screen), styleMask: [.borderless, .fullSizeContentView], backing: .buffered, defer: false)
            w.isOpaque = false
            w.backgroundColor = .clear
            w.hasShadow = false
            w.isMovable = false
            w.level = Self.topLevel
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            w.canBecomeVisibleWithoutLogin = true
            w.isReleasedWhenClosed = false
            w.alphaValue = 0
            w.ignoresMouseEvents = true
            w.acceptsMouseMovedEvents = true
            w.contentView = FirstClickHostingView(rootView: OverlayRootView(screenHeight: screen.frame.height)
                .environmentObject(UnlockEngine.shared)
                .environmentObject(SettingsStore.shared))
            w.orderFrontRegardless()
            if store.s.useSkyLight {
                let ok = SkyLight.attach(w, level: store.s.lockSpaceLevel)
                Log.info("Prepared overlay window \(w.windowNumber) on display \(displayID(screen)) frame=\(w.frame) skylight=\(ok) level=\(store.s.lockSpaceLevel)")
            } else {
                Log.info("Prepared overlay window \(w.windowNumber) without SkyLight")
            }
            panels.append((w, displayID(screen)))
            NotificationCenter.default.addObserver(forName: NSWindow.didChangeBackingPropertiesNotification, object: w, queue: .main) { [weak w] _ in
                Log.info("Render: window \(w?.windowNumber ?? 0) backing changed → \(w?.backingScaleFactor ?? -1)")
            }
        }
        if visible { reveal() }
        after(1.0) { self.logRenderState() }
    }

    init() {
        LockInputBridge.shared.windows = { [weak self] in self?.panels.map(\.0) ?? [] }
        LockInputBridge.shared.onFocusChange = { f in onMain { UnlockEngine.shared.cardHasKeyboard = f } }
    }

    func show() {
        Log.info("show() overlayEnabled=\(store.s.overlayEnabled) locked=\(UnlockEngine.shared.isLocked) sleeping=\(sleeping) panels=\(panels.count) screens=\(NSScreen.screens.count)")
        guard store.s.overlayEnabled, UnlockEngine.shared.isLocked, !sleeping else { return }
        if panels.isEmpty { prepare() }
        visible = true
        reveal()
    }

    private func reveal() {
        for (w, id) in panels {
            if let screen = NSScreen.screens.first(where: { displayID($0) == id }) ?? NSScreen.screens.first {
                w.setFrame(fullscreen ? screen.frame : bandRect(for: screen), display: true)
            }
            w.ignoresMouseEvents = false
            (w as? OverlayPanel)?.forceKey = true
            w.alphaValue = 1
            w.orderFrontRegardless()
            if store.s.useSkyLight { _ = SkyLight.attach(w, level: store.s.lockSpaceLevel) }
            w.makeKey()
            Log.info("Revealed window \(w.windowNumber) visible=\(w.isVisible) onActiveSpace=\(w.isOnActiveSpace) frame=\(w.frame)")
        }
        NSApp.activate(ignoringOtherApps: true)
        LockInputBridge.shared.start()
        after(1.5) { self.logWindowServerState() }
    }

    /// Diagnostics for blurriness: pixel scale of the window, its layer and the display mode,
    /// plus a snapshot of what the card renders (saved next to debug.log).
    func logRenderState() {
        for (w, id) in panels {
            let mode = CGDisplayCopyDisplayMode(id)
            let layer = w.contentView?.layer
            SkyLight.checkTransforms(w)
            Log.info("Render: window \(w.windowNumber) backing=\(w.backingScaleFactor) screen=\(w.screen?.backingScaleFactor ?? -1) layerScale=\(layer?.contentsScale ?? -1) frame=\(w.frame) displayMode=\(mode?.width ?? 0)x\(mode?.height ?? 0) pixels=\(mode?.pixelWidth ?? 0)x\(mode?.pixelHeight ?? 0) locked=\(LockService.isScreenLocked)")
        }
    }

    /// Diagnostics: what WindowServer thinks is on screen while locked (no Screen Recording permission needed).
    func logWindowServerState() {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return }
        let ours = Set(panels.map { $0.0.windowNumber })
        let top = list.prefix(12).map { w -> String in
            let num = w[kCGWindowNumber as String] as? Int ?? 0
            let owner = w[kCGWindowOwnerName as String] as? String ?? "?"
            let layer = w[kCGWindowLayer as String] as? Int ?? 0
            let alpha = w[kCGWindowAlpha as String] as? Double ?? 0
            return "\(ours.contains(num) ? "★" : "")\(owner)#\(num) layer=\(layer) a=\(alpha)"
        }
        let oursOnScreen = list.contains { ours.contains($0[kCGWindowNumber as String] as? Int ?? -1) }
        Log.info("WindowServer (locked=\(LockService.isScreenLocked)) ours onscreen=\(oursOnScreen); top: \(top.joined(separator: " | "))")
        logRenderState()
    }

    /// Lets the lock screen's password field have the keyboard back while we type into it.
    /// The card stays visible (showing its success animation) but stops claiming key focus.
    func releaseFocus() {
        for (w, _) in panels {
            (w as? OverlayPanel)?.forceKey = false
            w.ignoresMouseEvents = true
            w.resignKey()
        }
        NSApp.deactivate()
    }

    func hide() {
        visible = false
        LockInputBridge.shared.stop()
        for (w, _) in panels {
            w.alphaValue = 0
            w.ignoresMouseEvents = true
            (w as? OverlayPanel)?.forceKey = false
        }
    }

    func setSleeping(_ s: Bool) {
        sleeping = s
        Log.info("Screens \(s ? "sleeping" : "awake")")
        if s { hide() } else if UnlockEngine.shared.isLocked && !UnlockEngine.shared.unlocking { show() }
    }

    func setFullscreen(_ on: Bool) {
        fullscreen = on
        if previewWindow != nil { return }
        for (w, id) in panels {
            guard let screen = NSScreen.screens.first(where: { displayID($0) == id }) ?? NSScreen.screens.first else { continue }
            w.setFrame(on ? screen.frame : bandRect(for: screen), display: true, animate: false)
        }
    }

    func refreshLayout() {
        // Rebuilding while locked can drop the windows off the lock screen; only resize then.
        if UnlockEngine.shared.isLocked {
            setFullscreen(fullscreen)
        } else {
            prepare()
        }
    }

    // MARK: Preview (on the desktop, with a fake lock screen behind)

    func openPreview() {
        closePreview()
        guard let screen = NSScreen.main else { return }
        UnlockEngine.shared.startPreview()
        let w = OverlayPanel(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        w.level = .statusBar
        w.isOpaque = true
        w.backgroundColor = .black
        w.isReleasedWhenClosed = false
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        w.contentView = NSHostingView(rootView: PreviewLockScreen(screenSize: screen.frame.size)
            .environmentObject(UnlockEngine.shared)
            .environmentObject(SettingsStore.shared))
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        previewWindow = w
        EdgeLight.shared.watch(UnlockEngine.shared.current)
    }

    // MARK: Debug offscreen render target (layout screenshots without covering the user's screen)
    private var debugWindow: NSWindow?
    func openDebugOffscreen() {
        closeDebugOffscreen()
        guard let screen = NSScreen.main else { return }
        let f = screen.frame
        UnlockEngine.shared.startPreview()
        let r = bandRect(for: screen)
        let w = NSWindow(contentRect: r, styleMask: [.borderless], backing: .buffered, defer: false)
        // Below the desktop picture: invisible to the user, but `screencapture -l` can still grab it.
        w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        w.ignoresMouseEvents = true
        w.isReleasedWhenClosed = false
        w.backgroundColor = .black
        let wallpaper = UnlockEngine.demoMode ? NSWorkspace.shared.desktopImageURL(for: screen).flatMap { NSImage(contentsOf: $0) } : nil
        w.contentView = NSHostingView(rootView: ZStack {
            if let wallpaper { Image(nsImage: wallpaper).resizable().aspectRatio(contentMode: .fill).frame(width: r.width, height: r.height).clipped() }
            OverlayRootView(screenHeight: f.height, isPreview: true)
        }
            .environmentObject(UnlockEngine.shared).environmentObject(SettingsStore.shared))
        w.orderFrontRegardless()
        debugWindow = w
        Log.info("Debug offscreen window \(w.windowNumber) size=\(r.size)")
    }
    func closeDebugOffscreen() {
        guard let w = debugWindow else { return }
        w.orderOut(nil); w.contentView = nil; debugWindow = nil
        UnlockEngine.shared.debugSkin = nil
        UnlockEngine.shared.endPreview()
    }

    func closePreview() {
        previewWindow?.orderOut(nil)
        previewWindow?.contentView = nil
        previewWindow = nil
        UnlockEngine.shared.endPreview()
        Synth.shared.stopAll()
    }
}
