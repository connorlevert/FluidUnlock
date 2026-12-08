import Foundation

struct UnlockEvent: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var method: String
    var success: Bool
    var note = ""
}

final class StatsStore: ObservableObject {
    static let shared = StatsStore()
    @Published private(set) var events: [UnlockEvent] = []
    private let url = Paths.support.appendingPathComponent("stats.json")

    private init() {
        if let d = try? Data(contentsOf: url), let e = try? JSONDecoder().decode([UnlockEvent].self, from: d) { events = e }
    }

    func record(_ method: String, success: Bool, note: String = "") {
        onMain {
            self.events.append(UnlockEvent(method: method, success: success, note: note))
            if self.events.count > 5000 { self.events.removeFirst(self.events.count - 5000) }
            if let d = try? JSONEncoder().encode(self.events) { try? d.write(to: self.url, options: .atomic) }
        }
    }

    func clear() {
        events = []
        try? FileManager.default.removeItem(at: url)
    }

    var unlocksToday: Int {
        events.filter { $0.success && Calendar.current.isDateInToday($0.date) }.count
    }

    var failuresToday: Int {
        events.filter { !$0.success && Calendar.current.isDateInToday($0.date) }.count
    }

    var favouriteMethod: String? {
        let counts = Dictionary(grouping: events.filter(\.success), by: \.method).mapValues(\.count)
        return counts.max { $0.value < $1.value }?.key
    }

    func perDay(_ days: Int) -> [(Date, Int, Int)] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (0..<days).reversed().map { off in
            let day = cal.date(byAdding: .day, value: -off, to: today)!
            let evs = events.filter { cal.isDate($0.date, inSameDayAs: day) }
            return (day, evs.filter(\.success).count, evs.filter { !$0.success }.count)
        }
    }

    var methodBreakdown: [(String, Int)] {
        Dictionary(grouping: events.filter(\.success), by: \.method).mapValues(\.count).sorted { $0.value > $1.value }
    }

    // MARK: Menu bar summary

    var unlocksThisWeek: Int {
        let start = Calendar.current.date(byAdding: .day, value: -6, to: Calendar.current.startOfDay(for: Date()))!
        return events.filter { $0.success && $0.date >= start }.count
    }
    var unlocksAllTime: Int { events.filter(\.success).count }
    var successRate: Int? {
        events.isEmpty ? nil : Int((Double(unlocksAllTime) / Double(events.count) * 100).rounded())
    }
    /// Most-used FluidUnlock method (manual macOS unlocks don't count).
    var favouriteFluidMethod: (String, Int)? {
        methodBreakdown.first { $0.0 != "System (manual)" }
    }
    var lastUnlock: UnlockEvent? { events.last(where: \.success) }
    /// Days in a row (ending today or yesterday) with at least one unlock.
    var streak: Int {
        let cal = Calendar.current
        let days = Set(events.filter(\.success).map { cal.startOfDay(for: $0.date) })
        var day = cal.startOfDay(for: Date())
        if !days.contains(day) { day = cal.date(byAdding: .day, value: -1, to: day)! }
        var n = 0
        while days.contains(day) { n += 1; day = cal.date(byAdding: .day, value: -1, to: day)! }
        return n
    }
}
