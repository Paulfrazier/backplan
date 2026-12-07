import Foundation

/// The To-do score. HAND-MIRRORED with the web `todoScore` — keep constants identical.
enum TodoRanker {
    struct Scored: Equatable {
        var score: Int
        var reason: String?
    }

    static func score(_ t: Todo, now: Date = Date(), calendar: Calendar = .current) -> Scored {
        let imp = [0, 20, 50][max(0, min(2, t.importance))]
        var duePts = 0
        var dueDays = 0
        if let due = t.due, let dd = LocalDay.start(due, calendar: calendar) {
            let d = LocalDay.days(from: now, to: dd, calendar: calendar)
            dueDays = d
            if d < 0 { duePts = min(80, 60 + 5 * (-d)) }
            else if d == 0 { duePts = 50 }
            else if d == 1 { duePts = 30 }
            else if d <= 3 { duePts = 20 }
            else if d <= 7 { duePts = 10 }
        }
        let ageDays = LocalDay.days(from: t.createdAt, to: now, calendar: calendar)
        let age = min(20, 2 * ageDays)
        let quick = t.quick ? 5 : 0
        let total = imp + duePts + age + quick
        if total == 0 { return Scored(score: 0, reason: nil) }

        // Biggest contributor; ties go due, imp, age, quick.
        let parts: [(Int, String)] = [
            (duePts, dueLabel(dueDays, due: t.due, calendar: calendar)),
            (imp, t.importance == 2 ? "Must do" : "Should do"),
            (age, "Waiting \(ageDays) days"),
            (quick, "Quick win"),
        ]
        var best = parts[0]
        for p in parts.dropFirst() where p.0 > best.0 { best = p }
        return Scored(score: total, reason: best.0 > 0 ? best.1 : nil)
    }

    /// "Overdue 2 days" / "Due today" / "Due tomorrow" / "Due Fri" / "Due Dec 14".
    static func dueLabel(_ d: Int, due: String?, calendar: Calendar = .current) -> String {
        if d < 0 { return "Overdue \(-d) day\(d == -1 ? "" : "s")" }
        if d == 0 { return "Due today" }
        if d == 1 { return "Due tomorrow" }
        if let due, let date = LocalDay.start(due, calendar: calendar) {
            if d <= 7 { return "Due " + date.formatted(.dateTime.weekday(.abbreviated)) }
            return "Due " + date.formatted(.dateTime.month(.abbreviated).day())
        }
        return "Due"
    }

    static func dueLabel(for t: Todo, now: Date = Date(), calendar: Calendar = .current) -> String? {
        guard let due = t.due, let dd = LocalDay.start(due, calendar: calendar) else { return nil }
        return dueLabel(LocalDay.days(from: now, to: dd, calendar: calendar), due: due, calendar: calendar)
    }

    /// Open (not done, not snoozed) todos: score desc, earlier due first (nil last), older first.
    static func ranked(_ todos: [Todo], now: Date = Date(), calendar: Calendar = .current) -> [(todo: Todo, scored: Scored)] {
        let today = LocalDay.key(now, calendar: calendar)
        let open = todos
            .filter { $0.doneAt == nil && !$0.isSnoozed(today: today) }
            .map { (todo: $0, scored: score($0, now: now, calendar: calendar)) }
        return open.sorted { a, b in
            if a.scored.score != b.scored.score { return a.scored.score > b.scored.score }
            if a.todo.due != b.todo.due {
                guard let x = a.todo.due else { return false }
                guard let y = b.todo.due else { return true }
                return x < y
            }
            return a.todo.createdAt < b.todo.createdAt
        }
    }

    /// "This weekend": the next Saturday, or today if it is Saturday.
    static func weekendKey(now: Date = Date(), calendar: Calendar = .current) -> String {
        let wd = calendar.component(.weekday, from: now) // 1 = Sunday … 7 = Saturday
        let add = (7 - wd + 7) % 7
        return dayKey(offset: add, now: now, calendar: calendar)
    }
    static func dayKey(offset: Int, now: Date = Date(), calendar: Calendar = .current) -> String {
        LocalDay.key(calendar.date(byAdding: .day, value: offset, to: now) ?? now, calendar: calendar)
    }
}
