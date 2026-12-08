import Foundation
import AVFoundation
import AppKit

enum Wave { case sine, square, saw, triangle, noise }

struct Note {
    var freq: Double      // 0 = rest
    var dur: Double
    var wave: Wave = .square
    var vol: Double = 0.35
    var decay: Double = 0        // >0 = exponential decay (bell/pluck), per second
}

/// Tiny synthesizer so we can ship jingles, sirens and airhorns without bundled audio.
final class Synth {
    static let shared = Synth()
    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var filePlayer: AVAudioPlayer?
    private let sr = 44100.0
    private let speech = AVSpeechSynthesizer()

    private init() {}

    private func render(_ notes: [Note], stack: [[Note]] = []) -> AVAudioPCMBuffer? {
        let voices = [notes] + stack
        let total = voices.map { $0.reduce(0) { $0 + $1.dur } }.max() ?? 0
        let frames = AVAudioFrameCount(total * sr)
        guard frames > 0, let fmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1),
              let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: frames) else { return nil }
        buf.frameLength = frames
        let out = buf.floatChannelData![0]
        for i in 0..<Int(frames) { out[i] = 0 }
        for voice in voices {
            var start = 0
            for n in voice {
                let len = Int(n.dur * sr)
                if n.freq > 0 {
                    var phase = 0.0
                    for i in 0..<len where start + i < Int(frames) {
                        phase += n.freq / sr
                        let p = phase - floor(phase)
                        var s: Double
                        switch n.wave {
                        case .sine: s = sin(2 * .pi * p)
                        case .square: s = p < 0.5 ? 1 : -1
                        case .saw: s = 2 * p - 1
                        case .triangle: s = 4 * abs(p - 0.5) - 1
                        case .noise: s = Double.random(in: -1...1)
                        }
                        if n.wave == .sine && n.decay > 0 { s += 0.18 * sin(4 * .pi * p) + 0.06 * sin(6 * .pi * p) } // soft bell partials
                        let attack = min(1, Double(i) / (0.004 * sr))
                        let release = min(1, Double(len - i) / (0.03 * sr))
                        let env = n.decay > 0 ? exp(-Double(i) / sr * n.decay) : 1
                        out[start + i] += Float(s * n.vol * attack * release * env)
                    }
                }
                start += len
            }
        }
        for i in 0..<Int(frames) { out[i] = max(-1, min(1, out[i])) }
        return buf
    }

    func play(_ notes: [Note], stack: [[Note]] = [], volume: Double = 1) {
        guard let buf = render(notes, stack: stack) else { return }
        let p = AVAudioPlayerNode()
        engine.attach(p)
        engine.connect(p, to: engine.mainMixerNode, format: buf.format)
        if !engine.isRunning { try? engine.start() }
        p.volume = Float(volume)
        players.append(p)
        p.scheduleBuffer(buf) { [weak self, weak p] in
            DispatchQueue.main.async {
                guard let self, let p else { return }
                self.engine.detach(p)
                self.players.removeAll { $0 === p }
            }
        }
        p.play()
    }

    func stopAll() {
        for p in players { p.stop() }
        filePlayer?.stop()
        speech.stopSpeaking(at: .immediate)
    }

    func playFile(_ path: String, volume: Double) {
        guard let p = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: path)) else { return }
        p.volume = Float(volume)
        p.play()
        filePlayer = p
    }

    func say(_ text: String, rate: Float = 0.5, volume: Float = 1) {
        let u = AVSpeechUtterance(string: text)
        u.rate = rate
        u.volume = volume
        speech.speak(u)
    }

    // MARK: Presets

    private var ui: Double { SettingsStore.shared.s.uiSounds ? SettingsStore.shared.s.soundVolume : 0 }
    private func bell(_ midi: Int, _ dur: Double, vol: Double = 0.22, decay: Double = 7) -> Note {
        Note(freq: Music.hz(fromMidi: midi), dur: dur, wave: .sine, vol: vol, decay: decay)
    }
    private func rest(_ d: Double) -> Note { Note(freq: 0, dur: d) }

    /// Soft key tick (also fires a trackpad haptic).
    func click() {
        Haptics.tap()
        guard ui > 0 else { return }
        play([Note(freq: 2400, dur: 0.035, wave: .sine, vol: 0.07, decay: 90)], volume: ui)
    }
    /// One step of a chain passed.
    func success() {
        guard ui > 0 else { return }
        play([bell(88, 0.5, decay: 9)], stack: [[rest(0.07), bell(95, 0.6, vol: 0.18, decay: 8)]], volume: ui)
    }
    /// The final "you're in" chime.
    func unlockChime() {
        guard ui > 0 else { return }
        play([bell(84, 0.9, vol: 0.2, decay: 5)],
             stack: [[rest(0.06), bell(88, 0.9, vol: 0.18, decay: 5)], [rest(0.12), bell(91, 1.0, vol: 0.16, decay: 4.5)],
                     [rest(0.18), bell(96, 1.1, vol: 0.12, decay: 4)]], volume: ui)
    }
    func failure() {
        guard ui > 0 else { return }
        play([Note(freq: 196, dur: 0.18, wave: .sine, vol: 0.3, decay: 14), Note(freq: 147, dur: 0.3, wave: .sine, vol: 0.3, decay: 10)], volume: ui)
    }
    func tone(_ midi: Int, dur: Double = 0.6) {
        Haptics.tap()
        play([Note(freq: Music.hz(fromMidi: midi), dur: dur, wave: .sine, vol: 0.35, decay: 5)])
    }

    func entrance(_ m: EntranceMusic, volume: Double, customPath: String = "") {
        let n = { (midi: Int, d: Double, w: Wave) in Note(freq: Music.hz(fromMidi: midi), dur: d, wave: w, vol: 0.3) }
        let r = { (d: Double) in Note(freq: 0, dur: d) }
        switch m {
        case .none: return
        case .custom: playFile(customPath, volume: volume)
        case .fanfare:
            play([n(67, 0.15, .saw), n(67, 0.08, .saw), n(67, 0.08, .saw), n(72, 0.5, .saw), r(0.05), n(76, 0.2, .saw), n(79, 0.6, .saw)],
                 stack: [[n(48, 0.31, .square), n(55, 0.5, .square), r(0.05), n(60, 0.8, .square)]], volume: volume)
        case .retroChime:
            play([n(72, 0.12, .sine), n(76, 0.12, .sine), n(79, 0.12, .sine), n(84, 0.7, .sine)],
                 stack: [[n(60, 1.06, .triangle)], [r(0.36), n(67, 0.7, .triangle)]], volume: volume)
        case .wrestler:
            let riff: [Note] = [n(40, 0.15, .saw), n(40, 0.15, .saw), r(0.05), n(43, 0.2, .saw), n(45, 0.3, .saw), r(0.05), n(40, 0.15, .saw), n(46, 0.15, .saw), n(45, 0.5, .saw)]
            let drums: [Note] = (0..<12).map { i in Note(freq: i % 2 == 0 ? 60 : 0, dur: 0.15, wave: .noise, vol: 0.25) }
            play(riff, stack: [riff.map { var x = $0; x.freq *= 1.5; return x }, drums], volume: volume)
        case .arcade:
            play((0..<8).map { i in n(60 + [0, 4, 7, 12, 16, 19, 24, 28][i], 0.06, .square) } + [n(84, 0.4, .square)], volume: volume)
        case .startupBong:
            play([Note(freq: Music.hz(fromMidi: 42), dur: 2.0, wave: .sine, vol: 0.4)],
                 stack: [[Note(freq: Music.hz(fromMidi: 54), dur: 2.0, wave: .sine, vol: 0.3)],
                         [Note(freq: Music.hz(fromMidi: 61), dur: 2.0, wave: .triangle, vol: 0.2)],
                         [Note(freq: Music.hz(fromMidi: 66), dur: 2.0, wave: .sine, vol: 0.15)]], volume: volume)
        }
    }

    func siren(seconds: Double = 4) {
        var notes: [Note] = []
        var t = 0.0
        while t < seconds {
            for f in stride(from: 600.0, through: 1400, by: 50) { notes.append(Note(freq: f, dur: 0.02, wave: .saw, vol: 0.5)) }
            for f in stride(from: 1400.0, through: 600, by: -50) { notes.append(Note(freq: f, dur: 0.02, wave: .saw, vol: 0.5)) }
            t += 0.68
        }
        play(notes)
    }

    func airhorn() {
        let blast = [Note(freq: 466, dur: 0.35, wave: .saw, vol: 0.4), Note(freq: 0, dur: 0.06), Note(freq: 466, dur: 0.35, wave: .saw, vol: 0.4),
                     Note(freq: 0, dur: 0.06), Note(freq: 466, dur: 0.9, wave: .saw, vol: 0.4)]
        play(blast, stack: [blast.map { var x = $0; x.freq *= 1.26; return x }, blast.map { var x = $0; x.freq *= 1.5; return x }])
    }
}
