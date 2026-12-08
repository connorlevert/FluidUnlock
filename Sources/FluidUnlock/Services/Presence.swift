import Foundation
import IOBluetooth
import CoreBluetooth
import CoreWLAN
import IOKit
import IOKit.usb
import Network
import SystemConfiguration

struct DiscoveredDevice: Identifiable, Hashable {
    var id: String
    var name: String
    var detail: String
}

// MARK: - BLE scanner (RSSI proximity)

final class BLEScanner: NSObject, ObservableObject, CBCentralManagerDelegate {
    static let shared = BLEScanner()
    private var central: CBCentralManager?
    @Published var seen: [String: (name: String, rssi: Double, last: Date)] = [:]
    @Published var state: CBManagerState = .unknown

    func start() {
        if central == nil { central = CBCentralManager(delegate: self, queue: nil) }
        else if central?.state == .poweredOn { scan() }
    }

    private func scan() {
        central?.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    func stop() { central?.stopScan() }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        state = central.state
        if central.state == .poweredOn { scan() }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let r = RSSI.doubleValue
        guard r < 0 else { return }
        let id = peripheral.identifier.uuidString
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? "Unnamed device"
        let prev = seen[id]?.rssi ?? r
        seen[id] = (name, prev * 0.7 + r * 0.3, Date())   // smoothed
    }

    func rssi(of id: String) -> Double? {
        guard let s = seen[id], Date().timeIntervalSince(s.last) < 8 else { return nil }
        return s.rssi
    }

    var list: [DiscoveredDevice] {
        seen.filter { Date().timeIntervalSince($0.value.last) < 15 }
            .sorted { $0.value.rssi > $1.value.rssi }
            .map { DiscoveredDevice(id: $0.key, name: $0.value.name, detail: "\(Int($0.value.rssi)) dBm") }
    }

    /// Rough distance estimate from RSSI (txPower ≈ -59 dBm at 1 m).
    static func meters(_ rssi: Double) -> Double { pow(10, (-59 - rssi) / 20) }
}

// MARK: - Device enumeration

enum DeviceCatalog {
    static func bluetoothDevices() -> [DiscoveredDevice] {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        return paired.map { DiscoveredDevice(id: $0.addressString ?? "", name: $0.name ?? "Unknown", detail: $0.isConnected() ? "Connected" : "Not connected") }
    }

    static func bluetoothConnected(_ address: String) -> Bool {
        guard let d = IOBluetoothDevice(addressString: address) else { return false }
        return d.isConnected()
    }

    static func usbDevices() -> [DiscoveredDevice] {
        var out: [DiscoveredDevice] = []
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostDevice"), &iter) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iter) }
        var svc = IOIteratorNext(iter)
        while svc != 0 {
            func prop(_ k: String) -> Any? { IORegistryEntryCreateCFProperty(svc, k as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() }
            let vid = prop("idVendor") as? Int ?? 0
            let pid = prop("idProduct") as? Int ?? 0
            let serial = prop("USB Serial Number") as? String ?? ""
            let name = (prop("USB Product Name") as? String) ?? (prop("kUSBProductString") as? String) ?? "USB device"
            let vendor = prop("USB Vendor Name") as? String ?? ""
            out.append(DiscoveredDevice(id: "\(vid):\(pid):\(serial)", name: name,
                                        detail: [vendor, String(format: "%04X:%04X", vid, pid), serial.isEmpty ? nil : "S/N \(serial)"].compactMap { $0 }.joined(separator: " · ")))
            IOObjectRelease(svc)
            svc = IOIteratorNext(iter)
        }
        return out
    }

    static func usbPresent(_ key: String) -> Bool { usbDevices().contains { $0.id == key } }

    static var currentSSID: String? { CWWiFiClient.shared().interface()?.ssid() }

    static func activeInterfaces() -> [DiscoveredDevice] {
        var out: [DiscoveredDevice] = []
        var ifap: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifap) == 0, let first = ifap else { return [] }
        defer { freeifaddrs(ifap) }
        var names = Set<String>()
        for p in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let flags = Int32(p.pointee.ifa_flags)
            let name = String(cString: p.pointee.ifa_name)
            if flags & IFF_UP != 0, flags & IFF_RUNNING != 0, flags & IFF_LOOPBACK == 0,
               p.pointee.ifa_addr?.pointee.sa_family == UInt8(AF_INET), name.hasPrefix("en") {
                names.insert(name)
            }
        }
        let displayNames = Dictionary(uniqueKeysWithValues: ((SCNetworkInterfaceCopyAll() as? [SCNetworkInterface]) ?? []).compactMap { i -> (String, String)? in
            guard let b = SCNetworkInterfaceGetBSDName(i) as String? else { return nil }
            return (b, (SCNetworkInterfaceGetLocalizedDisplayName(i) as String?) ?? b)
        })
        for n in names.sorted() { out.append(DiscoveredDevice(id: n, name: displayNames[n] ?? n, detail: n)) }
        return out
    }

    static func interfaceActive(_ bsd: String) -> Bool { activeInterfaces().contains { $0.id == bsd } }
}

// MARK: - Trigger manager

final class PresenceManager: ObservableObject {
    static let shared = PresenceManager()
    @Published var present: [UUID: Bool] = [:]
    private var timer: Timer?
    private var lockedAt = Date.distantPast

    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in self?.tick() }
        if SettingsStore.shared.s.triggers.contains(where: { $0.kind == .bleProximity && $0.enabled }) { BLEScanner.shared.start() }
        tick()
    }

    func noteLocked() { lockedAt = Date() }

    func isPresent(_ t: TriggerConfig) -> Bool {
        switch t.kind {
        case .bluetoothDevice: return DeviceCatalog.bluetoothConnected(t.target)
        case .bleProximity:
            guard let r = BLEScanner.shared.rssi(of: t.target) else { return false }
            return r >= Double(t.rssi)
        case .usbKey: return DeviceCatalog.usbPresent(t.target)
        case .wifi: return DeviceCatalog.currentSSID == t.target
        case .ethernet: return DeviceCatalog.interfaceActive(t.target)
        }
    }

    private func tick() {
        let triggers = SettingsStore.shared.s.triggers.filter(\.enabled)
        if triggers.contains(where: { $0.kind == .bleProximity }) { BLEScanner.shared.start() }
        let locked = UnlockEngine.shared.isLocked
        var relaxReasons: [String] = []
        for t in triggers {
            let now = isPresent(t)
            let was = present[t.id] ?? now
            present[t.id] = now
            if now && t.effect == .relax { relaxReasons.append(t.name) }
            if locked, now, !was, t.effect == .unlock, Date().timeIntervalSince(lockedAt) > 3 {
                UnlockEngine.shared.triggerUnlock(source: t.name)
            }
            if !locked, was, !now, t.lockOnLoss {
                Log.info("Lock-on-loss: \(t.name)")
                LockService.lockNow()
            }
        }
        UnlockEngine.shared.setRelaxed(relaxReasons.first)
    }
}

// MARK: - iPhone / iPad companion (tiny HTTP server for Shortcuts)

final class CompanionServer: ObservableObject {
    static let shared = CompanionServer()
    private var listener: NWListener?
    @Published var running = false
    @Published var lastEvent = ""
    private var badAttempts: [Date] = []

    var hostName: String {
        (SCDynamicStoreCopyLocalHostName(nil) as String?).map { "\($0).local" } ?? ProcessInfo.processInfo.hostName
    }

    var baseURL: String { "http://\(hostName):\(SettingsStore.shared.s.companionPort)" }
    var unlockURL: String { "\(baseURL)/unlock?token=\(Keychain.companionToken)" }
    var lockURL: String { "\(baseURL)/lock?token=\(Keychain.companionToken)" }

    func restart() {
        listener?.cancel()
        listener = nil
        running = false
        let s = SettingsStore.shared.s
        guard s.companionEnabled, let port = NWEndpoint.Port(rawValue: UInt16(s.companionPort)) else { return }
        do {
            let l = try NWListener(using: .tcp, on: port)
            l.service = NWListener.Service(name: "FluidUnlock", type: "_fluidunlock._tcp")
            l.newConnectionHandler = { [weak self] c in self?.handle(c) }
            l.stateUpdateHandler = { [weak self] st in
                onMain { if case .ready = st { self?.running = true } else if case .failed = st { self?.running = false } }
            }
            l.start(queue: .main)
            listener = l
        } catch {
            Log.info("Companion server failed: \(error)")
        }
    }

    private func handle(_ c: NWConnection) {
        c.start(queue: .main)
        c.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
            guard let self, let data, let req = String(data: data, encoding: .utf8) else { c.cancel(); return }
            let line = req.split(separator: "\r\n").first.map(String.init) ?? ""
            let parts = line.split(separator: " ")
            let path = parts.count > 1 ? String(parts[1]) : "/"
            let (code, body) = self.route(path, headers: req)
            let resp = "HTTP/1.1 \(code)\r\nContent-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
            c.send(content: resp.data(using: .utf8), completion: .contentProcessed { _ in c.cancel() })
        }
    }

    private func route(_ path: String, headers: String) -> (String, String) {
        let comps = URLComponents(string: path)
        var token = comps?.queryItems?.first { $0.name == "token" }?.value ?? ""
        if token.isEmpty, let h = headers.split(separator: "\r\n").first(where: { $0.lowercased().hasPrefix("x-fluidunlock-token:") }) {
            token = h.split(separator: ":", maxSplits: 1).last.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        }
        badAttempts.removeAll { Date().timeIntervalSince($0) > 300 }
        if badAttempts.count >= 10 { return ("429 Too Many Requests", "{\"error\":\"rate limited\"}") }
        guard token == Keychain.companionToken else {
            badAttempts.append(Date())
            return ("401 Unauthorized", "{\"error\":\"bad token\"}")
        }
        let locked = UnlockEngine.shared.isLocked
        switch comps?.path ?? "/" {
        case "/unlock":
            lastEvent = "Unlock requested \(Date().formatted(date: .omitted, time: .standard))"
            guard locked else { return ("200 OK", "{\"ok\":true,\"locked\":false}") }
            switch SettingsStore.shared.s.companionEffect {
            case .unlock: UnlockEngine.shared.triggerUnlock(source: "iPhone Companion")
            case .relax: UnlockEngine.shared.setRelaxed("iPhone Companion", sticky: true)
            case .none: break
            }
            return ("200 OK", "{\"ok\":true}")
        case "/lock":
            lastEvent = "Lock requested \(Date().formatted(date: .omitted, time: .standard))"
            LockService.lockNow()
            return ("200 OK", "{\"ok\":true}")
        case "/status":
            return ("200 OK", "{\"locked\":\(locked),\"unlocksToday\":\(StatsStore.shared.unlocksToday)}")
        default:
            return ("404 Not Found", "{\"error\":\"unknown\"}")
        }
    }
}
