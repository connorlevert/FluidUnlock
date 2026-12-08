import SwiftUI

/// Base for tiny canvas games. State lives in a plain class and is stepped from a TimelineView.
class GameModel {
    var size = CGSize(width: 340, height: 200)
    var last: Date?
    var won = false
    var lost = false
    var mouse: CGPoint?
    var clicked = false
    var status = ""
    var reported = false

    func tick(_ now: Date) {
        let dt = min(0.05, last.map { now.timeIntervalSince($0) } ?? 0)
        last = now
        if !won && !lost { step(dt) }
        clicked = false
    }
    func step(_ dt: Double) {}
    func draw(_ c: inout GraphicsContext, _ accent: Color) {}
    func key(_ code: UInt16) {}
    func reset() {}
}

struct GameHost: View {
    var hint: String
    var make: () -> GameModel
    @State private var model: GameModel?

    var body: some View {
        if let model { GameStage(model: model, hint: hint) } else { Color.clear.onAppear { model = make() } }
    }
}

struct GameStage: View {
    let model: GameModel
    var hint: String
    @EnvironmentObject var ctx: ChallengeContext
    @Environment(\.theme) var theme
    @State private var started = false

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                TimelineView(.animation(paused: !started)) { tl in
                    Canvas { c, _ in
                        model.tick(tl.date)
                        model.draw(&c, theme.accent)
                        c.draw(Text(model.status).font(.caption.bold()).foregroundColor(.white), at: CGPoint(x: model.size.width / 2, y: 12))
                        if model.won && !model.reported { model.reported = true; DispatchQueue.main.async { ctx.succeed() } }
                        if model.lost && !model.reported {
                            model.reported = true
                            DispatchQueue.main.async {
                                ctx.fail("Game over – try again", attempt: false)
                                ctx.later(1.2) { model.reset(); model.reported = false }
                            }
                        }
                    }
                }
                if !started {
                    Button("▶︎ Start") { started = true; model.last = nil }.buttonStyle(CardButtonStyle(prominent: true))
                }
            }
            .frame(width: model.size.width, height: model.size.height)
            .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .onContinuousHover { phase in if case .active(let p) = phase { model.mouse = p } }
            .gesture(DragGesture(minimumDistance: 0).onChanged { model.mouse = $0.location }.onEnded { _ in model.clicked = true })
            .background(KeyCatcher { e in model.key(e.keyCode) })
            Text(hint).font(.caption).opacity(0.7)
        }
    }
}

// MARK: Pong

final class PongGame: GameModel {
    var ball = CGPoint(x: 170, y: 100), vel = CGVector(dx: 160, dy: 90)
    var you: CGFloat = 100, ai: CGFloat = 100
    var sYou = 0, sAI = 0
    let paddleH: CGFloat = 46
    let target: Int
    init(target: Int) { self.target = target; super.init(); reset() }
    override func reset() { sYou = 0; sAI = 0; won = false; lost = false; serve(1) }
    func serve(_ dir: CGFloat) { ball = CGPoint(x: size.width / 2, y: size.height / 2); vel = CGVector(dx: 170 * dir, dy: CGFloat.random(in: -110...110)) }
    override func step(_ dt: Double) {
        if let m = mouse { you = min(max(m.y, paddleH / 2), size.height - paddleH / 2) }
        ai += max(-130 * dt, min(130 * dt, ball.y - ai))
        ball.x += vel.dx * dt; ball.y += vel.dy * dt
        if ball.y < 5 || ball.y > size.height - 5 { vel.dy *= -1; ball.y = min(max(ball.y, 5), size.height - 5) }
        if ball.x < 18, abs(ball.y - you) < paddleH / 2 + 5, vel.dx < 0 { vel.dx = -vel.dx * 1.07; vel.dy += (ball.y - you) * 4; Synth.shared.click() }
        if ball.x > size.width - 18, abs(ball.y - ai) < paddleH / 2 + 5, vel.dx > 0 { vel.dx = -vel.dx * 1.05; Synth.shared.click() }
        if ball.x < 0 { sAI += 1; serve(1) }
        if ball.x > size.width { sYou += 1; serve(-1) }
        status = "\(sYou) : \(sAI)"
        if sYou >= target { won = true }
        if sAI >= target { lost = true }
    }
    override func draw(_ c: inout GraphicsContext, _ accent: Color) {
        c.fill(Path(CGRect(x: 6, y: you - paddleH / 2, width: 8, height: paddleH)), with: .color(accent))
        c.fill(Path(CGRect(x: size.width - 14, y: ai - paddleH / 2, width: 8, height: paddleH)), with: .color(.white))
        c.fill(Path(ellipseIn: CGRect(x: ball.x - 5, y: ball.y - 5, width: 10, height: 10)), with: .color(.white))
    }
}

// MARK: Flappy

final class FlappyGame: GameModel {
    var y: CGFloat = 100, vy: CGFloat = 0
    var pipes: [(x: CGFloat, gap: CGFloat, passed: Bool)] = []
    var score = 0
    let target: Int
    init(target: Int) { self.target = target; super.init(); reset() }
    override func reset() { y = 100; vy = 0; score = 0; won = false; lost = false; pipes = [(360, 100, false), (540, 80, false), (720, 120, false)] }
    override func key(_ code: UInt16) { if code == 49 || code == 126 { vy = -210 } }
    override func step(_ dt: Double) {
        if clicked { vy = -210 }
        vy += 520 * dt
        y += vy * dt
        for i in pipes.indices {
            pipes[i].x -= 110 * dt
            if !pipes[i].passed, pipes[i].x < 60 { pipes[i].passed = true; score += 1; Synth.shared.click() }
            if abs(pipes[i].x - 70) < 22, abs(y - pipes[i].gap) > 38 { lost = true }
        }
        if let f = pipes.first, f.x < -30 { pipes.removeFirst(); pipes.append((pipes.last!.x + 180, CGFloat.random(in: 55...145), false)) }
        if y > size.height || y < 0 { lost = true }
        status = "\(score) / \(target)"
        if score >= target { won = true }
    }
    override func draw(_ c: inout GraphicsContext, _ accent: Color) {
        for p in pipes {
            c.fill(Path(CGRect(x: p.x - 16, y: 0, width: 32, height: p.gap - 40)), with: .color(.green))
            c.fill(Path(CGRect(x: p.x - 16, y: p.gap + 40, width: 32, height: size.height)), with: .color(.green))
        }
        c.fill(Path(ellipseIn: CGRect(x: 60, y: y - 9, width: 20, height: 18)), with: .color(.yellow))
        c.fill(Path(ellipseIn: CGRect(x: 73, y: y - 5, width: 4, height: 4)), with: .color(.black))
    }
}

// MARK: Snake

final class SnakeGame: GameModel {
    let cell: CGFloat = 14
    var body: [(Int, Int)] = []
    var dir = (1, 0), pendingDir = (1, 0)
    var food = (10, 5)
    var acc = 0.0
    var eaten = 0
    let target: Int
    var cols: Int { Int(size.width / cell) }
    var rows: Int { Int(size.height / cell) }
    init(target: Int) { self.target = target; super.init(); reset() }
    override func reset() { body = [(5, 7), (4, 7), (3, 7)]; dir = (1, 0); pendingDir = dir; eaten = 0; won = false; lost = false; placeFood() }
    func placeFood() { repeat { food = (Int.random(in: 1..<cols - 1), Int.random(in: 1..<rows - 1)) } while body.contains { $0 == food } }
    override func key(_ code: UInt16) {
        switch code {
        case 126 where dir.1 == 0: pendingDir = (0, -1)
        case 125 where dir.1 == 0: pendingDir = (0, 1)
        case 123 where dir.0 == 0: pendingDir = (-1, 0)
        case 124 where dir.0 == 0: pendingDir = (1, 0)
        default: break
        }
    }
    override func step(_ dt: Double) {
        if clicked, let m = mouse, let h = body.first {
            // click steers toward the click point
            let dx = m.x / cell - CGFloat(h.0), dy = m.y / cell - CGFloat(h.1)
            if abs(dx) > abs(dy) { if dir.0 == 0 { pendingDir = (dx > 0 ? 1 : -1, 0) } } else if dir.1 == 0 { pendingDir = (0, dy > 0 ? 1 : -1) }
        }
        acc += dt
        guard acc > 0.12 else { return }
        acc = 0
        dir = pendingDir
        let h = body[0]
        let n = (h.0 + dir.0, h.1 + dir.1)
        if n.0 < 0 || n.1 < 0 || n.0 >= cols || n.1 >= rows || body.contains(where: { $0 == n }) { lost = true; return }
        body.insert(n, at: 0)
        if n == food { eaten += 1; Synth.shared.click(); placeFood() } else { body.removeLast() }
        status = "🍎 \(eaten) / \(target)"
        if eaten >= target { won = true }
    }
    override func draw(_ c: inout GraphicsContext, _ accent: Color) {
        c.fill(Path(ellipseIn: CGRect(x: CGFloat(food.0) * cell, y: CGFloat(food.1) * cell, width: cell, height: cell)), with: .color(.red))
        for (i, s) in body.enumerated() {
            c.fill(Path(roundedRect: CGRect(x: CGFloat(s.0) * cell + 1, y: CGFloat(s.1) * cell + 1, width: cell - 2, height: cell - 2), cornerRadius: 3),
                   with: .color(i == 0 ? .white : accent))
        }
    }
}

// MARK: Space intruders

final class InvadersGame: GameModel {
    var ship: CGFloat = 170
    var bullets: [CGPoint] = []
    var bombs: [CGPoint] = []
    var aliens: [CGPoint] = []
    var dx: CGFloat = 30
    var cooldown = 0.0
    override init() { super.init(); reset() }
    override func reset() {
        won = false; lost = false; bullets = []; bombs = []; dx = 30
        aliens = (0..<3).flatMap { r in (0..<6).map { c in CGPoint(x: 50 + CGFloat(c) * 40, y: 30 + CGFloat(r) * 24) } }
    }
    override func key(_ code: UInt16) {
        if code == 123 { ship -= 18 }; if code == 124 { ship += 18 }
        if code == 49 { fire() }
    }
    func fire() { if cooldown <= 0 { bullets.append(CGPoint(x: ship, y: size.height - 24)); cooldown = 0.3; Synth.shared.play([Note(freq: 1200, dur: 0.04, wave: .square, vol: 0.12)]) } }
    override func step(_ dt: Double) {
        if let m = mouse { ship = m.x }
        cooldown -= dt
        if clicked { fire() }
        let minX = aliens.map(\.x).min() ?? 0, maxX = aliens.map(\.x).max() ?? 0
        if (maxX > size.width - 15 && dx > 0) || (minX < 15 && dx < 0) { dx = -dx * 1.1; for i in aliens.indices { aliens[i].y += 8 } }
        for i in aliens.indices { aliens[i].x += dx * dt }
        for i in bullets.indices { bullets[i].y -= 260 * dt }
        for i in bombs.indices { bombs[i].y += 120 * dt }
        if Double.random(in: 0...1) < dt * 1.2, let a = aliens.randomElement() { bombs.append(a) }
        bullets.removeAll { b in
            if let k = aliens.firstIndex(where: { abs($0.x - b.x) < 13 && abs($0.y - b.y) < 10 }) { aliens.remove(at: k); return true }
            return b.y < 0
        }
        bombs.removeAll { $0.y > size.height }
        if bombs.contains(where: { abs($0.x - ship) < 14 && $0.y > size.height - 24 }) { lost = true }
        if aliens.contains(where: { $0.y > size.height - 34 }) { lost = true }
        status = "👾 \(aliens.count) left"
        if aliens.isEmpty { won = true }
    }
    override func draw(_ c: inout GraphicsContext, _ accent: Color) {
        for a in aliens { c.draw(Text("👾").font(.system(size: 16)), at: a) }
        for b in bullets { c.fill(Path(CGRect(x: b.x - 1, y: b.y - 5, width: 2, height: 10)), with: .color(.white)) }
        for b in bombs { c.fill(Path(ellipseIn: CGRect(x: b.x - 3, y: b.y - 3, width: 6, height: 6)), with: .color(.red)) }
        var tri = Path()
        tri.move(to: CGPoint(x: ship, y: size.height - 26)); tri.addLine(to: CGPoint(x: ship - 12, y: size.height - 8)); tri.addLine(to: CGPoint(x: ship + 12, y: size.height - 8))
        c.fill(tri, with: .color(accent))
    }
}

// MARK: Whack-a-mole

final class WhackGame: GameModel {
    var holes: [CGPoint] = []
    var active: Int?
    var activeUntil = 0.0
    var time = 0.0
    var hits = 0
    let target: Int
    let limit = 20.0
    init(target: Int) {
        self.target = target
        super.init()
        holes = (0..<2).flatMap { r in (0..<4).map { c in CGPoint(x: 55 + CGFloat(c) * 77, y: 70 + CGFloat(r) * 80) } }
        reset()
    }
    override func reset() { hits = 0; time = 0; active = nil; won = false; lost = false }
    override func step(_ dt: Double) {
        time += dt
        if clicked, let m = mouse, let a = active, hypot(m.x - holes[a].x, m.y - holes[a].y) < 30 {
            hits += 1; active = nil; Synth.shared.play([Note(freq: 200, dur: 0.06, wave: .noise, vol: 0.4)])
        }
        if active == nil || time > activeUntil { active = Int.random(in: 0..<holes.count); activeUntil = time + max(0.55, 1.2 - Double(hits) * 0.05) }
        status = "🔨 \(hits)/\(target) · \(Int(limit - time))s"
        if hits >= target { won = true }
        if time > limit { lost = true }
    }
    override func draw(_ c: inout GraphicsContext, _ accent: Color) {
        for (i, h) in holes.enumerated() {
            c.fill(Path(ellipseIn: CGRect(x: h.x - 26, y: h.y + 4, width: 52, height: 16)), with: .color(.black))
            if i == active { c.draw(Text("🐹").font(.system(size: 34)), at: CGPoint(x: h.x, y: h.y - 4)) }
        }
    }
}

// MARK: Views

struct PongMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    var body: some View { GameHost(hint: "Move the mouse to control your paddle") { PongGame(target: ctx.store.pInt(.pong, "target", 3)) } }
}
struct FlappyMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    var body: some View { GameHost(hint: "Click or press space to flap") { FlappyGame(target: ctx.store.pInt(.flappy, "target", 5)) } }
}
struct SnakeMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    var body: some View { GameHost(hint: "Arrow keys, or click where to turn") { SnakeGame(target: ctx.store.pInt(.snake, "target", 5)) } }
}
struct InvadersMethod: View {
    var body: some View { GameHost(hint: "Mouse to move, click to fire") { InvadersGame() } }
}
struct WhackMethod: View {
    @EnvironmentObject var ctx: ChallengeContext
    var body: some View { GameHost(hint: "Click the moles!") { WhackGame(target: ctx.store.pInt(.whackAMole, "target", 10)) } }
}
