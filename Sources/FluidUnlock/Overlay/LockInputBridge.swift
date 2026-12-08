import AppKit
import Carbon
import CoreGraphics

/// While the Mac is locked, WindowServer routes input only to loginwindow, so our lock-screen card never
/// receives clicks or keys. This bridge taps the session event stream (needs Accessibility), and forwards
/// events that land on the card into its window, swallowing them so the lock screen doesn't also react.
///
/// Keyboard: keys go to the card only while it is "focused" (after you click it). Clicking anywhere else,
/// or pressing Esc, returns typing to the normal macOS password field.
final class LockInputBridge {
    static let shared = LockInputBridge()

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private(set) var keyboardFocused = false {
        didSet {
            guard keyboardFocused != oldValue else { return }
            onFocusChange?(keyboardFocused)
        }
    }
    /// Send keys to the card without a click first (used for methods you type into).
    func focusCard() { keyboardFocused = true }
    func unfocusCard() { keyboardFocused = false }
    var onFocusChange: ((Bool) -> Void)?
    private var dragTarget: NSWindow?
    private var logged = 0
    private var lastClick = (time: 0.0, pos: CGPoint.zero, count: 0)

    var windows: () -> [NSWindow] = { [] }

    var running: Bool { tap != nil }

    func start() {
        guard tap == nil else { return }
        logged = 0
        keyboardFocused = false
        let types: [CGEventType] = [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .rightMouseUp,
                                    .mouseMoved, .scrollWheel, .keyDown, .keyUp, .flagsChanged]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                        eventsOfInterest: mask, callback: { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<LockInputBridge>.fromOpaque(refcon).takeUnretainedValue()
            return me.handle(type, event)
        }, userInfo: refcon) else {
            Log.info("Input bridge: could not create event tap (Accessibility granted? \(LockService.accessibilityTrusted))")
            return
        }
        tap = t
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        Log.info("Input bridge started")
    }

    func stop() {
        if let t = tap { CGEvent.tapEnable(tap: t, enable: false) }
        if let s = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .commonModes) }
        tap = nil
        source = nil
        dragTarget = nil
        keyboardFocused = false
    }

    // MARK: - Event handling

    private func cocoaPoint(_ p: CGPoint) -> NSPoint {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        return NSPoint(x: p.x, y: primaryHeight - p.y)
    }

    private func window(at p: NSPoint) -> NSWindow? {
        windows().first { $0.alphaValue > 0.01 && !$0.ignoresMouseEvents && $0.frame.contains(p) }
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let t = tap { CGEvent.tapEnable(tap: t, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        guard UnlockEngine.shared.isLocked, OverlayController.shared.visible else { return Unmanaged.passUnretained(event) }
        if logged < 6 { logged += 1; Log.info("Input bridge saw \(type.rawValue) at \(event.location)") }

        switch type {
        case .keyDown, .keyUp, .flagsChanged:
            guard keyboardFocused, let w = windows().first(where: { $0.alphaValue > 0.01 }) else { return Unmanaged.passUnretained(event) }
            if type == .keyDown, event.getIntegerValueField(.keyboardEventKeycode) == 53 { // Esc
                DispatchQueue.main.async { self.keyboardFocused = false }
                return nil
            }
            guard let ns = NSEvent(cgEvent: event) else { return Unmanaged.passUnretained(event) }
            DispatchQueue.main.async { if !KeyRouter.shared.dispatch(ns) { w.sendEvent(ns) } }
            return nil

        default:
            let p = cocoaPoint(event.location)
            let target: NSWindow?
            if type == .leftMouseDragged || type == .leftMouseUp {
                target = dragTarget ?? window(at: p)
            } else {
                target = window(at: p)
            }
            if type == .leftMouseDown || type == .rightMouseDown {
                let inside = target != nil
                DispatchQueue.main.async { self.keyboardFocused = inside }
                dragTarget = target
            }
            guard let w = target else {
                if type == .leftMouseUp { dragTarget = nil }
                return Unmanaged.passUnretained(event)
            }
            forwardMouse(type, event, to: w, at: p)
            if type == .leftMouseUp { dragTarget = nil }
            return type == .mouseMoved ? Unmanaged.passUnretained(event) : nil
        }
    }

    private func forwardMouse(_ type: CGEventType, _ event: CGEvent, to w: NSWindow, at p: NSPoint) {
        let local = NSPoint(x: p.x - w.frame.minX, y: p.y - w.frame.minY)
        let nsType: NSEvent.EventType
        switch type {
        case .leftMouseDown: nsType = .leftMouseDown
        case .leftMouseUp: nsType = .leftMouseUp
        case .leftMouseDragged: nsType = .leftMouseDragged
        case .rightMouseDown: nsType = .rightMouseDown
        case .rightMouseUp: nsType = .rightMouseUp
        case .mouseMoved: nsType = .mouseMoved
        case .scrollWheel:
            if let ns = NSEvent(cgEvent: event) { DispatchQueue.main.async { w.sendEvent(ns) } }
            return
        default: return
        }
        var clicks = 1
        if type == .leftMouseDown {
            let now = ProcessInfo.processInfo.systemUptime
            if now - lastClick.time < NSEvent.doubleClickInterval, hypot(p.x - lastClick.pos.x, p.y - lastClick.pos.y) < 5 {
                clicks = lastClick.count + 1
            }
            lastClick = (now, CGPoint(x: p.x, y: p.y), clicks)
        } else if type == .leftMouseUp {
            clicks = lastClick.count
        }
        let flags = NSEvent.ModifierFlags(rawValue: UInt(event.flags.rawValue))
        guard let ns = NSEvent.mouseEvent(with: nsType, location: local, modifierFlags: flags,
                                          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber,
                                          context: nil, eventNumber: 0, clickCount: clicks,
                                          pressure: type == .leftMouseUp ? 0 : 1) else { return }
        DispatchQueue.main.async { w.sendEvent(ns) }
    }
}
