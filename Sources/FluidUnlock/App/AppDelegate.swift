import AppKit
import SwiftUI
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var setupWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        startServices()
        if !SettingsStore.shared.s.setupComplete || Keychain.systemPassword == nil {
            openSetup()
        }
        // If launched while the screen is already locked (e.g. launch at login + lock), show immediately.
        if LockService.isScreenLocked { handleLock() }
    }

    private func startServices() {
        IntruderNotifier.shared.setUp()
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            Log.info("Received screenIsLocked")
            self?.handleLock()
        }
        // Local debug hooks: open/close the preview without clicking the menu (used for layout screenshots).
        dnc.addObserver(forName: .init("com.fluidunlock.debug.preview"), object: nil, queue: .main) { _ in OverlayController.shared.openPreview() }
        dnc.addObserver(forName: .init("com.fluidunlock.debug.method"), object: nil, queue: .main) { n in
            let parts = (n.object as? String ?? "").split(separator: ":").map(String.init)
            if let raw = parts.first, let m = MethodID(rawValue: raw) { UnlockEngine.shared.debugShow(m, skin: parts.count > 1 ? parts[1] : nil) }
        }
        dnc.addObserver(forName: .init("com.fluidunlock.debug.offscreen"), object: nil, queue: .main) { _ in OverlayController.shared.openDebugOffscreen() }
        dnc.addObserver(forName: .init("com.fluidunlock.debug.closeOffscreen"), object: nil, queue: .main) { _ in OverlayController.shared.closeDebugOffscreen() }
        dnc.addObserver(forName: .init("com.fluidunlock.debug.closePreview"), object: nil, queue: .main) { _ in OverlayController.shared.closePreview() }
        dnc.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { _ in
            Log.info("Received screenIsUnlocked")
            UnlockEngine.shared.systemUnlocked()
        }
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { _ in
            OverlayController.shared.setSleeping(true)
            UnlockEngine.shared.restartAfterSleep()
        }
        // Lid close / system sleep: start from the click/slide screen again on wake.
        ws.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in UnlockEngine.shared.restartAfterSleep() }
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in UnlockEngine.shared.restartAfterSleep() }
        ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { _ in
            after(0.4) { OverlayController.shared.setSleeping(false) }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            OverlayController.shared.refreshLayout()
        }
        Log.info("Launch: SkyLight available=\(SkyLight.available) AX=\(LockService.accessibilityTrusted) screens=\(NSScreen.screens.count)")
        OverlayController.shared.prepare()
        if !HIDKeyboard.accessGranted { HIDKeyboard.requestAccess() }
        HIDKeyboard.shared.start()
        PresenceManager.shared.start()
        CompanionServer.shared.restart()
        HotKey.shared.register()
        AutoLockMonitor.shared.update()
        if SettingsStore.shared.s.geofenceEnabled { LocationService.shared.start() }
    }

    private func handleLock() {
        UnlockEngine.shared.lockBegan()
        after(0.6) { OverlayController.shared.show() }
    }

    // MARK: Menu bar

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "lock.open.rotation", accessibilityDescription: "FluidUnlock")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        // Duress can hide the menu bar icon; a normal unlock shows it again.
        NotificationCenter.default.addObserver(forName: .fluidUnlockHideMenuIcon, object: nil, queue: .main) { [weak self] _ in self?.statusItem?.isVisible = false }
        NotificationCenter.default.addObserver(forName: .fluidUnlockShowMenuIcon, object: nil, queue: .main) { [weak self] _ in self?.statusItem?.isVisible = true }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let s = SettingsStore.shared.s
        let header = NSMenuItem(title: "FluidUnlock — \(StatsStore.shared.unlocksToday) unlocks today", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Lock Now  (⌃⌥⌘L)", action: #selector(lockNow), keyEquivalent: "l").target = self
        menu.addItem(withTitle: "Preview Lock Screen Overlay", action: #selector(preview), keyEquivalent: "p").target = self
        let toggle = NSMenuItem(title: "Overlay Enabled", action: #selector(toggleOverlay), keyEquivalent: "")
        toggle.state = s.overlayEnabled ? .on : .off
        toggle.target = self
        menu.addItem(toggle)
        menu.addItem(.separator())
        if !LockService.accessibilityTrusted {
            menu.addItem(withTitle: "⚠️ Grant Accessibility Permission…", action: #selector(grantAX), keyEquivalent: "").target = self
        }
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Run First-Time Setup…", action: #selector(openSetupAction), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit FluidUnlock", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc private func lockNow() { LockService.lockNow() }
    @objc private func preview() { OverlayController.shared.openPreview() }
    @objc private func toggleOverlay() { SettingsStore.shared.s.overlayEnabled.toggle() }
    @objc private func grantAX() { LockService.promptAccessibility() }
    @objc private func openSetupAction() { openSetup() }

    @objc func openSettings() {
        if settingsWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 680),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "FluidUnlock Settings"
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: SettingsRootView().environmentObject(SettingsStore.shared))
            w.center()
            w.setFrameAutosaveName("FluidUnlockSettings")
            settingsWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func openSetup() {
        if setupWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 560),
                             styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Welcome to FluidUnlock"
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: SetupWizard(onFinish: { [weak self] in
                self?.setupWindow?.close()
                self?.setupWindow = nil
                self?.openSettings()
            }).environmentObject(SettingsStore.shared))
            w.center()
            setupWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        setupWindow?.makeKeyAndOrderFront(nil)
    }

    static func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch { Log.info("Launch at login failed: \(error)") }
    }
}
