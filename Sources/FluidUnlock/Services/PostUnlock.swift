import Foundation
import AppKit
import SwiftUI

struct UnlockOutcome {
    var profileHint: String? = nil   // "left" / "right" hand or profile name
    var duress = false
    var tarotCard: TarotCard? = nil
}

enum PostUnlock {
    static func run(outcome: UnlockOutcome, method: String, manual: Bool) {
        let s = SettingsStore.shared.s
        if outcome.duress { runDuress(); return }
        // A normal unlock brings back anything duress hid or dimmed.
        NotificationCenter.default.post(name: .fluidUnlockShowMenuIcon, object: nil)
        FakeCrash.restoreLights()
        if manual && !s.postActionsForManualUnlock { return }

        let profile = pickProfile(outcome.profileHint)
        let music = (profile?.music).flatMap { $0 == .none ? nil : $0 } ?? s.music
        after(0.6) { Synth.shared.entrance(music, volume: s.musicVolume, customPath: s.customMusicPath) }

        if let p = profile { apply(p) }

        if let card = outcome.tarotCard, s.tarotWallpaper { TarotWallpaper.set(card) }

        if s.greeting {
            WeatherService.shared.refresh {
                after(music == .none ? 0.8 : 2.6) { Synth.shared.say(greetingText(profile: profile)) }
            }
        }
    }

    static func pickProfile(_ hint: String?) -> Profile? {
        let profiles = SettingsStore.shared.s.profiles
        guard let hint else { return nil }
        return profiles.first { $0.hand == hint } ?? profiles.first { $0.name.lowercased() == hint.lowercased() }
    }

    static func apply(_ p: Profile) {
        if !p.shortcut.isEmpty { Shell.runAsync("/usr/bin/shortcuts", ["run", p.shortcut]) }
        for app in p.apps {
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: app), configuration: NSWorkspace.OpenConfiguration())
        }
        if !p.wallpaper.isEmpty {
            for screen in NSScreen.screens {
                try? NSWorkspace.shared.setDesktopImageURL(URL(fileURLWithPath: p.wallpaper), for: screen, options: [:])
            }
        }
    }

    static func greetingText(profile: Profile?) -> String {
        let s = SettingsStore.shared.s
        let h = Calendar.current.component(.hour, from: Date())
        let part = h < 5 ? "You're up late" : h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening"
        var bits = ["\(part), \(SystemInfo.firstName)."]
        if let p = profile { bits.append("Loading your \(p.name) setup.") }
        if s.greetingWeather {
            let w = WeatherService.shared
            if w.condition != "unknown" {
                let t = w.temperature.map { " and \(Int($0.rounded())) degrees" } ?? ""
                let words = ["clear": "clear skies", "cloudy": "cloudy", "fog": "foggy", "rain": "raining", "snow": "snowing", "storm": "stormy"][w.condition] ?? w.condition
                bits.append("In \(s.weatherCity.components(separatedBy: ",").first ?? "town") it's \(words)\(t).")
            }
        }
        if s.greetingBattery, let pct = SystemInfo.batteryPercent {
            var b = "Battery is at \(pct) percent"
            if let (cycles, health) = SystemInfo.batteryHealth { b += ", health \(health) percent after \(cycles) cycles" }
            bits.append(b + ".")
        }
        if s.greetingCount {
            let n = StatsStore.shared.unlocksToday
            bits.append(n <= 1 ? "This is your first unlock today." : "That's unlock number \(n) today.")
        }
        return bits.joined(separator: " ")
    }

    static func runDuress() {
        let s = SettingsStore.shared.s
        Log.info("Duress unlock")
        let me = Bundle.main.bundleIdentifier
        let regular = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.bundleIdentifier != "com.apple.finder" && $0.bundleIdentifier != me
        }
        if s.duressQuitAll {
            regular.forEach { $0.terminate() }
        } else if s.duressHideApps {
            regular.forEach { $0.hide() }
        }
        if s.duressQuitBrowsers {
            let browsers = ["com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox", "company.thebrowser.Browser", "com.microsoft.edgemac",
                            "com.brave.Browser", "com.operasoftware.Opera", "com.apple.mail", "com.tinyspeck.slackmacgap", "com.apple.MobileSMS"]
            for app in NSWorkspace.shared.runningApplications where browsers.contains(app.bundleIdentifier ?? "") {
                app.terminate()
            }
        }
        let extra = s.duressExtraApps.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
        if !extra.isEmpty {
            for app in NSWorkspace.shared.runningApplications where extra.contains((app.localizedName ?? "").lowercased()) {
                app.terminate()
            }
        }
        if s.duressCloseFinder { runAppleScript("tell application \"Finder\" to close every window") }
        if s.duressMute { runAppleScript("set volume with output muted") }
        if s.duressClearClipboard { NSPasteboard.general.clearContents() }
        if s.duressWifiOff, let dev = Shell.run("/usr/sbin/networksetup", ["-listallhardwareports"])
            .components(separatedBy: "Hardware Port: Wi-Fi").dropFirst().first?
            .components(separatedBy: "Device: ").dropFirst().first?.components(separatedBy: "\n").first {
            Shell.runAsync("/usr/sbin/networksetup", ["-setairportpower", dev.trimmingCharacters(in: .whitespaces), "off"])
        }
        if s.duressEject {
            let keys: [URLResourceKey] = [.volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsInternalKey]
            for v in FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? [] {
                let r = try? v.resourceValues(forKeys: Set(keys))
                if r?.volumeIsEjectable == true || r?.volumeIsRemovable == true || r?.volumeIsInternal == false {
                    DispatchQueue.global().async { try? NSWorkspace.shared.unmountAndEjectDevice(at: v) }
                }
            }
        }
        if !s.duressWallpaper.isEmpty {
            let url = URL(fileURLWithPath: s.duressWallpaper)
            for screen in NSScreen.screens { try? NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [:]) }
        }
        if !s.duressFolder.isEmpty { NSWorkspace.shared.open(URL(fileURLWithPath: s.duressFolder)) }
        for path in s.duressOpenApps {
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: NSWorkspace.OpenConfiguration())
        }
        if let url = URL(string: s.duressURL), url.scheme != nil { NSWorkspace.shared.open(url) }
        if !s.duressShortcut.isEmpty { Shell.runAsync("/usr/bin/shortcuts", ["run", s.duressShortcut]) }
        if !s.duressScript.isEmpty { Shell.runAsync("/bin/zsh", [s.duressScript]) }
        if s.duressHideMenuIcon { NotificationCenter.default.post(name: .fluidUnlockHideMenuIcon, object: nil) }
        if s.duressDisableOverlay { SettingsStore.shared.s.overlayEnabled = false }
        if s.duressAlert {
            IntruderService.shared.capture(reason: "DURESS code used")
        }
        if s.duressFakeCrash {
            after(1.2) { FakeCrash.run() }
        } else if s.duressFakeLowBattery {
            after(Double.random(in: 25...50)) {
                let a = NSAlert()
                a.messageText = "Your Mac will sleep soon unless plugged into a power outlet."
                a.alertStyle = .critical
                a.icon = NSImage(systemSymbolName: "battery.0percent", accessibilityDescription: nil)
                NSApp.activate(ignoringOtherApps: true)
                a.runModal()
                after(4) { LockService.lockNow() }
            }
        }
        if s.duressRelockMinutes > 0 && !s.duressFakeCrash {
            after(Double(s.duressRelockMinutes) * 60) { if !UnlockEngine.shared.isLocked { LockService.lockNow() } }
        }
    }

    private static func runAppleScript(_ src: String) {
        DispatchQueue.main.async {
            var err: NSDictionary?
            NSAppleScript(source: src)?.executeAndReturnError(&err)
            if let err { Log.info("Duress AppleScript failed: \(err)") }
        }
    }
}

extension Notification.Name {
    static let fluidUnlockHideMenuIcon = Notification.Name("FluidUnlock.hideMenuIcon")
    static let fluidUnlockShowMenuIcon = Notification.Name("FluidUnlock.showMenuIcon")
}

// MARK: - Auto-lock when your face leaves the frame

final class AutoLockMonitor {
    static let shared = AutoLockMonitor()
    private var timer: Timer?
    private var misses = 0

    func update() {
        timer?.invalidate()
        timer = nil
        misses = 0
        let s = SettingsStore.shared.s
        guard s.faceAwayLock, CameraService.authorized, !UnlockEngine.shared.isLocked else { return }
        timer = Timer.scheduledTimer(withTimeInterval: max(3, s.faceCheckInterval), repeats: true) { [weak self] _ in self?.check() }
    }

    private func check() {
        guard !UnlockEngine.shared.isLocked else { return }
        var found = false
        var token: UUID?
        let start = Date()
        token = CameraService.shared.subscribe { pb in
            guard Date().timeIntervalSince(start) > 0.4 else { return }
            if !VX.faces(pb).isEmpty { found = true }
        }
        after(1.6) {
            if let t = token { CameraService.shared.unsubscribe(t) }
            if found { self.misses = 0 } else { self.misses += 1 }
            if self.misses >= SettingsStore.shared.s.faceAwayChecks {
                self.misses = 0
                Log.info("No face seen – locking")
                LockService.lockNow()
            }
        }
    }
}

// MARK: - Duress fake crash

/// Duress: a convincing "your computer crashed" screen, then the screen goes dark
/// (brightness 0, keyboard backlight off) and the Mac locks.
enum FakeCrash {
    private static var windows: [NSWindow] = []
    private static let savedKey = "duressSavedLights"

    static func run() {
        Log.info("Duress: fake crash")
        // Remember the lights so the next normal unlock can put them back.
        UserDefaults.standard.set([SystemInfo.brightness ?? 0.7, SystemInfo.keyboardBacklight ?? 0.5], forKey: savedKey)
        windows = NSScreen.screens.map { screen in
            let w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false, screen: screen)
            w.level = .screenSaver
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            w.isReleasedWhenClosed = false
            w.backgroundColor = .black
            w.contentView = NSHostingView(rootView: PanicView())
            w.setFrame(screen.frame, display: true)
            w.orderFrontRegardless()
            return w
        }
        NSApp.activate(ignoringOtherApps: true)
        NSCursor.hide()
        // Fade the screen down like a dying Mac, kill the keyboard light, then lock.
        let start = SystemInfo.brightness ?? 0.7
        for i in 1...10 { after(5 + Double(i) * 0.12) { SystemInfo.setBrightness(start * (1 - Double(i) / 10)) } }
        after(5) { SystemInfo.setKeyboardBacklight(0) }
        after(6.6) {
            SystemInfo.setBrightness(0)
            LockService.lockNow()
            after(1.5) {
                windows.forEach { $0.orderOut(nil) }
                windows = []
                NSCursor.unhide()
            }
        }
    }

    /// After a normal unlock, bring back the brightness and keyboard light a fake crash turned off.
    static func restoreLights() {
        guard let saved = UserDefaults.standard.array(forKey: savedKey) as? [Double], saved.count == 2 else { return }
        UserDefaults.standard.removeObject(forKey: savedKey)
        SystemInfo.setBrightness(max(0.3, saved[0]))
        SystemInfo.setKeyboardBacklight(saved[1])
    }
}

/// The classic grey "you need to restart" crash screen.
private struct PanicView: View {
    @State private var shown = false
    private let lines = [
        "You need to restart your computer. Hold down the Power button until it turns off, then press the Power button again.",
        "Vous devez redémarrer votre ordinateur. Maintenez la touche de démarrage enfoncée jusqu’à ce que l’ordinateur s’éteigne, puis appuyez dessus une nouvelle fois.",
        "Sie müssen Ihren Computer neu starten. Halten Sie den Ein-/Ausschalter gedrückt, bis das Gerät ausgeschaltet ist, und drücken Sie ihn dann erneut.",
        "コンピュータを再起動する必要があります。パワーボタンを数秒間押し続けるか、リセットボタンを押してください。",
    ]
    var body: some View {
        ZStack {
            Color.black
            VStack(spacing: 28) {
                Image(systemName: "power").font(.system(size: 120, weight: .light)).foregroundStyle(.white.opacity(0.85))
                VStack(spacing: 16) {
                    ForEach(lines, id: \.self) { Text($0) }
                }
                .font(.system(size: 17)).foregroundStyle(.white.opacity(0.85)).multilineTextAlignment(.center).frame(maxWidth: 620)
            }
            .padding(40)
            .background(Color(white: 0.17).opacity(0.92), in: RoundedRectangle(cornerRadius: 14))
            .opacity(shown ? 1 : 0)
        }
        .ignoresSafeArea()
        // Like a real panic: the screen goes black, then the message rolls in.
        .onAppear { withAnimation(.easeIn(duration: 0.8).delay(0.6)) { shown = true } }
    }
}
