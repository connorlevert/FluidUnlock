import Foundation
import AppKit
import IOKit.hid
import Carbon

/// Reads the keyboard at the HID level. On the lock screen macOS turns on Secure Input, which hides
/// keystrokes from event taps; HID input (with the Input Monitoring permission) still arrives, so typed
/// unlock methods can work. Only delivers while the card has keyboard focus and Secure Input is on
/// (otherwise LockInputBridge's tap already handles keys).
final class HIDKeyboard {
    static let shared = HIDKeyboard()
    private var manager: IOHIDManager?
    private var mods: NSEvent.ModifierFlags = []
    private var loggedFirst = false

    static var accessGranted: Bool { IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted }
    static func requestAccess() { _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent) }

    func start() {
        guard manager == nil else { return }
        let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let match: [String: Any] = [kIOHIDDeviceUsagePageKey as String: kHIDPage_GenericDesktop,
                                    kIOHIDDeviceUsageKey as String: kHIDUsage_GD_Keyboard]
        IOHIDManagerSetDeviceMatching(m, match as CFDictionary)
        IOHIDManagerRegisterInputValueCallback(m, { ctx, _, _, value in
            guard let ctx else { return }
            Unmanaged<HIDKeyboard>.fromOpaque(ctx).takeUnretainedValue().handle(value)
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDManagerScheduleWithRunLoop(m, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        let r = IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone))
        manager = m
        Log.info("HID keyboard monitor open=\(r == kIOReturnSuccess) inputMonitoring=\(Self.accessGranted)")
    }

    private func handle(_ value: IOHIDValue) {
        let el = IOHIDValueGetElement(value)
        guard IOHIDElementGetUsagePage(el) == UInt32(kHIDPage_KeyboardOrKeypad) else { return }
        let usage = Int(IOHIDElementGetUsage(el))
        let down = IOHIDValueGetIntegerValue(value) != 0
        if let flag = Self.modifier[usage] { if down { mods.insert(flag) } else { mods.remove(flag) }; return }
        guard down, let code = Self.keyCode[usage] else { return }
        guard UnlockEngine.shared.isLocked, LockInputBridge.shared.keyboardFocused, IsSecureEventInputEnabled() else { return }
        if code == 53 { LockInputBridge.shared.unfocusCard(); return } // Esc
        let chars = Self.characters(code: code, mods: mods)
        guard let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods, timestamp: ProcessInfo.processInfo.systemUptime,
                                       windowNumber: 0, context: nil, characters: chars,
                                       charactersIgnoringModifiers: Self.characters(code: code, mods: []), isARepeat: false, keyCode: code) else { return }
        if !loggedFirst { loggedFirst = true; Log.info("HID keyboard delivering keys to the card") }
        KeyRouter.shared.dispatch(e)
    }

    /// Character for a virtual key code using the current keyboard layout.
    private static func characters(code: UInt16, mods: NSEvent.ModifierFlags) -> String {
        guard let src = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return "" }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var len = 0
        var buf = [UniChar](repeating: 0, count: 8)
        var m: UInt32 = 0
        if mods.contains(.shift) { m |= UInt32(shiftKey >> 8) }
        if mods.contains(.option) { m |= UInt32(optionKey >> 8) }
        if mods.contains(.capsLock) { m |= UInt32(alphaLock >> 8) }
        let status = data.withUnsafeBytes { raw -> OSStatus in
            let layout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress!
            return UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), m, UInt32(LMGetKbdType()),
                                  OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, buf.count, &len, &buf)
        }
        return status == noErr ? String(utf16CodeUnits: buf, count: len) : ""
    }

    private static let modifier: [Int: NSEvent.ModifierFlags] = [
        0xE0: .control, 0xE1: .shift, 0xE2: .option, 0xE3: .command,
        0xE4: .control, 0xE5: .shift, 0xE6: .option, 0xE7: .command, 0x39: .capsLock,
    ]

    /// HID keyboard usage → macOS virtual key code.
    private static let keyCode: [Int: UInt16] = [
        0x04: 0, 0x05: 11, 0x06: 8, 0x07: 2, 0x08: 14, 0x09: 3, 0x0A: 5, 0x0B: 4, 0x0C: 34, 0x0D: 38, 0x0E: 40, 0x0F: 37,
        0x10: 46, 0x11: 45, 0x12: 31, 0x13: 35, 0x14: 12, 0x15: 15, 0x16: 1, 0x17: 17, 0x18: 32, 0x19: 9, 0x1A: 13,
        0x1B: 7, 0x1C: 16, 0x1D: 6,
        0x1E: 18, 0x1F: 19, 0x20: 20, 0x21: 21, 0x22: 23, 0x23: 22, 0x24: 26, 0x25: 28, 0x26: 25, 0x27: 29,
        0x28: 36, 0x29: 53, 0x2A: 51, 0x2B: 48, 0x2C: 49, 0x2D: 27, 0x2E: 24, 0x2F: 33, 0x30: 30, 0x31: 42,
        0x33: 41, 0x34: 39, 0x35: 50, 0x36: 43, 0x37: 47, 0x38: 44, 0x64: 10,
        0x4F: 124, 0x50: 123, 0x51: 125, 0x52: 126, 0x4C: 117,
        0x58: 76, 0x59: 83, 0x5A: 84, 0x5B: 85, 0x5C: 86, 0x5D: 87, 0x5E: 88, 0x5F: 89, 0x60: 91, 0x61: 92, 0x62: 82,
        0x63: 65, 0x54: 75, 0x55: 67, 0x56: 78, 0x57: 69,
    ]
}
