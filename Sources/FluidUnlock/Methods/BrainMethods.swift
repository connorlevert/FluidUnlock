import SwiftUI

// MARK: - Math quiz

struct MathMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var q = (text: "", answer: 0)
    @State private var solved = 0

    var body: some View {
        let need = ctx.store.pInt(.mathQuiz, "count", 1)
        VStack(spacing: 6) {
            Text(q.text).font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
            if need > 1 { SecretChips(count: need, progress: solved) }
            CodeEntry(length: nil, maxLength: 6, prompt: "Answer") { a in
                if Int(a) == q.answer {
                    solved += 1
                    if solved >= need { ctx.succeed() } else { newQuestion() }
                } else { ctx.fail("Nope – it was \(q.answer)", attempt: false); solved = 0; newQuestion() }
            }
        }
        .onAppear(perform: newQuestion)
    }

    private func newQuestion() {
        let level = ctx.store.p(.mathQuiz, "difficulty", "medium")
        let r = { (a: ClosedRange<Int>) in Int.random(in: a) }
        switch level {
        case "easy":
            let a = r(2...20), b = r(2...20)
            q = Bool.random() ? ("\(a) + \(b)", a + b) : ("\(a + b) − \(b)", a)
        case "hard":
            let a = r(12...49), b = r(6...19), c = r(10...99)
            q = ("\(a) × \(b) − \(c)", a * b - c)
        default:
            let a = r(6...15), b = r(3...12), c = r(5...40)
            q = ("\(a) × \(b) + \(c)", a * b + c)
        }
    }
}

// MARK: - Trivia

enum TriviaBank {
    static let questions: [(String, [String], Int)] = [
        ("What is the largest planet in our solar system?", ["Saturn", "Jupiter", "Neptune", "Earth"], 1),
        ("How many bones are in the adult human body?", ["206", "212", "198", "256"], 0),
        ("Which element has the chemical symbol 'Au'?", ["Silver", "Argon", "Gold", "Aluminium"], 2),
        ("What is the capital of New Zealand?", ["Auckland", "Christchurch", "Wellington", "Queenstown"], 2),
        ("How many sides does a hexagon have?", ["5", "6", "7", "8"], 1),
        ("Which ocean is the largest?", ["Atlantic", "Indian", "Arctic", "Pacific"], 3),
        ("What is the boiling point of water at sea level in °C?", ["90", "100", "110", "120"], 1),
        ("Which planet is known as the Red Planet?", ["Mars", "Venus", "Mercury", "Jupiter"], 0),
        ("What is 2 to the power of 10?", ["512", "1000", "1024", "2048"], 2),
        ("Who wrote 'Romeo and Juliet'?", ["Dickens", "Shakespeare", "Austen", "Tolkien"], 1),
        ("What gas do plants absorb from the air?", ["Oxygen", "Nitrogen", "Carbon dioxide", "Helium"], 2),
        ("How many continents are there?", ["5", "6", "7", "8"], 2),
        ("What is the fastest land animal?", ["Cheetah", "Lion", "Pronghorn", "Horse"], 0),
        ("What is the hardest natural substance?", ["Gold", "Iron", "Diamond", "Quartz"], 2),
        ("Which bird is a national symbol of New Zealand?", ["Kea", "Kiwi", "Tūī", "Moa"], 1),
        ("What year did the first person walk on the Moon?", ["1965", "1969", "1972", "1959"], 1),
        ("How many minutes are in a day?", ["1440", "1240", "1600", "1080"], 0),
        ("What is the smallest prime number?", ["0", "1", "2", "3"], 2),
        ("Which language has the most native speakers?", ["English", "Spanish", "Mandarin Chinese", "Hindi"], 2),
        ("What does CPU stand for?", ["Central Processing Unit", "Computer Personal Unit", "Core Power Unit", "Central Program Utility"], 0),
        ("How many keys are on a standard piano?", ["76", "88", "92", "64"], 1),
        ("What is the main ingredient in guacamole?", ["Tomato", "Avocado", "Pea", "Lime"], 1),
        ("Which is the longest river in the world (by most measures)?", ["Amazon", "Nile", "Yangtze", "Mississippi"], 1),
        ("What is the freezing point of water in °F?", ["0", "32", "100", "-32"], 1),
        ("How many players are on a rugby union team on the field?", ["11", "13", "15", "18"], 2),
        ("Which planet has the most known moons?", ["Jupiter", "Saturn", "Uranus", "Mars"], 1),
        ("What is the square root of 144?", ["11", "12", "13", "14"], 1),
        ("In computing, how many bits are in a byte?", ["4", "8", "16", "32"], 1),
        ("Which instrument has 47 strings and 7 pedals?", ["Harp", "Cello", "Sitar", "Zither"], 0),
        ("What colour do you get mixing blue and yellow?", ["Purple", "Green", "Orange", "Brown"], 1),
    ]
}

struct TriviaMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var idx = Int.random(in: 0..<TriviaBank.questions.count)
    @State private var streak = 0
    var body: some View {
        let need = ctx.store.pInt(.trivia, "count", 1)
        let q = TriviaBank.questions[idx]
        VStack(spacing: 8) {
            Text(q.0).font(.headline).multilineTextAlignment(.center).frame(maxWidth: 380)
            if need > 1 { SecretChips(count: need, progress: streak) }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(Array(q.1.enumerated()), id: \.offset) { i, a in
                    Button { answer(i, q.2, need) } label: {
                        Text(a).frame(maxWidth: .infinity, minHeight: 34).background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    }.buttonStyle(.hit)
                }
            }
            .frame(maxWidth: 380)
        }
    }
    private func answer(_ i: Int, _ correct: Int, _ need: Int) {
        if i == correct {
            streak += 1
            if streak >= need { ctx.succeed() } else { idx = Int.random(in: 0..<TriviaBank.questions.count) }
        } else {
            ctx.fail("Wrong! It was \(TriviaBank.questions[idx].1[correct])", attempt: false)
            streak = 0
            idx = Int.random(in: 0..<TriviaBank.questions.count)
        }
    }
}

// MARK: - Typing test

struct TypingMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var target = TypingMethod.pangrams.randomElement()!
    @State private var typed = ""
    @State private var start: Date?
    static let pangrams = [
        "the quick brown fox jumps over the lazy dog",
        "pack my box with five dozen liquor jugs",
        "how vexingly quick daft zebras jump",
        "sphinx of black quartz judge my vow",
        "the five boxing wizards jump quickly",
        "jackdaws love my big sphinx of quartz",
    ]
    var body: some View {
        let wpmTarget = ctx.store.pInt(.typingTest, "wpm", 60)
        VStack(spacing: 8) {
            Text("Type at \(wpmTarget)+ WPM:").font(.caption)
            Text(target).font(.title3.monospaced()).multilineTextAlignment(.center).frame(maxWidth: 400)
            CardTextField(text: $typed, prompt: "start typing…", monospaced: true) {}
            OnScreenKeyboard(text: $typed) {}
                .onChange(of: typed) { _, v in
                    if start == nil, !v.isEmpty { start = Date() }
                    guard v.count >= target.count, let s = start else { return }
                    let mins = Date().timeIntervalSince(s) / 60
                    let wpm = Int(Double(target.count) / 5 / max(mins, 0.01))
                    if v.lowercased() == target, wpm >= wpmTarget { ctx.succeed() }
                    else { ctx.fail(v.lowercased() == target ? "\(wpm) WPM – too slow!" : "Typo! Try again", attempt: false) }
                    typed = ""; start = nil; target = TypingMethod.pangrams.randomElement()!
                }
        }
    }
}

// MARK: - Captcha from hell

struct CaptchaMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var stage = 0
    @State private var tiles: [String] = []
    @State private var selected: Set<Int> = []
    @State private var target = ("traffic lights", "🚦")
    private let targets = [("traffic lights", "🚦"), ("cars", "🚗"), ("bicycles", "🚲"), ("buses", "🚌"), ("fire hydrants", "🧯"), ("crosswalks", "🚸"), ("motorcycles", "🏍️")]

    var body: some View {
        VStack(spacing: 8) {
            if stage == 0 {
                Button { stage = 1; newGrid() } label: {
                    HStack { RoundedRectangle(cornerRadius: 4).stroke(.white, lineWidth: 2).frame(width: 24, height: 24); Text("I'm not a robot").font(.title3) }
                        .padding(14).background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                }.buttonStyle(.hit)
            } else {
                Text("Select all squares with **\(target.0)**").font(.subheadline)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(48), spacing: 4), count: 4), spacing: 4) {
                    ForEach(tiles.indices, id: \.self) { i in
                        Text(tiles[i]).font(.system(size: 28)).frame(width: 48, height: 40)
                            .background(selected.contains(i) ? Color.blue.opacity(0.6) : Color.white.opacity(0.1))
                            .onTapGesture { if selected.contains(i) { selected.remove(i) } else { selected.insert(i) } }
                    }
                }
                Button("Verify") { verify() }.buttonStyle(CardButtonStyle(prominent: true))
            }
        }
    }

    private func newGrid() {
        target = targets.randomElement()!
        let others = targets.map(\.1).filter { $0 != target.1 } + ["🌳", "🏠", "🐕", "⛅️"]
        tiles = (0..<16).map { _ in Double.random(in: 0...1) < 0.3 ? target.1 : others.randomElement()! }
        if !tiles.contains(target.1) { tiles[Int.random(in: 0..<16)] = target.1 }
        selected = []
    }

    private func verify() {
        let correct = Set(tiles.indices.filter { tiles[$0] == target.1 })
        if selected == correct {
            stage += 1
            if stage > ctx.store.pInt(.captcha, "rounds", 2) { ctx.succeed() } else { ctx.hint("Please try again. (It's not you, it's us.)"); newGrid() }
        } else {
            ctx.fail("Hmm, are you sure you're human?", attempt: false)
            newGrid()
        }
    }
}

// MARK: - Sliding puzzle

struct SlidingPuzzleMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var board: [Int] = []
    @State private var n = 3
    @Environment(\.theme) var theme

    var body: some View {
        let side: CGFloat = 300
        let tile = side / CGFloat(max(n, 1))
        let cells = board   // read in body so SwiftUI redraws the Canvas when the board changes
        VStack(spacing: 8) {
            Canvas { g, _ in
                let gap = tile > 8 ? max(1, tile * 0.05) : 0
                for (i, v) in cells.enumerated() where v != 0 {
                    let r = CGRect(x: CGFloat(i % n) * tile + gap / 2, y: CGFloat(i / n) * tile + gap / 2, width: tile - gap, height: tile - gap)
                    let home = v - 1 == i
                    g.fill(Path(roundedRect: r, cornerRadius: min(8, tile * 0.18)),
                           with: .color(theme.accent.opacity(home ? 0.75 : 0.4)))
                    if tile >= 14 {
                        g.draw(Text("\(v)").font(.system(size: tile * (v > 999 ? 0.26 : v > 99 ? 0.32 : 0.42), weight: .bold, design: .rounded))
                                .foregroundColor(.white), at: CGPoint(x: r.midX, y: r.midY))
                    }
                }
            }
            .frame(width: side, height: side)
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { p in
                let c = Int(p.x / tile), r = Int(p.y / tile)
                guard c >= 0, c < n, r >= 0, r < n else { return }
                slide(to: r * n + c)
            }
            Text("Order 1 → \(n * n - 1)").font(.caption)
        }
        .onAppear {
            n = max(2, min(100, ctx.store.pInt(.slidingPuzzle, "size", 3)))
            board = Array(1..<(n * n)) + [0]
            var blank = n * n - 1
            var prev = -1
            for _ in 0..<max(60, min(n * n * 6, 200_000)) {
                let nb = neighbors(blank).filter { $0 != prev }
                let k = nb.randomElement()!
                board.swapAt(blank, k); prev = blank; blank = k
            }
        }
    }

    private func neighbors(_ i: Int) -> [Int] {
        var r: [Int] = []
        if i % n > 0 { r.append(i - 1) }; if i % n < n - 1 { r.append(i + 1) }
        if i >= n { r.append(i - n) }; if i < n * (n - 1) { r.append(i + n) }
        return r
    }

    /// Slides every tile between the blank and the tapped tile (same row or column) one step toward the blank.
    private func slide(to i: Int) {
        guard var blank = board.firstIndex(of: 0), i != blank else { return }
        let step: Int
        if i / n == blank / n { step = i > blank ? 1 : -1 }
        else if i % n == blank % n { step = i > blank ? n : -n }
        else { return }
        while blank != i { board.swapAt(blank, blank + step); blank += step }
        Synth.shared.click()
        if board == Array(1..<(n * n)) + [0] { ctx.succeed() }
    }
}

// MARK: - Steadiness / breathalyzer

struct SteadinessMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var mouse: CGPoint?
    @State private var progress = 0.0
    @State private var t = 0.0
    @Environment(\.theme) var theme
    let timer = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()

    var body: some View {
        let need = ctx.store.pDouble(.steadiness, "seconds", 5)
        let center = CGPoint(x: 170 + 120 * sin(t * 0.9), y: 90 + 55 * sin(t * 1.7))
        let r: CGFloat = 26
        let inside = mouse.map { hypot($0.x - center.x, $0.y - center.y) < r } ?? false
        VStack(spacing: 6) {
            ZStack {
                Circle().stroke(inside ? Color.green : theme.accent, lineWidth: 3).frame(width: r * 2, height: r * 2).position(center)
                Circle().fill(Color.white.opacity(0.3)).frame(width: 6).position(center)
            }
            .frame(width: 340, height: 180)
            .background(Color.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
            .onContinuousHover { if case .active(let p) = $0 { mouse = p } else { mouse = nil } }
            ProgressBar(value: min(1, progress / need)).frame(width: 220)
            Text("Keep the cursor inside the circle for \(Int(need))s").font(.caption)
        }
        .onReceive(timer) { _ in
            t += 1.0 / 30
            progress = inside ? progress + 1.0 / 30 : max(0, progress - 2.0 / 30)
            if progress >= need { ctx.succeed() }
        }
    }
}

// MARK: - Riddles

struct RiddleMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var idx = Int.random(in: 0..<RiddleMethod.riddles.count)
    static let riddles: [(String, [String])] = [
        ("What has keys but can't open locks?", ["piano", "keyboard"]),
        ("What gets wetter the more it dries?", ["towel", "a towel"]),
        ("What has a neck but no head?", ["bottle", "a bottle"]),
        ("What can you catch but not throw?", ["cold", "a cold"]),
        ("What has hands but can't clap?", ["clock", "a clock", "watch"]),
        ("What runs but never walks?", ["river", "water", "a river", "nose"]),
        ("I'm tall when I'm young and short when I'm old. What am I?", ["candle", "a candle"]),
        ("What has one eye but can't see?", ["needle", "a needle", "storm"]),
        ("What goes up but never comes down?", ["age", "your age"]),
        ("What has many teeth but can't bite?", ["comb", "a comb", "zip", "zipper"]),
        ("What belongs to you but others use it more?", ["name", "your name", "my name"]),
    ]
    var body: some View {
        let r = RiddleMethod.riddles[idx]
        VStack(spacing: 10) {
            Text("🧩 \(r.0)").font(.headline).multilineTextAlignment(.center).frame(maxWidth: 380)
            SecretTextEntry(prompt: "Your answer", secure: false) { a in
                let norm = a.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                if r.1.contains(where: { norm == $0 || norm.contains($0) }) { ctx.succeed() }
                else { ctx.fail("Nope. Another riddle!", attempt: false); idx = Int.random(in: 0..<RiddleMethod.riddles.count) }
            }
        }
    }
}
