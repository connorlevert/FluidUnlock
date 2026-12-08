import SwiftUI
import AppKit

// MARK: - Slot machine

struct SlotMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var reels = ["🍒", "🍋", "🔔"]
    @State private var spinning = false
    @State private var lever = false
    private let symbols = ["🍒", "🍋", "🔔", "🍀", "💎", "7️⃣", "🍉", "⭐️"]

    var body: some View {
        Group {
            HStack(spacing: 20) {
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { i in
                        Text(reels[i]).font(.system(size: 48)).frame(width: 70, height: 80)
                            .background(Color.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                .padding(8).background(Color.red.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
                VStack(spacing: 10) {
                    Capsule().fill(.gray).frame(width: 8, height: 60).overlay(alignment: lever ? .bottom : .top) { Circle().fill(.red).frame(width: 24) }
                        .onTapGesture(perform: pull)
                    Text("Pull").font(.caption)
                }
            }
        }
    }

    private func pull() {
        guard !spinning else { return }
        spinning = true
        withAnimation(.spring) { lever = true }
        ctx.later(0.3) { withAnimation(.spring) { lever = false } }
        let odds = max(1, ctx.store.pInt(.slotMachine, "odds", 5))
        let jackpot = Int.random(in: 1...odds) == 1
        let final: [String] = jackpot ? Array(repeating: symbols.randomElement()!, count: 3) : {
            var r = (0..<3).map { _ in symbols.randomElement()! }
            if r[0] == r[1] && r[1] == r[2] { r[2] = symbols.first { $0 != r[0] }! }
            return r
        }()
        for i in 0..<3 {
            for k in 0..<(10 + i * 6) {
                ctx.later(Double(k) * 0.06) { reels[i] = symbols.randomElement()!; Synth.shared.click() }
            }
            ctx.later(Double(10 + i * 6) * 0.06) { reels[i] = final[i] }
        }
        ctx.later(Double(22) * 0.06 + 0.3) {
            spinning = false
            if jackpot {
                Synth.shared.entrance(.arcade, volume: 0.6)
                ctx.succeed()
            } else {
                ctx.fail("No luck. Pull again!", attempt: false)
            }
        }
    }
}

// MARK: - Tarot

struct TarotCard: Equatable {
    var name: String
    var symbol: String
    var meaning: String
    var colors: [String]

    static let deck: [TarotCard] = [
        TarotCard(name: "The Fool", symbol: "figure.walk", meaning: "A fresh start. Open a new project and leave the 47 old tabs alone.", colors: ["#FFD86F", "#FC6262"]),
        TarotCard(name: "The Magician", symbol: "wand.and.stars", meaning: "You have every tool you need. Possibly too many unlock methods.", colors: ["#7F00FF", "#E100FF"]),
        TarotCard(name: "The High Priestess", symbol: "moon.stars.fill", meaning: "Trust your intuition. Ignore that update notification.", colors: ["#0F2027", "#2C5364"]),
        TarotCard(name: "The Empress", symbol: "leaf.fill", meaning: "Abundance and growth. Water your plants.", colors: ["#56AB2F", "#A8E063"]),
        TarotCard(name: "The Emperor", symbol: "crown.fill", meaning: "Structure and control. Today, you finally organise the Downloads folder.", colors: ["#B24592", "#F15F79"]),
        TarotCard(name: "The Lovers", symbol: "heart.fill", meaning: "A meaningful connection. Reply to that message.", colors: ["#FF5F6D", "#FFC371"]),
        TarotCard(name: "The Chariot", symbol: "car.fill", meaning: "Determination brings victory. Ship it.", colors: ["#1D2B64", "#F8CDDA"]),
        TarotCard(name: "Strength", symbol: "flame.fill", meaning: "Courage and patience. Especially with the printer.", colors: ["#F12711", "#F5AF19"]),
        TarotCard(name: "The Hermit", symbol: "lamp.desk.fill", meaning: "Solitude and focus. Turn on Do Not Disturb.", colors: ["#232526", "#414345"]),
        TarotCard(name: "Wheel of Fortune", symbol: "circle.hexagongrid.fill", meaning: "Luck is turning. Maybe try the slot machine.", colors: ["#F7971E", "#FFD200"]),
        TarotCard(name: "Justice", symbol: "scalemass.fill", meaning: "Balance. Close as many apps as you open.", colors: ["#3A6073", "#16222A"]),
        TarotCard(name: "The Star", symbol: "star.fill", meaning: "Hope and inspiration. Today's idea is a good one.", colors: ["#141E30", "#243B55"]),
        TarotCard(name: "The Moon", symbol: "moon.fill", meaning: "Illusion. That bug is not where you think it is.", colors: ["#3E5151", "#DECBA4"]),
        TarotCard(name: "The Sun", symbol: "sun.max.fill", meaning: "Joy and success. Go outside at some point.", colors: ["#FDC830", "#F37335"]),
        TarotCard(name: "The World", symbol: "globe.asia.australia.fill", meaning: "Completion. Finish the thing.", colors: ["#00B4DB", "#0083B0"]),
    ]

    static var daily: TarotCard {
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return deck[day % deck.count]
    }
}

struct TarotCardView: View {
    var card: TarotCard
    var big = false
    var body: some View {
        RoundedRectangle(cornerRadius: big ? 40 : 12)
            .fill(LinearGradient(colors: card.colors.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(
                VStack(spacing: big ? 30 : 6) {
                    Image(systemName: card.symbol).font(.system(size: big ? 220 : 40))
                    Text(card.name.uppercased()).font(.system(size: big ? 64 : 12, weight: .bold, design: .serif))
                    if big { Text(card.meaning).font(.system(size: 34, design: .serif)).multilineTextAlignment(.center).padding(.horizontal, 80) }
                }
                .foregroundStyle(.white)
            )
            .overlay(RoundedRectangle(cornerRadius: big ? 40 : 12).stroke(.white.opacity(0.6), lineWidth: big ? 8 : 2).padding(big ? 24 : 4))
    }
}

enum TarotWallpaper {
    static func set(_ card: TarotCard) {
        DispatchQueue.main.async {
            guard let screen = NSScreen.main else { return }
            let size = screen.frame.size
            let view = ZStack {
                LinearGradient(colors: card.colors.map { Color(hex: $0) }.reversed(), startPoint: .top, endPoint: .bottom)
                TarotCardView(card: card, big: true).frame(width: size.height * 0.55, height: size.height * 0.85)
            }
            .frame(width: size.width, height: size.height)
            let r = ImageRenderer(content: view)
            r.scale = screen.backingScaleFactor
            guard let img = r.nsImage, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
                  let png = rep.representation(using: .png, properties: [:]) else { return }
            let url = Paths.sub("Wallpapers").appendingPathComponent("tarot-\(Int(Date().timeIntervalSince1970)).png")
            try? png.write(to: url)
            for s in NSScreen.screens { try? NSWorkspace.shared.setDesktopImageURL(url, for: s, options: [:]) }
        }
    }
}

struct TarotMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var flipped = false
    @State private var card = TarotCard.daily
    var body: some View {
        HStack(spacing: 20) {
            ZStack {
                if flipped {
                    TarotCardView(card: card)
                } else {
                    RoundedRectangle(cornerRadius: 12).fill(LinearGradient(colors: [.indigo, .black], startPoint: .top, endPoint: .bottom))
                        .overlay(Image(systemName: "sparkles").font(.largeTitle))
                }
            }
            .frame(width: 110, height: 170)
            .rotation3DEffect(.degrees(flipped ? 0 : 180), axis: (0, 1, 0))
            .onTapGesture { withAnimation(.spring(duration: 0.6)) { flipped = true } }
            VStack(alignment: .leading, spacing: 8) {
                if flipped {
                    Text(card.name).font(.title3.bold())
                    Text(card.meaning).font(.callout).frame(width: 200, alignment: .leading)
                    Button("Accept your fate") { ctx.succeed(UnlockOutcome(tarotCard: card)) }.buttonStyle(CardButtonStyle(prominent: true))
                } else {
                    Text("Tap the card to reveal today's reading").font(.headline).frame(width: 200)
                }
            }
        }
        .onAppear { if !ctx.store.pBool(.tarot, "daily", true) { card = TarotCard.deck.randomElement()! } }
    }
}

// MARK: - Coin flip

struct CoinMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var angle = 0.0
    @State private var result: Bool?
    @State private var flipping = false
    var body: some View {
        VStack(spacing: 10) {
            Circle().fill(LinearGradient(colors: [.yellow, .orange], startPoint: .top, endPoint: .bottom)).frame(width: 90)
                .overlay(Text(result == nil ? "?" : result! ? "H" : "T").font(.largeTitle.bold()).foregroundStyle(.brown))
                .rotation3DEffect(.degrees(angle), axis: (1, 0, 0))
            Text("Call it!").font(.headline)
            HStack {
                Button("Heads") { flip(true) }
                Button("Tails") { flip(false) }
            }.buttonStyle(CardButtonStyle(prominent: true)).disabled(flipping)
        }
    }
    private func flip(_ call: Bool) {
        flipping = true
        result = nil
        let r = Bool.random()
        withAnimation(.easeOut(duration: 1.2)) { angle += 360 * 6 }
        ctx.later(1.2) {
            result = r; flipping = false
            if r == call { ctx.succeed() } else { ctx.fail("It was \(r ? "heads" : "tails"). Again!", attempt: false) }
        }
    }
}

// MARK: - Fortune cookie

struct FortuneMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var cracked = false
    @State private var fortune = ""
    static let fortunes = [
        "You will find a bug where you least expect it.", "A clean desktop brings a clear mind.", "Your next commit will be legendary.",
        "Hydrate. Your future self is thirsty.", "Today, the Wi-Fi will be on your side.", "An unexpected meeting will be cancelled. Rejoice.",
        "You are one keyboard shortcut away from greatness.", "The answer is in the documentation. Sadly.", "Good things come to those who restart.",
        "Someone admires your font choices.", "Back up your files. The cookie insists.", "Lucky numbers: 4, 8, 15, 16, 23, 42.",
    ]
    var body: some View {
        VStack(spacing: 12) {
            Text(cracked ? "🥠✨" : "🥠").font(.system(size: 70)).scaleEffect(cracked ? 1.2 : 1)
                .onTapGesture {
                    withAnimation(.spring) { cracked = true }
                    fortune = FortuneMethod.fortunes.randomElement()!
                    Synth.shared.play([Note(freq: 300, dur: 0.08, wave: .noise, vol: 0.4)])
                }
            if cracked {
                Text("“\(fortune)”").font(.system(.headline, design: .serif)).multilineTextAlignment(.center).frame(maxWidth: 340)
                    .padding(8).background(Color.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 4)).foregroundStyle(.black)
                Button("Enter") { ctx.succeed() }.buttonStyle(CardButtonStyle(prominent: true))
            } else { Text("Crack the cookie").font(.caption) }
        }
    }
}

// MARK: - Conditional passwords

struct WeatherMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @ObservedObject private var weather = WeatherService.shared
    private let options = WeatherService.conditions.filter { $0 != "unknown" }
    var body: some View {
        VStack(spacing: 12) {
            Text("What's the weather like?").font(.title3.weight(.semibold))
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                ForEach(0..<2, id: \.self) { r in
                    GridRow {
                        ForEach(options[(r * 3)..<min(options.count, r * 3 + 3)], id: \.self) { c in
                            Button { pick(c) } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: WeatherService.icon(c)).font(.system(size: 30)).symbolRenderingMode(.multicolor)
                                    Text(c.capitalized).font(.callout.weight(.medium))
                                }
                                .frame(width: 92, height: 78)
                                .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.hit)
                        }
                    }
                }
            }
        }
        .onAppear { weather.refresh() }
    }
    private func pick(_ c: String) {
        Synth.shared.click()
        if weather.condition == "unknown" || weather.condition == c { ctx.succeed() } else { ctx.fail("Look outside again") }
    }
}

enum DynamicPins {
    static func timeCodes() -> [String] {
        let off = SettingsStore.shared.pInt(.timePin, "offset", 0)
        let reverse = SettingsStore.shared.pBool(.timePin, "reverse", false)
        let twelve = SettingsStore.shared.pBool(.timePin, "twelveHour", false)
        return [-1, 0, 1].map { slack in
            let d = Date().addingTimeInterval(Double((off + slack) * 60))
            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
            var h = c.hour ?? 0
            if twelve { h = h % 12 == 0 ? 12 : h % 12 }
            let s = String(format: "%02d%02d", h, c.minute ?? 0)
            return reverse ? String(s.reversed()) : s
        }
    }

    static func batteryCode() -> String {
        let pct = SystemInfo.batteryPercent ?? 100
        let mult = SettingsStore.shared.pDouble(.batteryPin, "multiplier", 2)
        let add = SettingsStore.shared.pInt(.batteryPin, "add", 0)
        return String(Int((Double(pct) * mult).rounded()) + add)
    }
}

struct TimePinMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    var body: some View {
        CodeEntry(length: 4, prompt: "Enter the time PIN") { c in
            if DynamicPins.timeCodes().contains(c) { ctx.succeed() } else { ctx.fail("Wrong time PIN") }
        }
    }
}

struct BatteryPinMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    var body: some View {
        CodeEntry(length: nil, maxLength: 6, prompt: "Enter the battery PIN") { c in
            if c == DynamicPins.batteryCode() { ctx.succeed() } else { ctx.fail("Wrong battery PIN") }
        }
    }
}

struct MoonMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    @State private var order = Array(0..<8).shuffled()
    var body: some View {
        VStack(spacing: 10) {
            Text("What phase is the moon tonight?").font(.headline)
            HStack(spacing: 6) {
                ForEach(order, id: \.self) { i in
                    Button {
                        if i == Moon.phaseIndex() { ctx.succeed() } else { ctx.fail("Not quite — look outside 🔭"); order.shuffle() }
                    } label: { Text(Moon.emoji[i]).font(.system(size: 34)) }
                        .buttonStyle(.hit).help(Moon.names[i])
                }
            }
        }
    }
}
