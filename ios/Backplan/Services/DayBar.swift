import Foundation

/// The waking day, to scale: what's taken, what's travel, what's left. Counted
/// a minute at a time, so overlapping blocks are never counted twice.
/// KEEP IN SYNC with the web `computeDayBar`.
struct DayBar {
    struct Segment: Identifiable {
        let id: Int
        let blockID: UUID
        let index: Int
        let travel: Bool
        let name: String
        /// Clock minutes from the Day's own midnight.
        let start: Int
        let end: Int
        let over: Bool
    }

    static let fromKey = "backplan.dayFrom"
    static let toKey = "backplan.dayTo"
    static let defaultFrom = 8 * 60
    static let defaultTo = 21 * 60

    let from: Int
    let to: Int
    /// What's drawn: the waking day, stretched if something sticks out.
    let lo: Int
    let hi: Int
    let segments: [Segment]
    private(set) var taken = 0
    private(set) var travel = 0
    private(set) var free = 0
    private(set) var longest = 0
    private(set) var longestAt = 0

    var percent: Int { Int((Double(to - from - free) / Double(to - from) * 100).rounded()) }

    /// Negative the evening before, past 1440 the morning after.
    static func minute(_ d: Date, dayStart: Date, calendar: Calendar = .current) -> Int {
        let days = calendar.dateComponents([.day], from: dayStart, to: calendar.startOfDay(for: d)).day ?? 0
        let c = calendar.dateComponents([.hour, .minute], from: d)
        return days * 1440 + (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    init(_ r: DayResult, dayStart: Date, from: Int = defaultFrom, to: Int = defaultTo) {
        let to = to <= from ? to + 1440 : to   // up past midnight
        var segs: [Segment] = []
        func add(_ it: DayItem, _ travel: Bool, _ name: String, _ start: Date, _ mins: Int) {
            guard mins > 0 else { return }
            let s = Self.minute(start, dayStart: dayStart)
            segs.append(Segment(id: segs.count, blockID: it.id, index: it.index, travel: travel, name: name,
                                start: s, end: s + mins, over: it.over))
        }
        for it in r.items {
            let trimmed = it.block.name.trimmingCharacters(in: .whitespaces)
            let name = trimmed.isEmpty ? "Block" : trimmed
            if let leg = it.leg { add(it, true, "\(leg.mode.label) to \(leg.to.label)", leg.start, leg.minutes) }
            guard let comp = it.comp else { add(it, false, name, it.start, it.minutes); continue }
            // A plan-block: its travel steps are travel, runs of the rest are it.
            var runAt = 0, run = 0
            func at(_ offset: Int) -> Date { it.start.addingTimeInterval(TimeInterval(offset * 60)) }
            for row in comp.rows {
                if row.leg != nil {
                    add(it, false, name, at(runAt), run)
                    run = 0
                    add(it, true, row.name, at(row.offset), row.minutes)
                } else {
                    if run == 0 { runAt = row.offset }
                    run += row.minutes
                }
            }
            add(it, false, name, at(runAt), run)
        }
        func hourDown(_ m: Int) -> Int { Int((Double(m) / 60).rounded(.down)) * 60 }
        func hourUp(_ m: Int) -> Int { Int((Double(m) / 60).rounded(.up)) * 60 }
        let lo = max(-1440, min(from, segs.map { hourDown($0.start) }.min() ?? from))
        let hi = min(2880, max(to, segs.map { hourUp($0.end) }.max() ?? to))
        self.from = from
        self.to = to
        self.lo = lo
        self.hi = hi
        self.segments = segs
        self.longestAt = from

        var at = [UInt8](repeating: 0, count: hi - lo)   // 0 free, 1 travel, 2 doing
        for s in segs {
            let a = max(lo, s.start), b = min(hi, s.end)
            guard a < b else { continue }
            for k in a..<b { at[k - lo] = max(at[k - lo], s.travel ? 1 : 2) }
        }
        var run = 0
        for k in lo..<hi {
            let v = at[k - lo]
            if v > 0 { taken += 1 }
            if v == 1 { travel += 1 }
            guard k >= from, k < to else { continue }
            if v > 0 { run = 0; continue }
            free += 1
            run += 1
            if run > longest { longest = run; longestAt = k - run + 1 }
        }
    }

    static func clock(_ minute: Int) -> String {
        let m = ((minute % 1440) + 1440) % 1440
        return String(format: "%d:%02d %@", (m / 60) % 12 == 0 ? 12 : (m / 60) % 12, m % 60, m < 720 ? "AM" : "PM")
    }

    /// "23% of your day · 1 hr of it travel · longest free stretch …"
    var note: String? {
        guard taken > 0 else { return nil }
        var bits = ["\(percent)% of your day"]
        if travel > 0 { bits.append("\(Fmt.duration(travel)) of it travel") }
        if longest > 0 {
            bits.append("longest free stretch \(Fmt.duration(longest)), \(Self.clock(longestAt))–\(Self.clock(longestAt + longest))")
        }
        return bits.joined(separator: " · ")
    }
}
