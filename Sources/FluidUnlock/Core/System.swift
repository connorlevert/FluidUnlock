import ObjectiveC
import Foundation
import AppKit
import ApplicationServices
import IOKit
import IOKit.ps
import IOKit.pwr_mgt
import IOKit.hid
import CoreAudio
import Carbon.HIToolbox

// MARK: - Locking & permissions

enum LockService {
    static func lockNow() {
        if let h = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_NOW),
           let sym = dlsym(h, "SACLockScreenImmediate") {
            typealias Fn = @convention(c) () -> Int32
            _ = unsafeBitCast(sym, to: Fn.self)()
            return
        }
        Shell.runAsync("/usr/bin/pmset", ["displaysleepnow"])
    }

    static var isScreenLocked: Bool {
        guard let d = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (d["CGSSessionScreenIsLocked"] as? Bool) ?? ((d["CGSSessionScreenIsLocked"] as? Int) == 1)
    }

    static var accessibilityTrusted: Bool { AXIsProcessTrusted() }

    static func promptAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func openPrivacy(_ anchor: String) {
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") { NSWorkspace.shared.open(u) }
    }

    static func wakeDisplay() {
        var id: IOPMAssertionID = 0
        IOPMAssertionDeclareUserActivity("FluidUnlock" as CFString, kIOPMUserActiveLocal, &id)
    }
}

// MARK: - SkyLight (private) – lets our window live on the lock-screen space.

enum SkyLight {
    private static let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_NOW)
    private typealias MainConn = @convention(c) () -> Int32
    private typealias SpaceCreate = @convention(c) (Int32, Int32, UnsafeRawPointer?) -> UInt64
    private typealias SetLevel = @convention(c) (Int32, UInt64, Int32) -> Int32
    private typealias ShowSpaces = @convention(c) (Int32, CFArray) -> Int32
    private typealias AddWindows = @convention(c) (Int32, UInt64, CFArray, Int32) -> Int32

    private static func fn<T>(_ name: String, _ t: T.Type) -> T? {
        guard let h = handle, let s = dlsym(h, name) else { return nil }
        return unsafeBitCast(s, to: t)
    }

    private static var space: UInt64 = 0
    private static var spaceLevel: Int32 = 0

    static var available: Bool { fn("SLSMainConnectionID", MainConn.self) != nil && fn("SLSSpaceCreate", SpaceCreate.self) != nil }

    @discardableResult
    static func attach(_ window: NSWindow, level: Int) -> Bool {
        guard let main = fn("SLSMainConnectionID", MainConn.self),
              let create = fn("SLSSpaceCreate", SpaceCreate.self),
              let setLevel = fn("SLSSpaceSetAbsoluteLevel", SetLevel.self),
              let show = fn("SLSShowSpaces", ShowSpaces.self),
              let add = fn("SLSSpaceAddWindowsAndRemoveFromSpaces", AddWindows.self) else { return false }
        let cid = main()
        if space == 0 || spaceLevel != Int32(level) {
            space = create(cid, 1, nil)
            spaceLevel = Int32(level)
            _ = setLevel(cid, space, Int32(level))
            _ = show(cid, [NSNumber(value: space)] as CFArray)
        }
        let r = add(cid, space, [NSNumber(value: window.windowNumber)] as CFArray, 7)
        if r != 0 { Log.info("SLSSpaceAddWindowsAndRemoveFromSpaces returned \(r) for window \(window.windowNumber) space \(space)") }
        return r == 0
    }

    private typealias WinGetTransform = @convention(c) (Int32, UInt32, UnsafeMutablePointer<CGAffineTransform>) -> Int32

    /// Diagnostics for blur on the lock screen: the lock-screen space or the window may carry a scale or a
    /// fractional offset from WindowServer, which resamples the whole card. Snaps the space back to identity.
    static func checkTransforms(_ window: NSWindow) {
        guard let main = fn("SLSMainConnectionID", MainConn.self) else { return }
        let cid = main()
        let wid = UInt32(window.windowNumber)
        var parts: [String] = []
        if let getW = fn("SLSGetWindowTransform", WinGetTransform.self) {
            var t = CGAffineTransform.identity
            let r = getW(cid, wid, &t)
            parts.append("window=\(t) (\(r))")
        }
        Log.info("Render transforms: " + parts.joined(separator: " "))
    }
}

// MARK: - Typing the system password into the lock screen

enum PasswordInjector {
    static func unlock(password: String, completion: @escaping () -> Void) {
        let s = SettingsStore.shared.s
        DispatchQueue.global(qos: .userInteractive).async {
            let asleep = CGDisplayIsAsleep(CGMainDisplayID()) != 0
            LockService.wakeDisplay()
            if asleep {
                usleep(useconds_t(s.wakeDelayMs * 1000))
                if s.preWakeKey { postKey(56, down: true); postKey(56, down: false); usleep(150_000) }
            }
            // Make sure keystrokes land in the lock screen's password field, not in our card.
            let focused = focusLoginPasswordField()
            Log.info("Password field focus via Accessibility: \(focused ? "ok" : "not found — typing into current focus")")
            usleep(focused ? 20_000 : 0)
            // Replace whatever is already in the password field: empty it via Accessibility, then
            // Cmd+A (with a real Command key press) + Delete, then extra backspaces for anything left.
            let gap = useconds_t(max(3, s.keyDelayMs) * 1000)
            let leftover = clearLoginPasswordField()
            postKey(55, down: true, flags: .maskCommand); usleep(gap)
            postKey(0, down: true, flags: .maskCommand); usleep(gap)
            postKey(0, down: false, flags: .maskCommand); usleep(gap)
            postKey(55, down: false); usleep(gap)
            postKey(51, down: true); usleep(gap); postKey(51, down: false); usleep(gap)
            for _ in 0..<min(leftover, 200) { postKey(51, down: true); usleep(gap); postKey(51, down: false); usleep(gap) }
            switch s.injection {
            case .unicode: typeUnicode(password, delay: max(3, s.keyDelayMs))
            case .keycodes: typeKeycodes(password, delay: max(3, s.keyDelayMs))
            case .appleScript: typeAppleScript(password)
            }
            if s.injection != .appleScript {
                usleep(max(gap, 10_000))
                postKey(36, down: true); postKey(36, down: false)
            }
            DispatchQueue.main.async(execute: completion)
        }
    }

    private static let source = CGEventSource(stateID: .hidSystemState)

    private static var loginField: AXUIElement?

    /// Empties the focused login password field via Accessibility. Returns how many characters may remain
    /// (so the caller can backspace them), or 0 if it is confirmed empty / unknown.
    static func clearLoginPasswordField() -> Int {
        // Count what's in the field *before* touching it; if it can't be read, assume up to 40 characters.
        var count: Int?
        if let f = loginField {
            var n: CFTypeRef?
            if AXUIElementCopyAttributeValue(f, kAXNumberOfCharactersAttribute as CFString, &n) == .success, let c = n as? Int { count = c }
            var v: CFTypeRef?
            if count == nil, AXUIElementCopyAttributeValue(f, kAXValueAttribute as CFString, &v) == .success, let str = v as? String { count = str.count }
        }
        Log.info("Password field had \(count.map(String.init) ?? "unknown") character(s)")
        return (count ?? 40) + 2   // backspaces are harmless on an empty field
    }

    /// Takes focus off the lock screen's password field so macOS Secure Input releases the keyboard
    /// and the card can receive typing. Returns true if the field gave up focus.
    @discardableResult static func blurLoginPasswordField() -> Bool {
        if loginField == nil { _ = focusLoginPasswordField() }
        guard let f = loginField else { return false }
        AXUIElementSetAttributeValue(f, kAXFocusedAttribute as CFString, kCFBooleanFalse)
        // Focus some other control in the lock screen so keystrokes stop landing in the password field.
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.loginwindow").first,
           let other = findElement(AXUIElementCreateApplication(app.processIdentifier), role: kAXButtonRole as String, depth: 0) {
            let r = AXUIElementSetAttributeValue(other, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            Log.info("Moved lock-screen focus to a button: \(r == .success)")
        }
        var v: CFTypeRef?
        AXUIElementCopyAttributeValue(f, kAXFocusedAttribute as CFString, &v)
        return (v as? Bool) == false
    }

    /// Finds loginwindow's secure text field and focuses it.
    static func focusLoginPasswordField() -> Bool {
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.loginwindow")
        for app in apps {
            let root = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(root, 0.25)
            if let field = findSecureField(root, depth: 0) {
                AXUIElementSetAttributeValue(field, kAXFocusedAttribute as CFString, kCFBooleanTrue)
                loginField = field
                return true
            }
        }
        return false
    }

    private static func findElement(_ el: AXUIElement, role: String, depth: Int) -> AXUIElement? {
        guard depth < 14 else { return nil }
        var r: CFTypeRef?
        if depth > 0, AXUIElementCopyAttributeValue(el, kAXRoleAttribute as CFString, &r) == .success, (r as? String) == role {
            var settable = DarwinBoolean(false)
            if AXUIElementIsAttributeSettable(el, kAXFocusedAttribute as CFString, &settable) == .success, settable.boolValue { return el }
        }
        var kids: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXChildrenAttribute as CFString, &kids) == .success,
              let arr = kids as? [AXUIElement] else { return nil }
        for k in arr { if let f = findElement(k, role: role, depth: depth + 1) { return f } }
        return nil
    }

    private static func findSecureField(_ el: AXUIElement, depth: Int) -> AXUIElement? {
        guard depth < 14 else { return nil }
        var sub: CFTypeRef?
        if AXUIElementCopyAttributeValue(el, kAXSubroleAttribute as CFString, &sub) == .success,
           (sub as? String) == (kAXSecureTextFieldSubrole as String) { return el }
        var kids: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXChildrenAttribute as CFString, &kids) == .success,
              let arr = kids as? [AXUIElement] else { return nil }
        for k in arr { if let f = findSecureField(k, depth: depth + 1) { return f } }
        return nil
    }

    static func postKey(_ code: CGKeyCode, down: Bool, flags: CGEventFlags = []) {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { return }
        e.flags = flags
        e.post(tap: .cghidEventTap)
    }

    private static func typeUnicode(_ s: String, delay: Double) {
        for ch in s {
            var units = Array(String(ch).utf16)
            for down in [true, false] {
                guard let e = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down) else { continue }
                e.keyboardSetUnicodeString(stringLength: units.count, unicodeString: &units)
                e.post(tap: .cghidEventTap)
                usleep(useconds_t(max(1, delay * 500)))
            }
            usleep(useconds_t(max(1500, delay * 1000)))
        }
    }

    private static func typeKeycodes(_ s: String, delay: Double) {
        for ch in s {
            guard let (code, shift) = usKey(ch) else { continue }
            let flags: CGEventFlags = shift ? .maskShift : []
            if shift { postKey(56, down: true) }
            postKey(code, down: true, flags: flags)
            usleep(useconds_t(delay * 500))
            postKey(code, down: false, flags: flags)
            if shift { postKey(56, down: false) }
            usleep(useconds_t(delay * 1000))
        }
    }

    private static func typeAppleScript(_ s: String) {
        let esc = s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let src = "tell application \"System Events\"\nkeystroke \"a\" using command down\nkey code 51\nkeystroke \"\(esc)\"\ndelay 0.1\nkey code 36\nend tell"
        DispatchQueue.main.sync {
            var err: NSDictionary?
            NSAppleScript(source: src)?.executeAndReturnError(&err)
            if let err { Log.info("AppleScript injection error: \(err)") }
        }
    }

    private static let usMap: [Character: CGKeyCode] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15,
        "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29,
        "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44,
        "n": 45, "m": 46, ".": 47, "`": 50, " ": 49,
    ]
    private static let shifted: [Character: Character] = [
        "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0", "_": "-", "+": "=",
        "{": "[", "}": "]", "|": "\\", ":": ";", "\"": "'", "<": ",", ">": ".", "?": "/", "~": "`",
    ]

    private static func usKey(_ c: Character) -> (CGKeyCode, Bool)? {
        if let k = usMap[c] { return (k, false) }
        if c.isUppercase, let lower = c.lowercased().first, let k = usMap[lower] { return (k, true) }
        if let base = shifted[c], let k = usMap[base] { return (k, true) }
        return nil
    }
}

// MARK: - Hardware readouts

enum SystemInfo {
    static var batteryPercent: Int? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            if let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
               let cur = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 {
                return Int((Double(cur) / Double(max) * 100).rounded())
            }
        }
        return nil
    }

    static var isCharging: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return false }
        for ps in list {
            if let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any] {
                return (d[kIOPSIsChargingKey] as? Bool) ?? false
            }
        }
        return false
    }

    /// (cycle count, health %)
    static var batteryHealth: (Int, Int)? {
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard svc != 0 else { return nil }
        defer { IOObjectRelease(svc) }
        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let d = props?.takeRetainedValue() as? [String: Any] else { return nil }
        let cycles = d["CycleCount"] as? Int ?? 0
        let design = d["DesignCapacity"] as? Int ?? 0
        let maxCap = (d["AppleRawMaxCapacity"] as? Int) ?? (d["NominalChargeCapacity"] as? Int) ?? 0
        guard design > 0 else { return (cycles, 100) }
        return (cycles, min(100, Int(Double(maxCap) / Double(design) * 100)))
    }

    // Brightness via private DisplayServices
    private static let ds = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/Versions/A/DisplayServices", RTLD_NOW)
    static var brightness: Double? {
        guard let ds, let sym = dlsym(ds, "DisplayServicesGetBrightness") else { return nil }
        typealias Fn = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
        var v: Float = 0
        let r = unsafeBitCast(sym, to: Fn.self)(CGMainDisplayID(), &v)
        return r == 0 ? Double(v) : nil
    }

    static func setBrightness(_ v: Double) {
        guard let ds, let sym = dlsym(ds, "DisplayServicesSetBrightness") else { return }
        typealias Fn = @convention(c) (UInt32, Float) -> Int32
        _ = unsafeBitCast(sym, to: Fn.self)(CGMainDisplayID(), Float(max(0, min(1, v))))
    }

    // Keyboard backlight via private CoreBrightness (KeyboardBrightnessClient)
    private static let cb = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW)
    private static let kbClient: NSObject? = {
        _ = cb
        guard let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return nil }
        return cls.init()
    }()
    private static var keyboardIDs: [UInt64] {
        guard let c = kbClient, c.responds(to: NSSelectorFromString("copyKeyboardBacklightIDs")),
              let ids = c.perform(NSSelectorFromString("copyKeyboardBacklightIDs"))?.takeRetainedValue() as? [NSNumber] else { return [1] }
        return ids.map(\.uint64Value)
    }
    static var keyboardBacklight: Double? {
        let sel = NSSelectorFromString("brightnessForKeyboard:")
        guard let c = kbClient, c.responds(to: sel), let id = keyboardIDs.first, let m = class_getInstanceMethod(type(of: c), sel) else { return nil }
        typealias Fn = @convention(c) (AnyObject, Selector, UInt64) -> Float
        return Double(unsafeBitCast(method_getImplementation(m), to: Fn.self)(c, sel, id))
    }
    static func setKeyboardBacklight(_ v: Double) {
        guard let c = kbClient else { Log.info("Keyboard backlight: CoreBrightness unavailable"); return }
        for id in keyboardIDs {
            let autoSel = NSSelectorFromString("enableAutoBrightness:forKeyboard:")
            if let m = class_getInstanceMethod(type(of: c), autoSel) {
                typealias AutoFn = @convention(c) (AnyObject, Selector, Bool, UInt64) -> Bool
                _ = unsafeBitCast(method_getImplementation(m), to: AutoFn.self)(c, autoSel, v > 0, id)
            }
            let sel = NSSelectorFromString("setBrightness:forKeyboard:")
            if let m = class_getInstanceMethod(type(of: c), sel) {
                typealias Fn = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool
                _ = unsafeBitCast(method_getImplementation(m), to: Fn.self)(c, sel, Float(v), id)
            }
        }
    }

    // Volume via CoreAudio
    private static func defaultOutput() -> AudioDeviceID? {
        var dev = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &dev) == noErr else { return nil }
        return dev
    }

    static var volume: Double? {
        get {
            guard let dev = defaultOutput() else { return nil }
            for el in [kAudioObjectPropertyElementMain, 1] {
                var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar, mScope: kAudioDevicePropertyScopeOutput, mElement: el)
                var v = Float32(0); var size = UInt32(MemoryLayout<Float32>.size)
                if AudioObjectHasProperty(dev, &addr), AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &v) == noErr { return Double(v) }
            }
            return nil
        }
        set {
            guard let dev = defaultOutput(), let nv = newValue else { return }
            for el in [kAudioObjectPropertyElementMain, 1, 2] {
                var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar, mScope: kAudioDevicePropertyScopeOutput, mElement: el)
                var v = Float32(nv)
                if AudioObjectHasProperty(dev, &addr) {
                    AudioObjectSetPropertyData(dev, &addr, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
                }
            }
            var muteAddr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
            var zero: UInt32 = 0
            if AudioObjectHasProperty(dev, &muteAddr) { AudioObjectSetPropertyData(dev, &muteAddr, 0, nil, 4, &zero) }
        }
    }

    static var uptimeMinutes: Int { Int(ProcessInfo.processInfo.systemUptime / 60) }

    static var firstName: String {
        NSFullUserName().split(separator: " ").first.map(String.init) ?? NSUserName()
    }
}

// MARK: - Lid angle sensor (Apple Silicon MacBooks with the HID lid sensor)

final class LidAngleSensor {
    static let shared = LidAngleSensor()
    private var device: IOHIDDevice?
    private var manager: IOHIDManager?

    private init() {
        let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let match: [String: Any] = [kIOHIDVendorIDKey: 0x05AC, kIOHIDProductIDKey: 0x8104,
                                    kIOHIDPrimaryUsagePageKey: 0x0020, kIOHIDPrimaryUsageKey: 0x008A]
        IOHIDManagerSetDeviceMatching(m, match as CFDictionary)
        IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone))
        if let set = IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice>, let d = set.first {
            if IOHIDDeviceOpen(d, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess { device = d }
        }
        manager = m
    }

    var available: Bool { angle != nil }

    var angle: Double? {
        guard let device else { return nil }
        var report = [UInt8](repeating: 0, count: 8)
        var len = CFIndex(report.count)
        let r = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 1, &report, &len)
        guard r == kIOReturnSuccess, len >= 3 else { return nil }
        return Double(UInt16(report[2]) << 8 | UInt16(report[1]))
    }
}

// MARK: - Global hotkey (⌃⌥⌘L = lock now)

final class HotKey {
    static let shared = HotKey()
    private var ref: EventHotKeyRef?
    private var handlerInstalled = false

    func register() {
        unregister()
        guard SettingsStore.shared.s.hotkeyEnabled else { return }
        if !handlerInstalled {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async { LockService.lockNow() }
                return noErr
            }, 1, &spec, nil, nil)
            handlerInstalled = true
        }
        let id = EventHotKeyID(signature: OSType(0x464C554B), id: 1)
        RegisterEventHotKey(UInt32(kVK_ANSI_L), UInt32(cmdKey | optionKey | controlKey), id, GetApplicationEventTarget(), 0, &ref)
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }
}
