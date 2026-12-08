import SwiftUI
import AVFoundation
import Speech
import CoreLocation

enum PermissionKind: String, CaseIterable, Identifiable {
    case accessibility, inputMonitoring, camera, microphone, speech, location, bluetooth
    var id: String { rawValue }
    var title: String {
        switch self {
        case .accessibility: return "Accessibility (type your password into the lock screen)"
        case .inputMonitoring: return "Input Monitoring (type into unlock methods on the lock screen)"
        case .camera: return "Camera (vision unlocks, intruder mugshots)"
        case .microphone: return "Microphone (voice, claps, melodies)"
        case .speech: return "Speech Recognition (passphrase)"
        case .location: return "Location (geofence, Wi-Fi name)"
        case .bluetooth: return "Bluetooth (proximity unlock)"
        }
    }
    var symbol: String {
        switch self {
        case .accessibility: return "accessibility"
        case .inputMonitoring: return "keyboard"
        case .camera: return "camera"
        case .microphone: return "mic"
        case .speech: return "waveform"
        case .location: return "location"
        case .bluetooth: return "dot.radiowaves.left.and.right"
        }
    }

    var granted: Bool {
        switch self {
        case .accessibility: return LockService.accessibilityTrusted
        case .inputMonitoring: return HIDKeyboard.accessGranted
        case .camera: return CameraService.authorized
        case .microphone: return AudioInputService.authorized
        case .speech: return SFSpeechRecognizer.authorizationStatus() == .authorized
        case .location:
            let s = LocationService.shared.status
            return s == .authorizedAlways || s == .authorized
        case .bluetooth: return BLEScanner.shared.state == .poweredOn
        }
    }

    func request(_ done: @escaping () -> Void) {
        switch self {
        case .accessibility: LockService.promptAccessibility(); LockService.openPrivacy("Privacy_Accessibility"); done()
        case .inputMonitoring: HIDKeyboard.requestAccess(); LockService.openPrivacy("Privacy_ListenEvent"); after(1.5, done)
        case .camera: CameraService.requestAccess { _ in done() }
        case .microphone: AudioInputService.requestAccess { _ in done() }
        case .speech: SpeechListener.requestAccess { _ in done() }
        case .location: LocationService.shared.requestAccess(); after(1.5, done)
        case .bluetooth: BLEScanner.shared.start(); after(1.5, done)
        }
    }
}

struct PermissionRow: View {
    var kind: PermissionKind
    @State private var granted = false
    let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()
    var body: some View {
        HStack {
            Image(systemName: kind.symbol).frame(width: 22)
            Text(kind.title)
            Spacer()
            if granted {
                Label("Granted", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Button("Grant…") { kind.request { granted = kind.granted } }
            }
        }
        .onAppear { granted = kind.granted }
        .onReceive(timer) { _ in granted = kind.granted }
    }
}
