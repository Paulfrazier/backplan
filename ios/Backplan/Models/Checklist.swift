import Foundation

/// A reusable routine you clear each time (Leaving the house, Gym…).
/// Shape mirrors the web `backplan:checklists` record exactly.
struct Checklist: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var name: String
    var glyph: String
    var items: [ChecklistItem] = []
    var run: ChecklistRun?
    var lastCleared: Date?
    var timesCleared: Int = 0
    /// Optional time of day it's for, "HH:mm" (Leaving the house at 8:15).
    /// Shows on the card, floats it to Up next, and fires a daily reminder.
    var at: String?
    /// How long the whole list takes, when you'd rather not time each item.
    /// Wins over the items' sum.
    var minutes: Int?

    /// KEEP IN SYNC with the web clItemMinutes / clMinutes / clMinutesLeft.
    var itemMinutes: Int { items.reduce(0) { $0 + ($1.minutes ?? 0) } }
    var totalMinutes: Int { minutes ?? itemMinutes }
    var minutesLeft: Int {
        let open = items.filter { run?.checked[$0.id] == nil }
        if let minutes {
            // One number for the list: what's left is its share of unticked items.
            return items.isEmpty ? minutes : Int((Double(minutes) * Double(open.count) / Double(items.count)).rounded())
        }
        return open.reduce(0) { $0 + ($1.minutes ?? 0) }
    }

    /// A run left alone this long is a new occasion.
    static let staleAfter: TimeInterval = 3 * 3600

    var isComplete: Bool {
        guard let run, !items.isEmpty else { return false }
        return items.allSatisfy { run.checked[$0.id] != nil }
    }
    var checkedCount: Int {
        guard let run else { return 0 }
        return items.filter { run.checked[$0.id] != nil }.count
    }
    /// Unchecked first (list order), then checked in the order they were ticked.
    var orderedItems: [ChecklistItem] {
        guard let run else { return items }
        let open = items.filter { run.checked[$0.id] == nil }
        let done = items.filter { run.checked[$0.id] != nil }
            .sorted { (run.checked[$0.id] ?? .distantPast) < (run.checked[$1.id] ?? .distantPast) }
        return open + done
    }
    /// When the run finished: the latest tick, if every item is ticked.
    var completedAt: Date? { isComplete ? (run?.clearedAt ?? run?.checked.values.max()) : nil }

    /// The status line on the list card.
    func statusLine(now: Date = Date(), calendar: Calendar = .current) -> String {
        if run != nil, !isComplete, !items.isEmpty {
            return "\(checkedCount) of \(items.count) done"
        }
        if let last = lastCleared {
            let d = LocalDay.days(from: last, to: now, calendar: calendar)
            if d == 0 { return "Cleared " + last.formatted(date: .omitted, time: .shortened) }
            if d == 1 { return "Cleared yesterday" }
            return "Cleared " + last.formatted(.dateTime.weekday(.abbreviated).day())
        }
        return "Not run yet"
    }
}

struct ChecklistItem: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var text: String
    /// Optional: how long this item takes, in whole minutes.
    var minutes: Int?
}

struct ChecklistRun: Codable, Equatable {
    var startedAt: Date
    /// Item id -> when it was ticked.
    var checked: [String: Date] = [:]
    /// Set once, on the tick that first completes the list; nil until then.
    var clearedAt: Date?
}

enum ChecklistStarters {
    static func make() -> [Checklist] {
        func c(_ glyph: String, _ name: String, _ items: [String]) -> Checklist {
            Checklist(name: name, glyph: glyph, items: items.map { ChecklistItem(text: $0) })
        }
        return [
            c("🚪", "Leaving the house", ["Keys", "Wallet", "Phone", "Headphones", "Water bottle", "Stove off", "Lights off", "Lock the door"]),
            c("🏋️", "Gym", ["Shoes", "Water bottle", "Towel", "Headphones", "Lock", "Membership card / app"]),
            c("🌙", "Before bed", ["Phone on charger", "Alarm set", "Meds", "Doors locked", "Tomorrow's clothes out"]),
            c("🧳", "Overnight trip", ["Charger", "Toothbrush", "Meds", "Clothes", "Glasses / contacts", "ID"]),
        ]
    }
}

/// ISO-8601 with milliseconds (what the web writes), tolerant of none on read.
enum BPJSON {
    private static func fmt(_ frac: Bool) -> ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        f.formatOptions = frac ? [.withInternetDateTime, .withFractionalSeconds] : [.withInternetDateTime]
        return f
    }
    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .custom { d, enc in
            var c = enc.singleValueContainer()
            try c.encode(fmt(true).string(from: d))
        }
        return e
    }
    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            if let v = fmt(true).date(from: s) ?? fmt(false).date(from: s) { return v }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "bad date \(s)"))
        }
        return d
    }
}
