import Foundation
import SwiftUI
import Combine

enum UnlockMode: String, Codable, CaseIterable, Identifiable {
    case anyOf, chain, random
    var id: String { rawValue }
    var title: String {
        switch self {
        case .anyOf: return "Any one method (pick from switcher)"
        case .chain: return "Chain: pass every method in order"
        case .random: return "Roulette: a random method each time"
        }
    }
}

enum GateMode: String, Codable, CaseIterable, Identifiable {
    case none, all, randomOne
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "No gatekeepers"
        case .all: return "All gatekeepers, in order"
        case .randomOne: return "One random gatekeeper"
        }
    }
}

enum InjectionStyle: String, Codable, CaseIterable, Identifiable {
    case unicode, keycodes, appleScript
    var id: String { rawValue }
    var title: String {
        switch self {
        case .unicode: return "Unicode key events (any layout)"
        case .keycodes: return "Virtual keycodes (US layout)"
        case .appleScript: return "AppleScript System Events"
        }
    }
}

enum OverlayTheme: String, Codable, CaseIterable, Identifiable {
    case glass, neon, terminal, minimal, sunset, vaporwave
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum TrollKind: String, Codable, CaseIterable, Identifiable {
    case fakeCrash, hackerTerminal, selfDestruct, siren, fakeUpdate, glitch
    var id: String { rawValue }
    var title: String {
        switch self {
        case .fakeCrash: return "Fake System Crash"
        case .hackerTerminal: return "Scary Hacker Terminal"
        case .selfDestruct: return "Self-Destruct Countdown"
        case .siren: return "Siren / Shame Alarm"
        case .fakeUpdate: return "Fake Endless Update"
        case .glitch: return "Screen Glitch Meltdown"
        }
    }
    var symbol: String {
        switch self {
        case .fakeCrash: return "exclamationmark.octagon"
        case .hackerTerminal: return "terminal"
        case .selfDestruct: return "timer"
        case .siren: return "light.beacon.max"
        case .fakeUpdate: return "arrow.triangle.2.circlepath"
        case .glitch: return "tv"
        }
    }
}

enum EntranceMusic: String, Codable, CaseIterable, Identifiable {
    case none, fanfare, retroChime, wrestler, arcade, startupBong, custom
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "None"
        case .fanfare: return "Royal Fanfare"
        case .retroChime: return "Retro OS Chime"
        case .wrestler: return "Wrestler Entrance Riff"
        case .arcade: return "Arcade Level Up"
        case .startupBong: return "Big Startup Bong"
        case .custom: return "Custom audio file…"
        }
    }
}

enum TriggerKind: String, Codable, CaseIterable, Identifiable {
    case bluetoothDevice, bleProximity, usbKey, wifi, ethernet
    var id: String { rawValue }
    var title: String {
        switch self {
        case .bluetoothDevice: return "Bluetooth device connected (AirPods, mouse, keyboard)"
        case .bleProximity: return "Bluetooth LE proximity (Watch, phone, tag) with RSSI"
        case .usbKey: return "USB hardware key (flash drive, SSD, YubiKey)"
        case .wifi: return "Trusted Wi-Fi network"
        case .ethernet: return "Trusted Ethernet / dongle"
        }
    }
    var symbol: String {
        switch self {
        case .bluetoothDevice: return "airpodspro"
        case .bleProximity: return "applewatch.radiowaves.left.and.right"
        case .usbKey: return "key.horizontal"
        case .wifi: return "wifi"
        case .ethernet: return "cable.connector"
        }
    }
}

enum TriggerEffect: String, Codable, CaseIterable, Identifiable {
    case unlock, relax, none
    var id: String { rawValue }
    var title: String {
        switch self {
        case .unlock: return "Unlock automatically"
        case .relax: return "Trusted: only the relaxed method needed"
        case .none: return "Do nothing (lock-on-loss only)"
        }
    }
}

struct TriggerConfig: Codable, Identifiable, Equatable {
    var id = UUID()
    var kind: TriggerKind
    var name: String
    var enabled = true
    var effect: TriggerEffect = .relax
    var lockOnLoss = false
    var target = ""
    var rssi = -60
}

struct Profile: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var hand = "none"          // left / right / none
    var shortcut = ""          // Shortcuts.app shortcut to run (e.g. sets a Focus mode)
    var apps: [String] = []    // app paths to open
    var wallpaper = ""         // image path
    var music: EntranceMusic = .none
}

struct AppSettings: Codable {
    var setupComplete = false
    var salt = UUID().uuidString
    var overlayEnabled = true

    // Policy
    var factors: [MethodID] = [.pin]
    var mode: UnlockMode = .anyOf
    var defaultMethod: MethodID = .pin
    var gates: [MethodID] = []
    var gateMode: GateMode = .none
    var relaxedMethod: MethodID = .slideToUnlock
    var params: [String: [String: String]] = [:]

    // Layout & look
    var bandTop = 0.25
    var bandBottom = 0.72
    var cardWidth = 460.0
    var theme: OverlayTheme = .glass
    var accentHex = "#5AC8FA"
    var showSwitcher = true
    /// Open on a grid of every method instead of going straight to the default one.
    var showMethodPicker = true
    var customMethodOrder = false   // switcher uses the factors order instead of the Unlock Methods order
    /// Show a "Click to unlock" screen first; nothing (camera, mic…) starts until it is clicked.
    var clickToStart = true
    /// "click" or "slide" for that first screen.
    var startStyle = "click"
    /// Skin of the slider on that first screen (same skins as Slide to Unlock).
    var startSkin = "default"
    var startClickSkin = "default"
    var allScreens = false
    var showHints = true
    var cardOpacity = 0.9
    /// Liquid Glass style for the card: true = clear (wallpaper stays sharp), false = frosted (blurred).
    var clearGlass = true
    var cardWidthFraction = 0.62     // of the screen width
    var contentFill = 0.94           // how much of the card the method fills (tiny … huge)
    var layoutVersion = 1

    // Feel
    var haptics = true
    var hapticStrength = 2           // 1 light, 2 medium, 3 strong
    var uiSounds = true
    var soundVolume = 0.7

    // Unlocking
    var injection: InjectionStyle = .unicode
    var keyDelayMs = 3.0
    var preWakeKey = true
    var wakeDelayMs = 450.0
    var useSkyLight = true
    var lockSpaceLevel = 400
    var unlockTimeout = 6.0
    var edgeLight = true            // glow the screen edges when it is too dark for camera methods
    var successHold = 0.0          // seconds the "Unlocked" screen shows before the password is typed

    // Security
    var lockoutAfter = 5
    var lockoutSeconds = 30
    var intruderAfter = 2
    var intruderPhoto = true
    var intruderAudio = true
    var intruderAudioSeconds = 5.0
    var telegramEnabled = false
    var telegramChatID = ""
    var emailEnabled = false
    var emailTo = ""
    var trolls: [TrollKind] = []
    var trollAfter = 1
    var sirenText = "Step away from the Mac!"
    var duressEnabled = false
    var duressHash = ""
    var duressHideApps = true
    var duressQuitBrowsers = true
    var duressAlert = true
    var duressFolder = ""
    // More duress actions (all off by default)
    var duressQuitAll = false            // quit every open app (not just hide)
    var duressExtraApps = ""             // extra app names to quit, comma separated
    var duressCloseFinder = false        // close all Finder windows
    var duressMute = false
    var duressClearClipboard = false
    var duressWifiOff = false
    var duressEject = false              // eject external drives
    var duressOpenApps: [String] = []    // decoy apps to open
    var duressURL = ""                   // decoy web page
    var duressWallpaper = ""             // decoy wallpaper image
    var duressShortcut = ""              // Shortcuts.app shortcut to run
    var duressScript = ""                // shell script to run
    var duressRelockMinutes = 0          // lock again after N minutes (0 = never)
    var duressHideMenuIcon = false       // hide FluidUnlock's menu bar icon until a normal unlock
    var duressDisableOverlay = false     // turn FluidUnlock off (plain macOS lock screen next time)
    var duressFakeLowBattery = false
    var duressFakeCrash = false          // fake a crash screen, then brightness 0, keyboard light off, lock     // show a "low battery, shutting down" warning then lock

    // Presence
    var triggers: [TriggerConfig] = []
    var geofenceEnabled = false
    var geoLat = 0.0
    var geoLon = 0.0
    var geoRadius = 500.0
    var weatherCity = "Auckland"
    var weatherLat = -36.8485
    var weatherLon = 174.7633
    var weatherPasswords: [String: String] = [
        "clear": "sunshine", "cloudy": "greyskies", "fog": "foggy", "rain": "rainyday",
        "snow": "snowday", "storm": "thunder", "unknown": "noweather",
    ]

    // Companion
    var companionEnabled = false
    var companionPort = 47777
    var companionEffect: TriggerEffect = .unlock

    // After unlock
    var music: EntranceMusic = .none
    var customMusicPath = ""
    var musicVolume = 0.6
    var greeting = false
    var greetingWeather = true
    var greetingBattery = true
    var greetingCount = true
    var profiles: [Profile] = []
    var tarotWallpaper = false
    var postActionsForManualUnlock = false

    // Auto lock
    var faceAwayLock = false
    var faceCheckInterval = 10.0
    var faceAwayChecks = 3
    var hotkeyEnabled = true
    var launchAtLogin = false
}

final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    @Published var s: AppSettings { didSet { scheduleSave() } }

    private let url = Paths.support.appendingPathComponent("settings.json")
    private var saveWork: DispatchWorkItem?

    private init() {
        s = SettingsStore.load(from: Paths.support.appendingPathComponent("settings.json")) ?? AppSettings()
        migrate()
    }

    /// One-time tweaks for existing installs. Only touches the values named here.
    private func migrate() {
        if s.layoutVersion < 2 {
            s.bandBottom = max(s.bandBottom, 0.83)
            s.cardWidthFraction = 0.62
            s.keyDelayMs = 3
            s.layoutVersion = 2
            saveNow()
        }
        if s.layoutVersion < 3 {
            // 0 ms between keys drops characters on the lock screen; 3 ms is the reliable minimum.
            s.keyDelayMs = max(3, s.keyDelayMs)
            s.layoutVersion = 3
            saveNow()
        }
        if s.layoutVersion < 4 {
            // Touch ID, clap rhythm, Morse and the typing test were removed.
            s.factors.removeAll { $0.isRetired }
            s.gates.removeAll { $0.isRetired }
            if s.defaultMethod.isRetired { s.defaultMethod = s.factors.first ?? .pin }
            if s.relaxedMethod.isRetired { s.relaxedMethod = .slideToUnlock }
            s.layoutVersion = 4
            saveNow()
        }
    }

    /// Loads settings, filling any keys missing from older files with defaults.
    private static func load(from url: URL) -> AppSettings? {
        guard let data = try? Data(contentsOf: url),
              let stored = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let defData = try? JSONEncoder().encode(AppSettings()),
              var merged = try? JSONSerialization.jsonObject(with: defData) as? [String: Any]
        else { return nil }
        for (k, v) in stored where merged[k] != nil { merged[k] = v }
        guard let mData = try? JSONSerialization.data(withJSONObject: merged) else { return nil }
        if let s = try? JSONDecoder().decode(AppSettings.self, from: mData) { return s }
        // A single bad key should not wipe everything: retry key by key.
        var best = defData
        for (k, v) in stored {
            guard var trial = try? JSONSerialization.jsonObject(with: best) as? [String: Any] else { break }
            trial[k] = v
            if let td = try? JSONSerialization.data(withJSONObject: trial), (try? JSONDecoder().decode(AppSettings.self, from: td)) != nil {
                best = td
            }
        }
        return try? JSONDecoder().decode(AppSettings.self, from: best)
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: w)
    }

    func saveNow() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(s) {
            try? data.write(to: url, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        }
    }

    // MARK: Per-method params

    func p(_ m: MethodID, _ key: String, _ def: String = "") -> String { s.params[m.rawValue]?[key] ?? def }
    func pInt(_ m: MethodID, _ key: String, _ def: Int) -> Int { Int(p(m, key, "")) ?? def }
    func pDouble(_ m: MethodID, _ key: String, _ def: Double) -> Double { Double(p(m, key, "")) ?? def }
    func pBool(_ m: MethodID, _ key: String, _ def: Bool) -> Bool {
        let v = p(m, key, ""); return v.isEmpty ? def : v == "1"
    }

    func setP(_ m: MethodID, _ key: String, _ value: String) {
        var d = s.params[m.rawValue] ?? [:]
        d[key] = value
        s.params[m.rawValue] = d
    }

    func setSecret(_ m: MethodID, _ key: String, _ plain: String) {
        setP(m, key, Secret.digest(plain, scope: "\(m.rawValue).\(key)"))
    }

    func checkSecret(_ m: MethodID, _ key: String, _ plain: String) -> Bool {
        Secret.matches(plain, scope: "\(m.rawValue).\(key)", stored: p(m, key))
    }

    func hasSecret(_ m: MethodID, _ key: String) -> Bool { !p(m, key).isEmpty }

    func str(_ m: MethodID, _ key: String, _ def: String = "") -> Binding<String> {
        Binding(get: { self.p(m, key, def) }, set: { self.setP(m, key, $0) })
    }

    func int(_ m: MethodID, _ key: String, _ def: Int) -> Binding<Int> {
        Binding(get: { self.pInt(m, key, def) }, set: { self.setP(m, key, String($0)) })
    }

    func dbl(_ m: MethodID, _ key: String, _ def: Double) -> Binding<Double> {
        Binding(get: { self.pDouble(m, key, def) }, set: { self.setP(m, key, String($0)) })
    }

    func bool(_ m: MethodID, _ key: String, _ def: Bool) -> Binding<Bool> {
        Binding(get: { self.pBool(m, key, def) }, set: { self.setP(m, key, $0 ? "1" : "0") })
    }

    // MARK: Method readiness

    func isConfigured(_ m: MethodID) -> Bool {
        switch m {
        case .pin, .password, .pattern, .emojiPassword, .pianoMelody, .safeDial, .rotaryDial, .qrCode, .morse, .passphrase:
            return hasSecret(m, "secret")
        case .handGesture, .colorSequence, .lightBlink, .winkCode, .coverCode, .clapPattern, .melody, .instrument, .doodle, .forcePressure, .lidAngle, .expression:
            return !p(m, "template").isEmpty
        case .brightnessVolume:
            return !p(m, "brightness").isEmpty
        case .usbKey:
            return !p(m, "keys").isEmpty
        case .chargerRhythm:
            return p(m, "mode", "rhythm") == "state" || !p(m, "template").isEmpty
        case .face:
            return FaceStore.shared.count > 0
        case .objectKey:
            return ObjectStore.shared.count > 0
        default:
            return true
        }
    }

    var secretFactorCount: Int { s.factors.filter { $0.strength == .secret || $0.strength == .biometric }.count }
}
