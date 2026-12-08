import SwiftUI
import AVFoundation

// MARK: - Shared audio models (also used for enrolment)

final class LevelModel: AudioModel {
    @Published var db: Float = -100
    @Published var pitch: Float?
    override func process(_ buf: AVAudioPCMBuffer, _ f: AudioFeatures) {
        onMain { self.db = f.db; self.pitch = f.pitch }
    }
    var level: Double { Double(max(0, min(1, (db + 70) / 70))) }
}

/// Detects claps/snaps (sharp onsets) and reports the rhythm after a pause.
final class ClapModel: AudioModel {
    @Published var count = 0
    @Published var db: Float = -100
    var onPattern: (([Double]) -> Void)?
    private var onsets: [Date] = []
    private var prevDB: Float = -100
    private var lastOnset = Date.distantPast

    override func process(_ buf: AVAudioPCMBuffer, _ f: AudioFeatures) {
        let now = f.time
        if f.db > -32, f.db - prevDB > 12, now.timeIntervalSince(lastOnset) > 0.12 {
            onsets.append(now)
            lastOnset = now
            onMain { self.count = self.onsets.count }
        }
        prevDB = f.db
        if !onsets.isEmpty, now.timeIntervalSince(lastOnset) > 1.6 {
            let o = onsets
            onsets = []
            let intervals = zip(o, o.dropFirst()).map { $1.timeIntervalSince($0) }
            onMain { self.count = 0; if intervals.count >= 1 { self.onPattern?(intervals) } }
        }
        onMain { self.db = f.db }
    }

    static func encode(_ intervals: [Double]) -> String {
        let total = intervals.reduce(0, +)
        return intervals.map { String(format: "%.3f", $0 / total) }.joined(separator: ",")
    }

    static func matches(_ intervals: [Double], template: String, tolerance: Double = 0.1) -> Bool {
        let t = template.split(separator: ",").compactMap { Double($0) }
        let total = intervals.reduce(0, +)
        guard t.count == intervals.count, total > 0 else { return false }
        return zip(intervals.map { $0 / total }, t).allSatisfy { abs($0 - $1) < tolerance }
    }
}

/// Segments whistling/humming into notes.
final class MelodyModel: AudioModel {
    @Published var notes: [Int] = []
    @Published var currentNote: Int?
    var onMelody: (([Int]) -> Void)?
    private var candidate: Float?
    private var candidateSince = Date()
    private var lastVoiced = Date()
    private var emitted: Int?

    override func process(_ buf: AVAudioPCMBuffer, _ f: AudioFeatures) {
        let now = f.time
        if let p = f.pitch, p > 80, p < 3000 {
            let m = Music.midi(fromHz: p)
            lastVoiced = now
            if let c = candidate, abs(c - m) < 0.7 {
                candidate = c * 0.8 + m * 0.2
                if now.timeIntervalSince(candidateSince) > 0.12 {
                    let n = Int(candidate!.rounded())
                    if n != emitted { emitted = n; onMain { self.notes.append(n); self.currentNote = n } }
                }
            } else {
                candidate = m
                candidateSince = now
            }
        } else if now.timeIntervalSince(lastVoiced) > 0.25 {
            emitted = nil
            candidate = nil
            onMain { self.currentNote = nil }
        }
        if now.timeIntervalSince(lastVoiced) > 1.3 {
            onMain {
                if self.notes.count >= 2 { let n = self.notes; self.notes = []; self.onMelody?(n) }
                else if !self.notes.isEmpty && now.timeIntervalSince(self.lastVoiced) > 2.5 { self.notes = [] }
            }
        }
    }

    static func intervals(_ notes: [Int]) -> [Int] { zip(notes, notes.dropFirst()).map { $1 - $0 } }
    static func encode(_ notes: [Int]) -> String { intervals(notes).map(String.init).joined(separator: ",") }
    static func matches(_ notes: [Int], template: String) -> Bool {
        let t = template.split(separator: ",").compactMap { Int($0) }
        let i = intervals(notes)
        guard t.count == i.count, !t.isEmpty else { return false }
        return zip(i, t).allSatisfy { abs($0 - $1) <= 1 }
    }
}

// MARK: - Passphrase

struct PassphraseMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @StateObject private var speech = SpeechListener()
    @StateObject private var level = LevelModel()
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "mic.fill").font(.system(size: 40)).scaleEffect(1 + level.level * 0.5).animation(.easeOut(duration: 0.1), value: level.level)
            Text("Say your secret phrase").font(.headline)
            Text(speech.error ?? (ctx.store.s.showHints ? speech.transcript : String(repeating: "•", count: min(30, speech.transcript.count))))
                .font(.caption).opacity(0.7).lineLimit(2)
        }
        .onAppear {
            let n = ctx.store.pInt(.passphrase, "wordCount", 2)
            speech.onText = { t in
                let w = SpeechListener.normalize(t)
                guard w.count >= n else { return }
                for i in 0...(w.count - n) where ctx.store.checkSecret(.passphrase, "secret", w[i..<(i + n)].joined(separator: " ")) {
                    ctx.succeed(); return
                }
            }
            speech.start()
            level.start()
        }
        .onDisappear { speech.stop(); level.stop() }
    }
}

// MARK: - Clap rhythm

struct ClapMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @StateObject private var model = ClapModel()
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "hands.clap.fill").font(.system(size: 44))
            Text("Clap or snap your secret rhythm").font(.headline)
            HStack { ForEach(0..<max(model.count, 1), id: \.self) { i in Circle().fill(i < model.count ? Color.yellow : .white.opacity(0.2)).frame(width: 14) } }
            LevelMeter(level: Double((model.db + 70) / 70)).frame(width: 200)
        }
        .onAppear {
            model.onPattern = { iv in
                let tol = ctx.store.pDouble(.clapPattern, "tolerance", 0.1)
                if ClapModel.matches(iv, template: ctx.store.p(.clapPattern, "template"), tolerance: tol) { ctx.succeed() }
                else { ctx.fail("Wrong rhythm (\(iv.count + 1) claps)") }
            }
            model.start()
        }
        .onDisappear { model.stop() }
    }
}

// MARK: - Whistle / hum melody

struct MelodyMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @StateObject private var model = MelodyModel()
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "music.note").font(.system(size: 44))
            Text("Whistle or hum your melody").font(.headline)
            Text(model.currentNote.map { Music.name($0) } ?? "…").font(.title.monospaced())
            HStack { ForEach(Array(model.notes.enumerated()), id: \.offset) { _, _ in Image(systemName: "music.note") } }
        }
        .onAppear {
            model.onMelody = { notes in
                if MelodyModel.matches(notes, template: ctx.store.p(.melody, "template")) { ctx.succeed() }
                else { ctx.fail("Not quite the tune") }
            }
            model.start()
        }
        .onDisappear { model.stop() }
    }
}

// MARK: - Scream

struct ScreamMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @StateObject private var model = LevelModel()
    @State private var held = 0.0
    let timer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()
    var body: some View {
        let threshold = Float(ctx.store.pDouble(.scream, "threshold", -12))
        VStack(spacing: 10) {
            Text("SCREAM!").font(.system(size: 44, weight: .black))
                .scaleEffect(1 + model.level * 0.6).foregroundStyle(model.db > threshold ? .red : .white)
            LevelMeter(level: model.level, threshold: Double((threshold + 70) / 70)).frame(width: 260)
            Text(String(format: "%.0f dBFS (≈ %.0f dB SPL)", model.db, model.db + 100)).font(.caption.monospacedDigit()).opacity(0.7)
            ProgressBar(value: min(1, held / 0.6)).frame(width: 200)
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
        .onReceive(timer) { _ in
            held = model.db > threshold ? held + 0.05 : max(0, held - 0.1)
            if held >= 0.6 { ctx.succeed() }
        }
    }
}

// MARK: - Instrument (MIDI chord or acoustic note)

struct InstrumentMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @ObservedObject private var midi = MIDIListener.shared
    @StateObject private var level = LevelModel()
    @State private var held = 0
    let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    var body: some View {
        let mode = ctx.store.p(.instrument, "mode", "midi")
        VStack(spacing: 10) {
            Image(systemName: mode == "midi" ? "pianokeys" : "guitars.fill").font(.system(size: 44))
            if mode == "midi" {
                Text("Play your chord on the MIDI keyboard").font(.headline)
                Text(midi.sources.isEmpty ? "No MIDI devices connected" : midi.held.sorted().map(Music.name).joined(separator: " ")).font(.caption.monospaced())
            } else {
                Text("Play your secret note").font(.headline)
                Text(level.pitch.map { Music.name(Int(Music.midi(fromHz: $0).rounded())) } ?? "…").font(.title.monospaced())
            }
        }
        .onAppear { if mode == "midi" { midi.start() } else { level.start() } }
        .onDisappear { level.stop() }
        .onChange(of: midi.held) { _, h in
            guard mode == "midi", h.count >= 2 else { return }
            let exact = ctx.store.pBool(.instrument, "exact", false)
            let key = exact ? h.sorted().map(String.init).joined(separator: ",") : Set(h.map { $0 % 12 }).sorted().map(String.init).joined(separator: ",")
            if key == ctx.store.p(.instrument, "template") { ctx.succeed() }
        }
        .onReceive(timer) { _ in
            guard mode != "midi", let p = level.pitch, let target = Int(ctx.store.p(.instrument, "template")) else { held = 0; return }
            held = abs(Music.midi(fromHz: p) - Float(target)) < 0.5 ? held + 1 : 0
            if held >= 5 { ctx.succeed() }
        }
    }
}
