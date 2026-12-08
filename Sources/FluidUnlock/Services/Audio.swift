import Foundation
import AVFoundation
import Accelerate
import Speech
import CoreMIDI

struct AudioFeatures {
    var db: Float          // dBFS, ~ -100...0
    var pitch: Float?      // Hz
    var time: Date
}

/// Shared microphone engine: level, pitch and raw buffers for subscribers.
final class AudioInputService {
    static let shared = AudioInputService()
    private let engine = AVAudioEngine()
    private var subscribers: [UUID: (AVAudioPCMBuffer, AudioFeatures) -> Void] = [:]
    private let lock = NSLock()
    private var running = false
    private(set) var format: AVAudioFormat?

    static var authorized: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }
    static func requestAccess(_ done: @escaping (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .audio) { ok in onMain { done(ok) } }
    }

    @discardableResult
    func subscribe(_ h: @escaping (AVAudioPCMBuffer, AudioFeatures) -> Void) -> UUID {
        let id = UUID()
        lock.lock(); subscribers[id] = h; lock.unlock()
        startIfNeeded()
        return id
    }

    func unsubscribe(_ id: UUID) {
        lock.lock(); subscribers[id] = nil; let empty = subscribers.isEmpty; lock.unlock()
        if empty { after(0.3) { self.stopIfIdle() } }
    }

    private func startIfNeeded() {
        guard !running else { return }
        let input = engine.inputNode
        let fmt = input.outputFormat(forBus: 0)
        guard fmt.sampleRate > 0 else { Log.info("No audio input available"); return }
        format = fmt
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 2048, format: fmt) { [weak self] buf, _ in self?.handle(buf) }
        do { try engine.start(); running = true } catch { Log.info("Audio engine failed: \(error)") }
    }

    private func stopIfIdle() {
        lock.lock(); let empty = subscribers.isEmpty; lock.unlock()
        guard empty, running else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        running = false
    }

    private func handle(_ buf: AVAudioPCMBuffer) {
        guard let ch = buf.floatChannelData?[0] else { return }
        let n = Int(buf.frameLength)
        var rms: Float = 0
        vDSP_rmsqv(ch, 1, &rms, vDSP_Length(n))
        let db = 20 * log10(max(rms, 1e-6))
        let pitch = db > -50 ? Self.detectPitch(ch, n, Float(buf.format.sampleRate)) : nil
        let f = AudioFeatures(db: db, pitch: pitch, time: Date())
        lock.lock(); let subs = Array(subscribers.values); lock.unlock()
        for s in subs { s(buf, f) }
    }

    /// Normalised autocorrelation pitch detector (fine for whistles, humming, single notes).
    static func detectPitch(_ x: UnsafePointer<Float>, _ n: Int, _ sr: Float) -> Float? {
        let minLag = Int(sr / 2000), maxLag = min(n / 2, Int(sr / 70))
        guard maxLag > minLag + 2 else { return nil }
        var energy: Float = 0
        vDSP_svesq(x, 1, &energy, vDSP_Length(n))
        guard energy > 0 else { return nil }
        var best: Float = 0, bestLag = 0
        var corr = [Float](repeating: 0, count: maxLag + 2)
        for lag in minLag...maxLag + 1 {
            var c: Float = 0
            vDSP_dotpr(x, 1, x + lag, 1, &c, vDSP_Length(n - lag))
            corr[lag] = c / energy
        }
        for lag in (minLag + 1)...maxLag where corr[lag] > corr[lag - 1] && corr[lag] >= corr[lag + 1] {
            if corr[lag] > best { best = corr[lag]; bestLag = lag }
            if best > 0.85 { break }
        }
        guard best > 0.6, bestLag > 0 else { return nil }
        // parabolic interpolation
        let a = corr[bestLag - 1], b = corr[bestLag], c = corr[bestLag + 1]
        let denom = a - 2 * b + c
        let shift = denom != 0 ? 0.5 * (a - c) / denom : 0
        return sr / (Float(bestLag) + shift)
    }

    /// Records the mic to a file for `seconds` (used by the intruder system).
    func record(seconds: Double, to url: URL, done: @escaping (Bool) -> Void) {
        var file: AVAudioFile?
        var token: UUID?
        let end = Date().addingTimeInterval(seconds)
        token = subscribe { [weak self] buf, _ in
            if file == nil { file = try? AVAudioFile(forWriting: url, settings: buf.format.settings) }
            try? file?.write(from: buf)
            if Date() > end, let t = token {
                token = nil
                self?.unsubscribe(t)
                file = nil
                onMain { done(true) }
            }
        }
    }
}

/// Base class for mic-driven challenge models.
class AudioModel: ObservableObject {
    private var token: UUID?
    func start() {
        guard token == nil else { return }
        token = AudioInputService.shared.subscribe { [weak self] b, f in self?.process(b, f) }
    }
    func stop() {
        if let t = token { AudioInputService.shared.unsubscribe(t) }
        token = nil
    }
    func process(_ buf: AVAudioPCMBuffer, _ f: AudioFeatures) {}
    deinit { stop() }
}

enum Music {
    static let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    static func midi(fromHz f: Float) -> Float { 69 + 12 * log2(f / 440) }
    static func hz(fromMidi m: Int) -> Double { 440 * pow(2, Double(m - 69) / 12) }
    static func name(_ midi: Int) -> String { "\(noteNames[((midi % 12) + 12) % 12])\(midi / 12 - 1)" }
}

// MARK: - Speech

final class SpeechListener: ObservableObject {
    @Published var transcript = ""
    @Published var error: String?
    private var recognizer = SFSpeechRecognizer()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var token: UUID?
    var onText: ((String) -> Void)?

    static func requestAccess(_ done: @escaping (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { s in onMain { done(s == .authorized) } }
    }

    func start() {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            error = "Speech recognition not authorised (enable in Settings → Audio)."
            return
        }
        guard let recognizer, recognizer.isAvailable else { error = "Speech recogniser unavailable"; return }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }
        request = req
        task = recognizer.recognitionTask(with: req) { [weak self] res, err in
            guard let self else { return }
            if let res {
                let t = res.bestTranscription.formattedString
                onMain { self.transcript = t; self.onText?(t) }
            }
            if err != nil || (res?.isFinal ?? false) {
                onMain { self.restart() }
            }
        }
        token = AudioInputService.shared.subscribe { [weak self] buf, _ in self?.request?.append(buf) }
    }

    private func restart() {
        stop()
        after(0.2) { self.start() }
    }

    func stop() {
        if let t = token { AudioInputService.shared.unsubscribe(t) }
        token = nil
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
    }

    static func normalize(_ s: String) -> [String] {
        s.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }
}

// MARK: - MIDI

final class MIDIListener: ObservableObject {
    static let shared = MIDIListener()
    @Published var held: Set<Int> = []
    @Published var sources: [String] = []
    private var client = MIDIClientRef()
    private var port = MIDIPortRef()
    private var started = false

    func start() {
        guard !started else { return }
        started = true
        MIDIClientCreateWithBlock("FluidUnlock" as CFString, &client) { [weak self] _ in self?.connectAll() }
        MIDIInputPortCreateWithBlock(client, "in" as CFString, &port) { [weak self] list, _ in
            self?.handle(list)
        }
        connectAll()
    }

    private func connectAll() {
        var names: [String] = []
        for i in 0..<MIDIGetNumberOfSources() {
            let src = MIDIGetSource(i)
            MIDIPortConnectSource(port, src, nil)
            var name: Unmanaged<CFString>?
            MIDIObjectGetStringProperty(src, kMIDIPropertyDisplayName, &name)
            names.append((name?.takeRetainedValue() as String?) ?? "MIDI source")
        }
        onMain { self.sources = names }
    }

    private func handle(_ list: UnsafePointer<MIDIPacketList>) {
        var notesOn: [Int] = [], notesOff: [Int] = []
        for packet in list.unsafeSequence() {
            let len = Int(packet.pointee.length)
            let bytes: [UInt8] = withUnsafeBytes(of: packet.pointee.data) { Array($0.prefix(len)) }
            var i = 0
            while i < bytes.count {
                let status = bytes[i] & 0xF0
                if (status == 0x90 || status == 0x80) && i + 2 < bytes.count {
                    let note = Int(bytes[i + 1]), vel = bytes[i + 2]
                    if status == 0x90 && vel > 0 { notesOn.append(note) } else { notesOff.append(note) }
                    i += 3
                } else {
                    i += 1
                }
            }
        }
        onMain {
            for n in notesOn { self.held.insert(n) }
            for n in notesOff { self.held.remove(n) }
        }
    }
}
