import Foundation
import AppKit
import CryptoKit
import SwiftUI

enum Paths {
    static let support: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("FluidUnlock", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static func sub(_ name: String) -> URL {
        let url = support.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

enum Log {
    private static let url = Paths.support.appendingPathComponent("debug.log")
    private static let queue = DispatchQueue(label: "fluidunlock.log")
    static func info(_ s: String) {
        NSLog("[FluidUnlock] %@", s)
        let line = "\(Date().formatted(.iso8601.time(includingFractionalSeconds: true))) \(s)\n"
        queue.async {
            if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path), (attrs[.size] as? Int ?? 0) > 2_000_000 {
                try? FileManager.default.removeItem(at: url)
            }
            if let h = try? FileHandle(forWritingTo: url) {
                h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close()
            } else {
                try? Data(line.utf8).write(to: url)
            }
        }
    }
}

/// Salted SHA-256 hashing for secrets (PINs, patterns, codes...). Plaintext never hits disk.
enum Secret {
    static func digest(_ value: String, scope: String) -> String {
        let salt = SettingsStore.shared.s.salt
        let d = SHA256.hash(data: Data("\(salt)|\(scope)|\(value)".utf8))
        return d.map { String(format: "%02x", $0) }.joined()
    }

    static func matches(_ value: String, scope: String, stored: String) -> Bool {
        guard !stored.isEmpty else { return false }
        return digest(value, scope: scope) == stored
    }
}

func onMain(_ block: @escaping () -> Void) {
    if Thread.isMainThread { block() } else { DispatchQueue.main.async(execute: block) }
}

func after(_ seconds: Double, _ block: @escaping () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: block)
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        let v = UInt64(s, radix: 16) ?? 0x5AC8FA
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }

    var hexString: String {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .systemBlue
        return String(format: "#%02X%02X%02X", Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }
}

/// Horizontal shake for wrong answers.
struct Shake: GeometryEffect {
    var amount: CGFloat = 10
    var shakes: CGFloat = 3
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: amount * sin(animatableData * .pi * shakes), y: 0))
    }
}

extension View {
    func shake(_ trigger: Int) -> some View {
        modifier(Shake(animatableData: CGFloat(trigger))).animation(.default, value: trigger)
    }
}

enum Shell {
    @discardableResult
    static func run(_ path: String, _ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return "" }
        p.waitUntilExit()
        return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    }

    static func runAsync(_ path: String, _ args: [String]) {
        DispatchQueue.global().async { _ = run(path, args) }
    }
}

/// Trackpad haptics. Uses the private MultitouchSupport actuator so feedback works on the lock screen and
/// without a finger resting on the trackpad; falls back to NSHapticFeedbackManager.
enum Haptics {
    private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
    private typealias GetID = @convention(c) (UnsafeRawPointer, UnsafeMutablePointer<UInt64>) -> Int32
    private typealias CreateActuator = @convention(c) (UInt64) -> Unmanaged<CFTypeRef>?
    private typealias Open = @convention(c) (CFTypeRef) -> Int32
    private typealias Actuate = @convention(c) (CFTypeRef, Int32, UInt32, Float, Float) -> Int32

    private static let lib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
    private static func fn<T>(_ n: String, _ t: T.Type) -> T? { lib.flatMap { dlsym($0, n) }.map { unsafeBitCast($0, to: t) } }
    private static let queue = DispatchQueue(label: "fluidunlock.haptics", qos: .userInteractive)

    private static let actuators: [CFTypeRef] = {
        guard let list = fn("MTDeviceCreateList", CreateList.self)?()?.takeRetainedValue(),
              let getID = fn("MTDeviceGetDeviceID", GetID.self),
              let create = fn("MTActuatorCreateFromDeviceID", CreateActuator.self),
              let open = fn("MTActuatorOpen", Open.self) else { return [] }
        var out: [CFTypeRef] = []
        for i in 0..<CFArrayGetCount(list) {
            guard let dev = CFArrayGetValueAtIndex(list, i) else { continue }
            var id: UInt64 = 0
            guard getID(dev, &id) == 0, let a = create(id)?.takeRetainedValue(), open(a) == 0 else { continue }
            out.append(a)
        }
        Log.info("Haptics: \(out.count) trackpad actuator(s)")
        return out
    }()

    private static func actuate(_ id: Int32) {
        let s = SettingsStore.shared.s
        guard s.haptics else { return }
        queue.async {
            if let act = fn("MTActuatorActuate", Actuate.self), !actuators.isEmpty {
                for a in actuators { _ = act(a, id, 0, 0, 0) }
            } else {
                DispatchQueue.main.async { NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now) }
            }
        }
    }

    /// Actuation IDs: 1 = weakest … 6 = strongest click.
    private static var base: Int32 { Int32([3, 4, 6][max(0, min(2, SettingsStore.shared.s.hapticStrength - 1))]) }

    static func tap() { actuate(max(1, base - 2)) }
    static func align() { actuate(max(1, base - 1)) }
    static func success() { actuate(base); queue.asyncAfter(deadline: .now() + 0.09) { actuate(base) } }
    static func failure() {
        actuate(6)
        queue.asyncAfter(deadline: .now() + 0.12) { actuate(6) }
        queue.asyncAfter(deadline: .now() + 0.24) { actuate(6) }
    }
    static func test() { success() }
}
