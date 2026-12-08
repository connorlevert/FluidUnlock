import SwiftUI
import Vision

/// Settings + enrolment UI for each method.
struct MethodConfigView: View {
    var method: MethodID
    @EnvironmentObject var store: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: method.symbol).font(.title).frame(width: 40)
                VStack(alignment: .leading) {
                    Text(method.title).font(.title2.bold())
                    Text(method.blurb).foregroundStyle(.secondary)
                }
                Spacer()
                StrengthBadge(strength: method.strength)
            }
            if method.needsCamera { PermissionRow(kind: .camera) }
            if method.needsMic { PermissionRow(kind: .microphone) }
            if method == .passphrase { PermissionRow(kind: .speech) }
            Divider()
            config
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(minWidth: 560, minHeight: 420, alignment: .topLeading)
    }

    @ViewBuilder
    private var config: some View {
        let m = method
        switch m {
        case .pin:
            SkinPicker(method: m)
            Text("Current PIN length: \(store.pInt(m, "length", 4)) digit\(store.pInt(m, "length", 4) == 1 ? "" : "s") — any length from 1 to 1000.")
                .foregroundStyle(.secondary)
            Toggle("Require pressing OK to unlock (otherwise it unlocks on the last digit)", isOn: store.bool(m, "requireOK", false))
            Toggle("Scramble keypad every time", isOn: store.bool(m, "scramble", false))
            SecretSetter(method: m, numeric: true, label: "PIN", lengthKey: "length", maxLength: 1000)
        case .password:
            SecretSetter(method: m, numeric: false, label: "FluidUnlock password")
        case .pattern:
            SkinPicker(method: m)
            NumberControl(label: "Grid size (n×n)", value: store.int(m, "size", 3), range: 1...50)
            PatternRecorder()
        case .emojiPassword:
            NumberControl(label: "Length", value: store.int(m, "length", 4), range: 1...100)
            Toggle("Shuffle the emoji board", isOn: store.bool(m, "shuffle", true))
            EmojiRecorder()
        case .pianoMelody:
            NumberControl(label: "Notes", value: store.int(m, "length", 5), range: 1...100)
            PianoRecorder()
        case .safeDial:
            SafeRecorder()
        case .rotaryDial:
            SkinPicker(method: m)
            NumberControl(label: "Digits", value: store.int(m, "length", 4), range: 1...100)
            SecretSetter(method: m, numeric: true, label: "Phone number", lengthKey: "length")
        case .simonSays:
            NumberControl(label: "Sequence length", value: store.int(m, "length", 5), range: 1...100)
        case .holdToUnlock:
            SkinPicker(method: m)
            NumberControl(label: "Hold for (seconds)",
                          value: Binding(get: { max(1, Int(store.pDouble(m, "seconds", 3).rounded())) }, set: { store.setP(m, "seconds", String(Double($0))) }),
                          range: 1...10000)
        case .slideToUnlock:
            SkinPicker(method: m)
            Text("Tip: use as the relaxed method for trusted networks/devices.").foregroundStyle(.secondary)
        case .chargerRhythm:
            Picker("Mode", selection: store.str(m, "mode", "rhythm")) {
                Text("Plug rhythm").tag("rhythm"); Text("Charging above a battery level").tag("state")
            }.frame(width: 340)
            if store.p(m, "mode", "rhythm") == "state" {
                NumberControl(label: "Battery at least (%)", value: store.int(m, "level", 50), range: 0...100)
            } else {
                TextField("Rhythm (. = quick plug, - = leave plugged 2 s), e.g. ..-", text: store.str(m, "template", "..-")).textFieldStyle(.roundedBorder).frame(width: 340)
                Text("Unplug, then plug and unplug in your rhythm. Stay unplugged 3 seconds to submit. Works with MagSafe and USB-C.").font(.caption).foregroundStyle(.secondary)
            }
        case .wordle:
            Text("\(WordBank.answers.count) built-in answers. Guesses are checked against the macOS dictionary.").foregroundStyle(.secondary)
        case .usbKey:
            SkinPicker(method: m)
            if store.p(m, "skin", "default") != "none" {
                LabeledSlider(label: "Animation length", value: store.dbl(m, "animLength", 1.5), range: 0.3...30, format: "%.1fs")
            }
            NumberControl(label: "Delay if already plugged in (s)", value: store.int(m, "delay", 2), range: 0...60)
            USBKeyPicker()
        case .pressAnyKey:
            SkinPicker(method: m)
            Text("Tip: use as the relaxed method for trusted networks/devices.").foregroundStyle(.secondary)
        case .face: FaceEnrollment()
        case .expression:
            SequenceBuilder(title: "Expression sequence", options: Expression.allCases.filter { $0 != .neutral }.map { ($0.rawValue, $0.title) }, value: store.str(m, "template", "smile,eyebrows"))
                .onAppear {
                    // Older sequences could include Neutral; it's no longer an input, so drop it.
                    let t = store.p(m, "template")
                    let cleaned = t.split(separator: ",").filter { $0 != "neutral" }.joined(separator: ",")
                    if cleaned != t { store.setP(m, "template", cleaned) }
                }
            Toggle("Also require a face match (enrol under Face Recognition)", isOn: store.bool(m, "requireFace", false))
            Text("Calibrates on your neutral face for the first second, so relax when it starts. Relax back to neutral between expressions — that's how it knows the next one has started.").font(.caption).foregroundStyle(.secondary)
        case .handGesture:
            SequenceBuilder(title: "Hand-sign sequence", options: HandSign.allCases.map { ($0.rawValue, $0.title) }, value: store.str(m, "template"))
            Text("The hand you use (left/right) is passed to After Unlock → Profiles.").font(.caption).foregroundStyle(.secondary)
            LiveHandPreview()
        case .qrCode: QREnrollment()
        case .objectKey: ObjectEnrollment()
        case .colorSequence:
            SequenceBuilder(title: "Colour sequence", options: NamedColor.allCases.map { ($0.rawValue, $0.rawValue.capitalized) }, value: store.str(m, "template", "red,green,blue"))
        case .lightBlink:
            TextField("Blink code (. = short, - = long), e.g. ..-", text: store.str(m, "template", "..-")).textFieldStyle(.roundedBorder).frame(width: 320)
        case .winkCode:
            SequenceBuilder(title: "Wink sequence", options: WinkToken.allCases.map { ($0.rawValue, $0.title) }, value: store.str(m, "template", "left,double,right"))
            Toggle("Swap left and right (if your winks read the wrong way round)", isOn: store.bool(m, "swap", false))
            Text("Look at the camera with your eyes open for the first second while it calibrates. Normal single blinks are ignored.").font(.caption).foregroundStyle(.secondary)
            WinkLivePreview()
        case .coverCode:
            TextField("Shadow code (. = quick cover, - = hold ¾ s), e.g. .-.", text: store.str(m, "template", ".-.")).textFieldStyle(.roundedBorder).frame(width: 320)
            Text("Cover the camera with your hand or finger. Pause 2 seconds to submit. (Apple silicon Macs don't let apps read the ambient light sensor, so this uses the camera.)").font(.caption).foregroundStyle(.secondary)
        case .hydration:
            Text("Uses Vision image classification to spot a cup/glass/bottle. For fun, not security.").foregroundStyle(.secondary)
        case .exercise:
            Picker("Exercise", selection: store.str(m, "kind", "squats")) {
                Text("Squats").tag("squats"); Text("Push-ups").tag("pushups"); Text("Jumping jacks").tag("jacks")
            }.frame(width: 300)
            NumberControl(label: "Reps", value: store.int(m, "count", 10), range: 1...100)
        case .rockPaperScissors:
            Text("Best of three: ✊ rock, 🖐️ paper, ✌️ scissors.").foregroundStyle(.secondary)
        case .passphrase: PassphraseSetter()
        case .clapPattern: ClapRecorder()
        case .melody: MelodyRecorder()
        case .scream:
            LabeledSlider(label: "Threshold", value: store.dbl(m, "threshold", -12), range: -40...(-2), format: "%.0f dBFS")
            LiveMeter()
        case .instrument: InstrumentRecorder()
        case .touchID:
            Text("Uses LocalAuthentication. The system lock screen supports Touch ID natively too.").foregroundStyle(.secondary)
        case .morse:
            LabeledSlider(label: "Dot length", value: store.dbl(m, "unit", 0.22), range: 0.1...0.5, format: "%.2fs")
            SecretSetter(method: m, numeric: false, label: "Secret word (letters/digits)", transform: { $0.uppercased().filter { $0.isLetter || $0.isNumber } })
        case .konami:
            Text("↑ ↑ ↓ ↓ ← → ← → B A on the on-screen pad.").foregroundStyle(.secondary)
        case .doodle: DoodleRecorder()
        case .forcePressure: PressureRecorder()
        case .lidAngle: LidRecorder()
        case .brightnessVolume: BrightVolRecorder()
        case .keyboardSmash:
            NumberControl(label: "Clicks", value: store.int(m, "count", 30), range: 1...100)
            LabeledSlider(label: "Within", value: store.dbl(m, "seconds", 3), range: 1...100, format: "%.1fs")
        case .pong: NumberControl(label: "Points to win", value: store.int(m, "target", 3), range: 1...100)
        case .flappy: NumberControl(label: "Pipes to pass", value: store.int(m, "target", 5), range: 1...100)
        case .snake: NumberControl(label: "Apples", value: store.int(m, "target", 5), range: 1...100)
        case .whackAMole: NumberControl(label: "Moles", value: store.int(m, "target", 10), range: 1...100)
        case .minesweeper:
            NumberControl(label: "Grid size (n×n)", value: store.int(m, "size", 8), range: 5...16)
            NumberControl(label: "Mines", value: store.int(m, "mines", 10), range: 1...60)
            Text("Your first click is always safe. Use the flag button to switch between digging and flagging.").font(.caption).foregroundStyle(.secondary)
        case .invaders: Text("Clear all 18 intruders.").foregroundStyle(.secondary)
        case .mathQuiz:
            Picker("Difficulty", selection: store.str(m, "difficulty", "medium")) { Text("Easy").tag("easy"); Text("Medium").tag("medium"); Text("Hard").tag("hard") }.frame(width: 300)
            NumberControl(label: "Problems", value: store.int(m, "count", 1), range: 1...100)
        case .trivia: NumberControl(label: "Correct in a row", value: store.int(m, "count", 1), range: 1...100)
        case .typingTest: NumberControl(label: "Target WPM", value: store.int(m, "wpm", 60), range: 1...300)
        case .captcha: NumberControl(label: "Rounds", value: store.int(m, "rounds", 2), range: 1...100)
        case .slidingPuzzle:
            NumberControl(label: "Size (n×n)", value: store.int(m, "size", 3), range: 2...100)
        case .steadiness: LabeledSlider(label: "Hold for", value: store.dbl(m, "seconds", 5), range: 1...100, format: "%.0fs")
        case .riddle: Text("\(RiddleMethod.riddles.count) built-in riddles.").foregroundStyle(.secondary)
        case .slotMachine:
            Stepper("Jackpot odds: 1 in \(store.pInt(m, "odds", 5))", value: store.int(m, "odds", 5), in: 1...100)
        case .tarot:
            Toggle("Same card all day (daily draw)", isOn: store.bool(m, "daily", true))
            Toggle("Set desktop wallpaper from the card", isOn: $store.s.tarotWallpaper)
            Button("Preview today's wallpaper now") { TarotWallpaper.set(.daily) }
        case .coinFlip, .fortuneCookie:
            Text("Pure chaos. Pair it with a real factor as a gatekeeper.").foregroundStyle(.secondary)
        case .weatherPassword: WeatherConfig()
        case .timePin:
            Stepper("Offset: \(store.pInt(m, "offset", 0)) minutes", value: store.int(m, "offset", 0), in: -720...720)
            Toggle("12-hour clock", isOn: store.bool(m, "twelveHour", false))
            Toggle("Reverse the digits (sneaky)", isOn: store.bool(m, "reverse", false))
            Text("Right now the PIN is \(DynamicPins.timeCodes()[1]) (±1 minute accepted).").font(.caption).foregroundStyle(.secondary)
        case .batteryPin:
            LabeledSlider(label: "Multiplier", value: store.dbl(m, "multiplier", 2), range: 1...9, format: "×%.0f", step: 1)
            Stepper("Plus: \(store.pInt(m, "add", 0))", value: store.int(m, "add", 0), in: -500...500)
            Text("Right now the PIN is \(DynamicPins.batteryCode()) (battery \(SystemInfo.batteryPercent.map(String.init) ?? "n/a")%).").font(.caption).foregroundStyle(.secondary)
        case .moonPhase:
            Text("Tonight: \(Moon.emoji[Moon.phaseIndex()]) \(Moon.names[Moon.phaseIndex()])").foregroundStyle(.secondary)
        }
    }
}

// MARK: - Reusable config controls

struct StrengthBadge: View {
    var strength: MethodStrength
    var body: some View {
        let color: Color = { switch strength { case .secret: return .green; case .biometric: return .blue; case .challenge: return .orange; case .luck: return .pink } }()
        Text(strength.label).font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 3).background(color.opacity(0.2), in: Capsule()).foregroundStyle(color)
    }
}

/// Number field + stepper, for ranges too big to click through.
struct NumberControl: View {
    var label: String
    @Binding var value: Int
    var range: ClosedRange<Int>
    var body: some View {
        HStack {
            Text(label).frame(width: 150, alignment: .leading)
            TextField("", value: Binding(get: { value }, set: { value = min(range.upperBound, max(range.lowerBound, $0)) }), format: .number)
                .textFieldStyle(.roundedBorder).frame(width: 70).multilineTextAlignment(.trailing)
            Stepper("", value: $value, in: range).labelsHidden()
            Slider(value: Binding(get: { Double(value) }, set: { value = Int($0.rounded()) }),
                   in: Double(range.lowerBound)...Double(range.upperBound)).frame(width: 180)
            Text("\(range.lowerBound)–\(range.upperBound)").font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct LabeledSlider: View {
    var label: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var format: String
    var step: Double? = nil
    var body: some View {
        HStack {
            Text(label).frame(width: 110, alignment: .leading)
            if let step { Slider(value: $value, in: range, step: step).frame(width: 260) } else { Slider(value: $value, in: range).frame(width: 260) }
            Text(String(format: format, value)).monospacedDigit().frame(width: 90, alignment: .leading)
        }
    }
}

struct SavedLabel: View {
    var saved: Bool
    var body: some View {
        Label(saved ? "Configured" : "Not set yet", systemImage: saved ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
            .foregroundStyle(saved ? .green : .orange).font(.callout)
    }
}

struct SecretSetter: View {
    var method: MethodID
    var numeric: Bool
    var label: String
    var key = "secret"
    var lengthKey: String? = nil
    var transform: (String) -> String = { $0 }
    var maxLength = 10_000
    @EnvironmentObject var store: SettingsStore
    @State private var a = ""
    @State private var b = ""
    @State private var msg = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SavedLabel(saved: store.hasSecret(method, key))
            HStack {
                SecureField("New \(label)", text: $a).frame(width: 200)
                SecureField("Confirm", text: $b).frame(width: 200)
                Button("Save") { save() }.disabled(a.isEmpty)
            }
            .textFieldStyle(.roundedBorder)
            if !msg.isEmpty { Text(msg).font(.caption).foregroundStyle(.secondary) }
        }
    }

    private func save() {
        let v = transform(a)
        guard a == b else { msg = "Entries don't match"; return }
        if numeric, !v.allSatisfy(\.isNumber) { msg = "Digits only"; return }
        if v.count > maxLength { msg = "Maximum \(maxLength) characters"; return }
        if let lk = lengthKey { store.setP(method, lk, String(v.count)) }
        store.setSecret(method, key, v)
        a = ""; b = ""
        msg = "Saved ✓ (stored as a salted hash)"
    }
}

struct SequenceBuilder: View {
    var title: String
    var options: [(String, String)]
    @Binding var value: String
    var body: some View {
        let items = value.split(separator: ",").map(String.init)
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            HStack {
                ForEach(Array(items.enumerated()), id: \.offset) { _, i in
                    Text(options.first { $0.0 == i }?.1 ?? i).padding(.horizontal, 8).padding(.vertical, 4).background(Color.accentColor.opacity(0.2), in: Capsule())
                }
                if items.isEmpty { Text("Empty — add steps below").foregroundStyle(.secondary) }
                Spacer()
                Button("Undo") { value = items.dropLast().joined(separator: ",") }.disabled(items.isEmpty)
                Button("Clear") { value = "" }.disabled(items.isEmpty)
            }
            FlowButtons(options: options) { value = (items + [$0]).joined(separator: ",") }
        }
    }
}

struct FlowButtons: View {
    var options: [(String, String)]
    var tap: (String) -> Void
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading, spacing: 6) {
            ForEach(options, id: \.0) { o in Button(o.1) { tap(o.0) } }
        }
    }
}

// MARK: - Recorders

struct PatternRecorder: View {
    @EnvironmentObject var store: SettingsStore
    @State private var first: [Int]?
    @State private var msg = "Draw your new pattern"
    var body: some View {
        let size = store.pInt(.pattern, "size", 3)
        HStack(alignment: .top, spacing: 20) {
            PatternGrid(size: size) { p in
                if let f = first {
                    if f == p { store.setSecret(.pattern, "secret", PatternMethod.encode(size, p)); msg = p.count < 4 ? "Saved ✓ (only \(p.count) dot\(p.count == 1 ? "" : "s") — easy to guess)" : "Saved ✓"; first = nil }
                    else { msg = "Didn't match – start again"; first = nil }
                } else { first = p; msg = "Draw it again to confirm" }
            }
            .frame(width: 220, height: 220)
            .background(Color.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 16))
            .environment(\.theme, Theme.current(store.s))
            .id(size)
            VStack(alignment: .leading) { SavedLabel(saved: store.hasSecret(.pattern, "secret")); Text(msg) }
        }
    }
}

struct EmojiRecorder: View {
    @EnvironmentObject var store: SettingsStore
    @State private var picked: [String] = []
    var body: some View {
        let len = store.pInt(.emojiPassword, "length", 4)
        VStack(alignment: .leading) {
            SavedLabel(saved: store.hasSecret(.emojiPassword, "secret"))
            Text("New: \(picked.joined()) (\(picked.count)/\(len))")
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(40)), count: 8)) {
                ForEach(EmojiBoard.all, id: \.self) { e in
                    Button(e) {
                        picked.append(e)
                        if picked.count == len { store.setSecret(.emojiPassword, "secret", picked.joined()); picked = [] }
                    }.font(.title2).buttonStyle(.plain)
                }
            }.frame(width: 360)
        }
    }
}

struct PianoRecorder: View {
    @EnvironmentObject var store: SettingsStore
    @State private var notes: [Int] = []
    var body: some View {
        let len = store.pInt(.pianoMelody, "length", 5)
        VStack(alignment: .leading) {
            SavedLabel(saved: store.hasSecret(.pianoMelody, "secret"))
            Text("Recording: \(notes.map(Music.name).joined(separator: " ")) (\(notes.count)/\(len))")
            PianoKeys { n in
                notes.append(n)
                if notes.count == len { store.setSecret(.pianoMelody, "secret", notes.map(String.init).joined(separator: "-")); notes = [] }
            }
            .frame(width: 420, height: 120)
        }
    }
}

struct SafeRecorder: View {
    @EnvironmentObject var store: SettingsStore
    @State private var a = 10.0
    @State private var b = 50.0
    @State private var c = 90.0
    var body: some View {
        VStack(alignment: .leading) {
            SavedLabel(saved: store.hasSecret(.safeDial, "secret"))
            LabeledSlider(label: "First", value: $a, range: 0...99, format: "%.0f", step: 1)
            LabeledSlider(label: "Second", value: $b, range: 0...99, format: "%.0f", step: 1)
            LabeledSlider(label: "Third", value: $c, range: 0...99, format: "%.0f", step: 1)
            Button("Save combination") { store.setSecret(.safeDial, "secret", [a, b, c].map { String(Int($0)) }.joined(separator: "-")) }
        }
    }
}

struct PassphraseSetter: View {
    @EnvironmentObject var store: SettingsStore
    @State private var phrase = ""
    var body: some View {
        VStack(alignment: .leading) {
            SavedLabel(saved: store.hasSecret(.passphrase, "secret"))
            HStack {
                TextField("e.g. open sesame", text: $phrase).textFieldStyle(.roundedBorder).frame(width: 300)
                Button("Save") {
                    let w = SpeechListener.normalize(phrase)
                    guard !w.isEmpty else { return }
                    store.setP(.passphrase, "wordCount", String(w.count))
                    store.setSecret(.passphrase, "secret", w.joined(separator: " "))
                    phrase = ""
                }
            }
            Text("Matched anywhere in what you say, ignoring case and punctuation. Uses on-device recognition when available.").font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct ClapRecorder: View {
    @EnvironmentObject var store: SettingsStore
    @StateObject private var model = ClapModel()
    @State private var recording = false
    @State private var msg = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SavedLabel(saved: !store.p(.clapPattern, "template").isEmpty)
            HStack {
                Button(recording ? "Stop" : "Record rhythm") { recording.toggle(); recording ? model.start() : model.stop() }
                if recording { Text("Clap now… (\(model.count))  – pause 1.5s to finish") }
            }
            LevelMeter(level: Double((model.db + 70) / 70)).frame(width: 260)
            LabeledSlider(label: "Tolerance", value: store.dbl(.clapPattern, "tolerance", 0.1), range: 0.04...0.25, format: "%.2f")
            Text(msg).font(.caption).foregroundStyle(.secondary)
        }
        .onAppear {
            model.onPattern = { iv in
                store.setP(.clapPattern, "template", ClapModel.encode(iv))
                msg = "Saved a \(iv.count + 1)-clap rhythm ✓"
                recording = false; model.stop()
            }
        }
        .onDisappear { model.stop() }
    }
}

struct MelodyRecorder: View {
    @EnvironmentObject var store: SettingsStore
    @StateObject private var model = MelodyModel()
    @State private var recording = false
    @State private var msg = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SavedLabel(saved: !store.p(.melody, "template").isEmpty)
            HStack {
                Button(recording ? "Stop" : "Record melody") { recording.toggle(); recording ? model.start() : model.stop() }
                if recording { Text("Whistle/hum… \(model.notes.map(Music.name).joined(separator: " "))") }
            }
            Text(msg).font(.caption).foregroundStyle(.secondary)
            Text("Key-independent: only the intervals between notes matter, ±1 semitone.").font(.caption).foregroundStyle(.secondary)
        }
        .onAppear {
            model.onMelody = { n in
                store.setP(.melody, "template", MelodyModel.encode(n))
                msg = "Saved \(n.count) notes: \(n.map(Music.name).joined(separator: " ")) ✓"
                recording = false; model.stop()
            }
        }
        .onDisappear { model.stop() }
    }
}

struct InstrumentRecorder: View {
    @EnvironmentObject var store: SettingsStore
    @ObservedObject private var midi = MIDIListener.shared
    @StateObject private var level = LevelModel()
    var body: some View {
        let mode = store.p(.instrument, "mode", "midi")
        VStack(alignment: .leading, spacing: 8) {
            SavedLabel(saved: !store.p(.instrument, "template").isEmpty)
            Picker("Input", selection: store.str(.instrument, "mode", "midi")) { Text("MIDI keyboard chord").tag("midi"); Text("Acoustic note (microphone)").tag("acoustic") }.frame(width: 360)
            if mode == "midi" {
                Toggle("Exact notes (otherwise any octave/inversion)", isOn: store.bool(.instrument, "exact", false))
                Text("Sources: \(midi.sources.isEmpty ? "none" : midi.sources.joined(separator: ", "))").font(.caption)
                Text("Holding: \(midi.held.sorted().map(Music.name).joined(separator: " "))")
                Button("Save currently held chord") {
                    let exact = store.pBool(.instrument, "exact", false)
                    let key = exact ? midi.held.sorted().map(String.init).joined(separator: ",") : Set(midi.held.map { $0 % 12 }).sorted().map(String.init).joined(separator: ",")
                    store.setP(.instrument, "template", key)
                }.disabled(midi.held.count < 2)
            } else {
                Text("Hearing: \(level.pitch.map { Music.name(Int(Music.midi(fromHz: $0).rounded())) } ?? "–")")
                Button("Save current note") {
                    if let p = level.pitch { store.setP(.instrument, "template", String(Int(Music.midi(fromHz: p).rounded()))) }
                }
            }
        }
        .onAppear { midi.start(); level.start() }
        .onDisappear { level.stop() }
    }
}

struct LiveMeter: View {
    @StateObject private var model = LevelModel()
    var body: some View {
        HStack { Text("Live:"); LevelMeter(level: model.level).frame(width: 240); Text(String(format: "%.0f dBFS", model.db)).monospacedDigit() }
            .onAppear { model.start() }.onDisappear { model.stop() }
    }
}

struct DoodleRecorder: View {
    @EnvironmentObject var store: SettingsStore
    @State private var lastScore: Double?
    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            DoodleCanvas { pts in
                let n = DollarOne.normalize(pts)
                let existing = store.p(.doodle, "template")
                if !existing.isEmpty { lastScore = DollarOne.score(n, DollarOne.decode(existing)) }
                store.setP(.doodle, "pending", DollarOne.encode(n))
            }
            .frame(width: 320, height: 200)
            .background(Color.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 16))
            .environment(\.theme, Theme.current(store.s))
            VStack(alignment: .leading, spacing: 8) {
                SavedLabel(saved: !store.p(.doodle, "template").isEmpty)
                Button("Save last drawing as signature") { store.setP(.doodle, "template", store.p(.doodle, "pending")) }.disabled(store.p(.doodle, "pending").isEmpty)
                if let s = lastScore { Text("Last drawing vs saved: \(Int(s * 100))%") }
                LabeledSlider(label: "Match ≥", value: store.dbl(.doodle, "threshold", 0.8), range: 0.6...0.95, format: "%.2f")
            }
        }
    }
}

struct PressureRecorder: View {
    @EnvironmentObject var store: SettingsStore
    @State private var code = ""
    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            PressurePad { hard in code += hard ? "F" : "L" }.frame(width: 240, height: 120)
            VStack(alignment: .leading, spacing: 8) {
                SavedLabel(saved: !store.p(.forcePressure, "template").isEmpty)
                Text("Recorded: \(code.map { $0 == "F" ? "●" : "○" }.joined(separator: " "))")
                HStack { Button("Save") { store.setP(.forcePressure, "template", code); code = "" }.disabled(code.count < 3); Button("Clear") { code = "" } }
                Text("○ light tap, ● Force Click (or long press with a mouse)").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct LidRecorder: View {
    @EnvironmentObject var store: SettingsStore
    @State private var angle: Double?
    let timer = Timer.publish(every: 0.3, on: .main, in: .common).autoconnect()
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(angle.map { "Current lid angle: \(Int($0))°" } ?? "Lid angle sensor not found on this Mac (needs a recent Apple Silicon MacBook).")
            SequenceBuilder(title: "Lid positions in order", options: LidZone.allCases.map { ($0.rawValue, $0.title) }, value: store.str(.lidAngle, "template"))
        }
        .onReceive(timer) { _ in angle = LidAngleSensor.shared.angle }
    }
}

struct BrightVolRecorder: View {
    @EnvironmentObject var store: SettingsStore
    @State private var b: Double?
    @State private var v: Double?
    let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SavedLabel(saved: !store.p(.brightnessVolume, "brightness").isEmpty)
            Text("Now: brightness \(b.map { "\(Int($0 * 100))%" } ?? "n/a"), volume \(v.map { "\(Int($0 * 100))%" } ?? "n/a")")
            Button("Save current levels as the secret") {
                store.setP(.brightnessVolume, "brightness", String(b ?? -1))
                store.setP(.brightnessVolume, "volume", String(v ?? -1))
            }
            if !store.p(.brightnessVolume, "brightness").isEmpty {
                Text("Saved: brightness \(Int(store.pDouble(.brightnessVolume, "brightness", 0) * 100))%, volume \(Int(store.pDouble(.brightnessVolume, "volume", 0) * 100))%").font(.caption)
            }
            LabeledSlider(label: "Tolerance", value: store.dbl(.brightnessVolume, "tolerance", 4), range: 1...15, format: "±%.0f%%")
        }
        .onReceive(timer) { _ in b = SystemInfo.brightness; v = SystemInfo.volume }
    }
}

struct WeatherConfig: View {
    @EnvironmentObject var store: SettingsStore
    @ObservedObject private var weather = WeatherService.shared
    @State private var city = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("City", text: $city).textFieldStyle(.roundedBorder).frame(width: 220)
                Button("Look up") {
                    WeatherService.lookup(city) { r in
                        guard let r else { return }
                        store.s.weatherCity = r.0; store.s.weatherLat = r.1; store.s.weatherLon = r.2
                        weather.refresh(force: true)
                    }
                }
                Text("Using: \(store.s.weatherCity)").foregroundStyle(.secondary)
            }
            HStack {
                Image(systemName: WeatherService.icon(weather.condition))
                Text("Now: \(weather.condition)\(weather.temperature.map { String(format: ", %.0f°C", $0) } ?? "")")
                Button("Refresh") { weather.refresh(force: true) }
            }
            Text("On the lock screen, click the tile that matches the current weather. If the weather can't be loaded (offline), any tile works.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Weather from Open-Meteo (free, no key).").font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { city = store.s.weatherCity; weather.refresh() }
    }
}

// MARK: - Camera enrolment

final class EnrollCameraModel: FrameModel {
    @Published var faceBox: CGRect?
    @Published var distance: Float?
    @Published var code: String?
    @Published var sign: HandSign?
    var mode = "face"
    var store: FeatureStore = FaceStore.shared
    var captureRequested = false
    var captureName = "default"
    var onCaptured: ((Bool) -> Void)?

    override func process(_ pb: CVPixelBuffer) {
        switch mode {
        case "face":
            let feat = VX.faceFeature(pb)
            let d = feat.flatMap { FaceStore.shared.best($0.0)?.1 }
            if captureRequested { captureRequested = false; if let f = feat { FaceStore.shared.add(f.0) }; let ok = feat != nil; onMain { self.onCaptured?(ok) } }
            onMain { self.faceBox = feat?.1; self.distance = d }
        case "object":
            let fp = VX.featurePrint(pb, roi: ObjectModel.roi)
            let d = fp.flatMap { ObjectStore.shared.best($0)?.1 }
            if captureRequested { captureRequested = false; if let fp { ObjectStore.shared.add(fp, name: captureName) }; let ok = fp != nil; onMain { self.onCaptured?(ok) } }
            onMain { self.distance = d }
        case "qr":
            let c = VX.barcodes(pb).first
            if let c { onMain { self.code = c } }
        case "hand":
            let s = VX.hands(pb, max: 1).first.flatMap(HandSign.classify)
            onMain { self.sign = s }
        default: break
        }
    }
}

struct FaceEnrollment: View {
    @EnvironmentObject var store: SettingsStore
    @StateObject private var model = EnrollCameraModel()
    @State private var msg = ""
    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            CameraPreview().frame(width: 280, height: 210).clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 8) {
                Text("Enrolled samples: \(FaceStore.shared.count)").font(.headline)
                Button("Capture face sample") { model.captureRequested = true }
                Text("Capture 5–10 samples: different angles, lighting, with/without glasses.").font(.caption).foregroundStyle(.secondary)
                Text(model.distance.map { String(format: "Live match distance: %.3f", $0) } ?? (model.faceBox == nil ? "No face in view" : "–")).monospacedDigit()
                LabeledSlider(label: "Accept below", value: store.dbl(.face, "threshold", 0.5), range: 0.15...1.0, format: "%.2f")
                Text("Lower = stricter. Watch the live distance for you vs. someone else (or a photo) and set it in between.").font(.caption).foregroundStyle(.secondary)
                Button("Delete all face samples", role: .destructive) { FaceStore.shared.clear(); msg = "Cleared" }
                Text(msg).font(.caption)
                Text("⚠️ Webcam face matching is not Face ID: a good photo may fool it. Add Expression Unlock for a liveness check.").font(.caption).foregroundStyle(.orange)
            }
        }
        .onAppear {
            model.mode = "face"
            model.onCaptured = { ok in msg = ok ? "Sample \(FaceStore.shared.count) saved ✓" : "No face found – try again"; store.objectWillChange.send() }
            model.start()
        }
        .onDisappear { model.stop() }
    }
}

struct ObjectEnrollment: View {
    @EnvironmentObject var store: SettingsStore
    @StateObject private var model = EnrollCameraModel()
    @State private var msg = ""
    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            CameraPreview().frame(width: 280, height: 210).clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [6])).padding(30))
            VStack(alignment: .leading, spacing: 8) {
                Text("Samples: \(ObjectStore.shared.count)").font(.headline)
                Button("Capture object sample") { model.captureRequested = true }
                Text("Fill the dashed box with your object. Capture 3–6 samples from slightly different angles.").font(.caption).foregroundStyle(.secondary)
                Text(model.distance.map { String(format: "Live match distance: %.3f", $0) } ?? "–").monospacedDigit()
                LabeledSlider(label: "Accept below", value: store.dbl(.objectKey, "threshold", 0.45), range: 0.1...1.0, format: "%.2f")
                Button("Delete samples", role: .destructive) { ObjectStore.shared.clear(); msg = "Cleared" }
                Text(msg).font(.caption)
            }
        }
        .onAppear {
            model.mode = "object"
            model.onCaptured = { ok in msg = ok ? "Saved ✓" : "Try again"; store.objectWillChange.send() }
            model.start()
        }
        .onDisappear { model.stop() }
    }
}

struct QREnrollment: View {
    @EnvironmentObject var store: SettingsStore
    @StateObject private var model = EnrollCameraModel()
    @State private var manual = ""
    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            CameraPreview().frame(width: 260, height: 195).clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 8) {
                SavedLabel(saved: store.hasSecret(.qrCode, "secret"))
                Text(model.code.map { "Scanned: \($0.prefix(40))" } ?? "Show a QR/barcode to the camera…")
                Button("Use scanned code") { if let c = model.code { store.setSecret(.qrCode, "secret", c) } }.disabled(model.code == nil)
                Divider()
                Text("…or generate your own QR badge:").font(.caption)
                HStack {
                    TextField("secret text", text: $manual).textFieldStyle(.roundedBorder).frame(width: 180)
                    Button("Random") { manual = Keychain.randomToken() }
                    Button("Save") { store.setSecret(.qrCode, "secret", manual) }.disabled(manual.isEmpty)
                }
                if !manual.isEmpty, let img = QRImage.make(manual) {
                    Image(nsImage: img).interpolation(.none).resizable().frame(width: 120, height: 120)
                    Text("Screenshot/print this or keep it on your phone.").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .onAppear { model.mode = "qr"; model.start() }
        .onDisappear { model.stop() }
    }
}

struct LiveHandPreview: View {
    @StateObject private var model = EnrollCameraModel()
    var body: some View {
        HStack {
            CameraPreview().frame(width: 200, height: 150).clipShape(RoundedRectangle(cornerRadius: 10))
            Text(model.sign.map { "Detected: \($0.title)" } ?? "Show a hand sign to test").font(.title3)
        }
        .onAppear { model.mode = "hand"; model.start() }
        .onDisappear { model.stop() }
    }
}

enum QRImage {
    static func make(_ s: String) -> NSImage? {
        guard let f = CIFilter(name: "CIQRCodeGenerator", parameters: ["inputMessage": Data(s.utf8), "inputCorrectionLevel": "M"]),
              let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cg = VX.ciContext.createCGImage(out, from: out.extent) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: out.extent.width, height: out.extent.height))
    }
}

/// Choose which connected USB devices count as unlock keys.
struct USBKeyPicker: View {
    @EnvironmentObject var store: SettingsStore
    @State private var devices: [DiscoveredDevice] = []
    private var keys: [String] { store.p(.usbKey, "keys").split(separator: ",").map(String.init) }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Plug in the drive or device you want to use, then tick it.").foregroundStyle(.secondary)
                Spacer()
                Button("Refresh") { devices = DeviceCatalog.usbDevices() }
            }
            ForEach(devices) { d in
                Toggle(isOn: Binding(get: { keys.contains(d.id) }, set: { on in
                    var k = keys.filter { $0 != d.id }
                    if on { k.append(d.id) }
                    store.setP(.usbKey, "keys", k.joined(separator: ","))
                })) {
                    VStack(alignment: .leading) { Text(d.name); Text(d.detail).font(.caption).foregroundStyle(.secondary) }
                }
            }
            if devices.isEmpty { Text("No USB devices found.").foregroundStyle(.secondary) }
            let missing = keys.filter { k in !devices.contains { $0.id == k } }
            if !missing.isEmpty { Text("\(missing.count) registered key\(missing.count == 1 ? "" : "s") not plugged in right now.").font(.caption).foregroundStyle(.secondary) }
            SavedLabel(saved: !keys.isEmpty)
        }
        .onAppear { devices = DeviceCatalog.usbDevices() }
    }
}
