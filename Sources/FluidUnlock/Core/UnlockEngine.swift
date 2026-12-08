import Foundation
import AppKit
import SwiftUI

/// Passed into every challenge view so it can report success/failure.
final class ChallengeContext: ObservableObject {
    let method: MethodID
    let preview: Bool
    @Published var message = ""
    @Published var shakeCount = 0
    private var done = false
    /// False once the user switches away from this method (or the lock ends); delayed work checks it.
    private(set) var live = true
    func retire() { live = false }
    /// Like `after`, but skipped if this method is no longer on screen.
    func later(_ t: Double, _ f: @escaping () -> Void) { after(t) { [weak self] in if self?.live == true { f() } } }
    private let onSuccess: (UnlockOutcome) -> Void
    private let onFailure: (String, Bool) -> Void

    init(method: MethodID, preview: Bool, onSuccess: @escaping (UnlockOutcome) -> Void, onFailure: @escaping (String, Bool) -> Void) {
        self.method = method
        self.preview = preview
        self.onSuccess = onSuccess
        self.onFailure = onFailure
    }

    var store: SettingsStore { .shared }

    func succeed(_ o: UnlockOutcome = UnlockOutcome()) {
        onMain {
            guard !self.done, self.live else { return }
            self.done = true
            Haptics.success()
            self.onSuccess(o)
        }
    }

    /// `attempt`: counts toward intruder/lockout thresholds (wrong secret). Games losing do not.
    func fail(_ reason: String, attempt: Bool = true) {
        onMain {
            guard !self.done, self.live else { return }
            self.message = reason
            self.shakeCount += 1
            Synth.shared.failure()
            Haptics.failure()
            self.onFailure(reason, attempt)
        }
    }

    func hint(_ s: String) { onMain { if self.live { self.message = s } } }

    func checkDuress(_ plain: String) -> Bool {
        let s = store.s
        return s.duressEnabled && Secret.matches(plain, scope: "duress", stored: s.duressHash)
    }
}

final class UnlockEngine: ObservableObject {
    static let shared = UnlockEngine()

    @Published var isLocked = false
    @Published var preview = false
    @Published var current: MethodID?
    @Published var choices: [MethodID] = []
    @Published var queue: [MethodID] = []       // remaining steps after current
    @Published var stepIndex = 0
    @Published var stepCount = 1
    @Published var inGateStage = false
    @Published var failures = 0
    @Published var lockoutUntil: Date?
    @Published var banner: String?
    @Published var blockedReason: String?
    @Published var relaxedReason: String?
    @Published var activeTroll: TrollKind?
    @Published var unlocking = false
    @Published var successFlash = false
    @Published var session = UUID()
    @Published var context: ChallengeContext?
    @Published var cardHasKeyboard = false
    /// What the card shows: a method, the grid of all methods, or the "Click to unlock" screen.
    enum CardScreen { case method, picker, start }
    @Published var screen: CardScreen = .method
    private var firstStep: MethodID?
    /// The method grid is available (Any-one mode, several methods, first step).
    var pickerAvailable: Bool {
        store.s.showMethodPicker && store.s.mode == .anyOf && relaxedReason == nil && stepIndex == 0 && choices.count > 1
    }

    private var stickyRelax = false
    private var outcome = UnlockOutcome()
    private var usedMethods: [String] = []
    private var unlockedByUs = false
    private var unlockTimeoutWork: DispatchWorkItem?
    private var store: SettingsStore { .shared }

    // MARK: Lifecycle

    func lockBegan() {
        isLocked = true
        PresenceManager.shared.noteLocked()
        IntruderService.shared.noteLocked()
        stickyRelax = false
        failures = 0
        resetSession()
        if store.s.geofenceEnabled { LocationService.shared.start() }
        evaluateGeofence()
        if store.s.factors.contains(.weatherPassword) || store.s.greeting { WeatherService.shared.refresh() }
    }

    func systemUnlocked() {
        let wasOurs = unlockedByUs
        isLocked = false
        EdgeLight.shared.watch(nil)
        unlocking = false
        unlockTimeoutWork?.cancel()
        activeTroll = nil
        context?.retire()
        context = nil
        OverlayController.shared.hide()
        if !wasOurs { StatsStore.shared.record("System (manual)", success: true) }
        PostUnlock.run(outcome: outcome, method: usedMethods.joined(separator: "+"), manual: !wasOurs)
        IntruderService.shared.reportAfterUnlock()
        unlockedByUs = false
        outcome = UnlockOutcome()
        AutoLockMonitor.shared.update()
    }

    func startPreview() {
        preview = true
        failures = 0
        resetSession()
    }

    func endPreview() {
        preview = false
        EdgeLight.shared.watch(nil)
        if themeTest != nil { themeTest = nil; debugSkin = nil }
        context?.retire()
        context = nil
        activeTroll = nil
    }

    /// Display sleep, lid close or wake while locked: go back to the first screen (click/slide to start).
    func restartAfterSleep() {
        guard isLocked, !unlocking, !preview else { return }
        context?.retire()
        context = nil
        resetSession()
    }

    func resetSession() {
        outcome = UnlockOutcome()
        usedMethods = []
        banner = nil
        successFlash = false
        unlocking = false
        buildPlan()
    }

    private var factorPool: [MethodID] {
        let pool = store.s.factors.filter { !$0.isRetired && store.isConfigured($0) }
        return pool.isEmpty ? [.slideToUnlock] : pool
    }

    private func buildPlan() {
        let s = store.s
        var factorSteps: [MethodID]
        choices = []
        if relaxedReason != nil {
            factorSteps = [s.relaxedMethod]
        } else {
            switch s.mode {
            case .anyOf:
                choices = s.customMethodOrder ? factorPool : factorPool.sorted { (MethodID.allCases.firstIndex(of: $0) ?? 0) < (MethodID.allCases.firstIndex(of: $1) ?? 0) }
                let first = choices.contains(s.defaultMethod) ? s.defaultMethod : choices[0]
                factorSteps = [first]
            case .chain:
                factorSteps = factorPool
            case .random:
                factorSteps = [factorPool.randomElement()!]
            }
        }
        var gates: [MethodID] = []
        switch s.gateMode {
        case .none: break
        case .all: gates = s.gates
        case .randomOne: if let g = s.gates.randomElement() { gates = [g] }
        }
        gateStartIndex = factorSteps.count
        let all = factorSteps + gates
        stepCount = all.count
        stepIndex = 0
        queue = Array(all.dropFirst())
        firstStep = all.first
        if s.clickToStart && relaxedReason == nil {
            screen = .start; setCurrent(nil)
        } else if pickerAvailable {
            screen = .picker; setCurrent(nil)
        } else {
            screen = .method; setCurrent(all.first)
        }
    }

    /// "Click to unlock" pressed: open the method grid or the default method.
    func startTapped() {
        if pickerAvailable { screen = .picker; setCurrent(nil) } else { screen = .method; setCurrent(firstStep) }
    }

    /// Back to the grid of all methods.
    func showPicker() {
        guard pickerAvailable else { return }
        screen = .picker
        setCurrent(nil)
    }

    private var gateStartIndex = 1

    private func setCurrent(_ m: MethodID?) {
        current = m
        EdgeLight.shared.watch(m)
        inGateStage = stepIndex >= gateStartIndex
        session = UUID()
        context?.retire()
        if context != nil { Synth.shared.stopAll() }
        guard let m else { context = nil; return }
        context = ChallengeContext(method: m, preview: preview,
                                   onSuccess: { [weak self] o in self?.stepSucceeded(m, o) },
                                   onFailure: { [weak self] r, a in self?.stepFailed(m, r, attempt: a) })
    }

    func select(_ m: MethodID) {
        guard stepIndex == 0, choices.contains(m) else { return }
        screen = .method
        setCurrent(m)
    }

    // MARK: Theme test run

    /// "Test all themes": the method and its skins, stepped through one by one in the preview with test codes.
    struct ThemeTest { var method: MethodID; var skins: [String]; var index: Int }
    @Published var themeTest: ThemeTest?
    /// Codes used instead of your real ones during a theme test.
    static let testRotary = "12"
    static let testPIN = "1234"
    static let testPattern = "3:0-3-6-7-8"     // an L: down the left column, then along the bottom

    func startThemeTest(_ m: MethodID) {
        let skins = Skins.options(for: m).map(\.id)
        guard !skins.isEmpty else { return }
        OverlayController.shared.openPreview()
        themeTest = ThemeTest(method: m, skins: skins, index: 0)
        showThemeTestStep()
    }

    private func showThemeTestStep() {
        guard let t = themeTest else { return }
        debugSkin = t.skins[t.index]
        screen = .method
        successFlash = false
        choices = []
        queue = []
        stepCount = t.skins.count
        stepIndex = t.index
        setCurrent(t.method)
        let hint: String
        switch t.method {
        case .pin: hint = "Test code: \(Self.testPIN)"
        case .pattern: hint = "Test pattern: an L — down the left side, then along the bottom"
        case .holdToUnlock: hint = "Hold for 2 seconds"
        case .pressAnyKey: hint = "Click it"
        case .rotaryDial: hint = "Test number: \(Self.testRotary)"
        case .usbKey: hint = "No key needed in a test: click to play the animation"
        default: hint = "Slide all the way"
        }
        context?.hint(hint)
    }

    var themeTestSkinTitle: String? {
        guard let t = themeTest else { return nil }
        let id = t.skins[t.index]
        let title = Skins.options(for: t.method).first { $0.id == id }?.title ?? id
        return "\(title) (\(t.index + 1)/\(t.skins.count))"
    }

    /// Debug: show any method in the preview card (used for layout screenshots).
    var debugSkin: String?
    /// Recording a demo video: success shows the unlocked screen but nothing closes.
    static var demoMode = false
    func debugPicker() {
        debugSkin = nil; preview = true; successFlash = false; banner = nil; stepIndex = 0; queue = []; stepCount = 1
        choices = factorPool.sorted { (MethodID.allCases.firstIndex(of: $0) ?? 0) < (MethodID.allCases.firstIndex(of: $1) ?? 0) }
        screen = .picker; setCurrent(nil)
    }
    func debugShow(_ m: MethodID, skin: String? = nil) { debugSkin = skin; screen = .method; preview = true; successFlash = false; banner = nil; stepIndex = 0; choices = []; queue = []; stepCount = 1; setCurrent(m) }

    /// Restart the current method (e.g. after losing a game).
    func retryCurrent() { setCurrent(current) }

    // MARK: Results

    private func stepSucceeded(_ m: MethodID, _ o: UnlockOutcome) {
        if var t = themeTest {
            Synth.shared.success()
            if t.index + 1 < t.skins.count {
                t.index += 1
                themeTest = t
                banner = "✓ Theme passed"
                showThemeTestStep()
                after(1.2) { [weak self] in if self?.banner == "✓ Theme passed" { self?.banner = nil } }
            } else {
                banner = "✓ All \(t.skins.count) themes tested"
                successFlash = true
                after(1.6) { OverlayController.shared.closePreview() }
            }
            return
        }
        usedMethods.append(m.title)
        if o.duress { outcome.duress = true }
        if let p = o.profileHint { outcome.profileHint = p }
        if let c = o.tarotCard { outcome.tarotCard = c }
        if queue.isEmpty {
            finish(source: usedMethods.joined(separator: " → "))
        } else {
            stepIndex += 1
            screen = .method
            let next = queue.removeFirst()
            banner = "✓ \(m.title) passed"
            setCurrent(next)
            Synth.shared.success()
        }
    }

    private func stepFailed(_ m: MethodID, _ reason: String, attempt: Bool) {
        guard attempt else { return }
        failures += 1
        StatsStore.shared.record(m.title, success: false, note: reason)
        let s = store.s
        if !preview, failures == s.intruderAfter { IntruderService.shared.capture(reason: "\(failures) failed unlock attempts") }
        if !s.trolls.isEmpty, failures >= s.trollAfter, let t = s.trolls.randomElement() { startTroll(t) }
        if s.lockoutAfter > 0, failures % s.lockoutAfter == 0 {
            let mult = Double(failures / s.lockoutAfter)
            lockoutUntil = Date().addingTimeInterval(Double(s.lockoutSeconds) * mult)
        }
    }

    var lockedOut: Bool { (lockoutUntil ?? .distantPast) > Date() }

    // MARK: Trolls

    func startTroll(_ t: TrollKind) {
        activeTroll = t
        OverlayController.shared.setFullscreen(true)
        if t == .siren {
            let old = SystemInfo.volume
            SystemInfo.volume = 1
            Synth.shared.siren(seconds: 3)
            after(0.3) { Synth.shared.airhorn() }
            after(1.5) { Synth.shared.say(self.store.s.sirenText, rate: 0.45) }
            after(6) { if let old { SystemInfo.volume = old } }
        }
    }

    func endTroll() {
        activeTroll = nil
        Synth.shared.stopAll()
        OverlayController.shared.setFullscreen(false)
    }

    // MARK: Trusted / blocked state

    func setRelaxed(_ reason: String?, sticky: Bool = false) {
        if sticky { stickyRelax = true }
        let newReason = reason ?? (stickyRelax ? relaxedReason : nil)
        guard newReason != relaxedReason else { return }
        relaxedReason = newReason
        if isLocked && !unlocking && stepIndex == 0 { buildPlan() }
    }

    func evaluateGeofence() {
        if let inside = LocationService.shared.insideGeofence, !inside {
            blockedReason = "Unlocking disabled — this Mac is outside its safe zone."
        } else {
            blockedReason = nil
        }
    }

    // MARK: Unlocking

    func triggerUnlock(source: String) {
        guard isLocked, blockedReason == nil, !unlocking else { return }
        usedMethods = [source]
        finish(source: source)
    }

    private func finish(source: String) {
        Synth.shared.unlockChime()
        EdgeLight.shared.watch(nil)
        if preview && Self.demoMode {
            successFlash = true
            return
        }
        if preview {
            successFlash = true
            StatsStore.shared.record("Preview: \(source)", success: true)
            after(1.4 + store.s.successHold) { OverlayController.shared.closePreview() }
            return
        }
        guard blockedReason == nil else { banner = blockedReason; return }
        guard let pw = Keychain.systemPassword, !pw.isEmpty else {
            banner = "No Mac password saved — open FluidUnlock settings and run setup."
            return
        }
        successFlash = true
        unlocking = true
        unlockedByUs = true
        StatsStore.shared.record(source, success: true)
        Log.info("Unlock via \(source): typing password")
        // Stop the input bridge (so it can't capture our own keystrokes) and give keyboard focus back
        // to the lock screen's password field. The card stays put and shows its success animation.
        LockInputBridge.shared.stop()
        // Optionally let the "Unlocked" screen show for a while before macOS actually unlocks.
        after(max(0, store.s.successHold)) { [weak self] in
            guard let self, self.isLocked, self.unlocking else { return }
            OverlayController.shared.releaseFocus()
            PasswordInjector.unlock(password: pw) {
                Log.info("Password typed; waiting for macOS to unlock")
                let w = DispatchWorkItem { [weak self] in self?.unlockDidTimeout() }
                self.unlockTimeoutWork = w
                DispatchQueue.main.asyncAfter(deadline: .now() + self.store.s.unlockTimeout, execute: w)
            }
        }
    }

    private func unlockDidTimeout() {
        guard isLocked else { return }
        Log.info("Unlock timed out — macOS still locked")
        unlocking = false
        unlockedByUs = false
        successFlash = false
        banner = LockService.accessibilityTrusted
            ? "macOS didn't accept the typed password. Is the saved Mac password current? (Settings → Advanced)"
            : "FluidUnlock needs Accessibility permission to type your password."
        buildPlan()
        OverlayController.shared.show()
    }
}
