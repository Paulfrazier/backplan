import Foundation

/// "climbing 10-12, lunch 12:30 45m, pick up kids 3pm" → things for the Day.
///
/// Port of the web `parseDayLine`. KEEP IN SYNC with index.html; both run the
/// same cases (`-BPSelfCheck`, section 5d).
enum DayLine {
    struct Entry: Equatable {
        var name: String
        /// Minutes from midnight when a time was given.
        var at: Int?
        var edge: PinEdge = .start
        var minutes: Int
        /// The length is ours, not the user's.
        var guessed: Bool

        var block: DayBlock {
            let hr = minutes >= 60 && minutes % 30 == 0
            return DayBlock(name: name, duration: hr ? Double(minutes) / 60 : Double(minutes), unit: hr ? .hr : .min,
                            at: at.map { String(format: "%02d:%02d", $0 / 60, $0 % 60) }, edge: edge)
        }
    }

    // MARK: Patterns

    private static let time = #"(\d{1,2})(?::(\d{2}))?(?:\s*([ap])\.?m\.?|([ap]))?(?![\w:])"#
    private static let range = rx(#"(?<![\w:.])"# + time + #"\s*(?:-|–|—|\bto\b|\buntil\b|\btill?\b)\s*"# + time)
    private static let by = rx(#"\b(?:by|before|until|till?)\s+"# + time)
    private static let atTime = rx(#"(?:\b(?:at|from|around|about)\s+|@\s*)"# + time)
    private static let any = rx(#"(?<![\w:.])"# + time)
    private static let hourMin = rx(#"(?<![\w:.])(?:\d+\s*-\s*)?(\d+(?:\.\d+)?)\s*(?:hours?|hrs?|h)(?:\s*(\d{1,2})\s*(?:minutes?|mins?|m)?(?![\w:]))?(?![a-z])"#)
    private static let mins = rx(#"(?<![\w:.])(?:\d+\s*-\s*)?(\d+)\s*(?:minutes?|mins?|m)(?![a-z])"#)
    private static let hourAndHalf = rx(#"\b(?:an hour and a half|hour and a half)\b"#)
    private static let halfHour = rx(#"\bhalf (?:an )?hour\b"#)
    private static let oneHour = rx(#"\b(?:an|one) hour\b"#)
    private static let splitter = rx(#"[,;\n]+|\bthen\b"#)
    private static let counting = rx(#"\b(?:for|with)\s*$"#)
    private static let amWords = rx(#"breakfast|morning|sunrise"#)
    private static let pmWords = rx(#"dinner|supper|evening|tonight|bedtime"#)
    private static let guesses: [(NSRegularExpression, Int)] = [
        (rx(#"climb|gym|workout|dinner|supper|meeting|appointment|dentist|doctor"#), 60),
        (rx(#"focus"#), 90), (rx(#"coffee"#), 20),
        (rx(#"pick(?:ing)?[ -]?up|drop(?:ping)?[ -]?off|shower"#), 15),
    ]
    private static let trims: [NSRegularExpression] = [
        rx(#"^(?:and|also|at|from|for|by|around|about)\s+"#),
        rx(#"\s+(?:and|at|from|for|by|around|about|starting)$"#),
        rx(#"^(?:and|at|from|for|by|around|about)$"#),
        rx(#"^[\s\-–—:.@~()]+|[\s\-–—:.@~(]+$"#),
    ]

    private static func rx(_ p: String) -> NSRegularExpression {
        // Fixed patterns, all exercised by the self-check.
        try! NSRegularExpression(pattern: p, options: [.caseInsensitive])
    }

    private struct Match {
        let groups: [String?]
        let range: NSRange
        subscript(_ i: Int) -> String? { groups[i] }
    }
    private static func matches(_ r: NSRegularExpression, _ s: String) -> [Match] {
        let ns = s as NSString
        return r.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
            Match(groups: (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? nil : ns.substring(with: m.range(at: $0)) },
                  range: m.range)
        }
    }
    private static func first(_ r: NSRegularExpression, _ s: String) -> Match? { matches(r, s).first }
    private static func has(_ r: NSRegularExpression, _ s: String) -> Bool { first(r, s) != nil }
    private static func replace(_ r: NSRegularExpression, _ s: String, _ with: String) -> String {
        r.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: with)
    }

    // MARK: Clock times

    private struct Clock { let t: Int; let sure: Bool; let typed: Bool }

    private static func clock(_ m: Match, _ i: Int) -> Clock? {
        guard let hs = m[i], let h = Int(hs) else { return nil }
        let min = m[i + 1].flatMap { Int($0) } ?? 0
        guard h <= 24, min <= 59 else { return nil }
        let mer = (1...12).contains(h) ? (m[i + 2] ?? m[i + 3] ?? "").lowercased() : ""
        let hour = mer.isEmpty ? h : h % 12 + (mer == "p" ? 12 : 0)
        // "14:00", "0:30" and "09:00" already say which half of the day.
        return Clock(t: hour * 60 + min, sure: !mer.isEmpty || h > 12 || h == 0 || (hs.count == 2 && hs.hasPrefix("0")),
                     typed: !mer.isEmpty || m[i + 1] != nil)
    }

    /// No am/pm typed: 7–11 is morning, 12–6 is afternoon, unless the words or
    /// the thing before it on the line say otherwise ("kids 3, dinner 7").
    private static func guess(_ c: Clock, _ text: String, _ prev: Int?) -> Int {
        if c.sure { return c.t }
        let am = c.t % 720, pm = am + 720
        if has(amWords, text), c.t < 720 { return am }
        if has(pmWords, text) { return pm }
        let t = am >= 420 ? am : pm
        if let prev, t < prev, pm >= prev { return pm }
        return t
    }

    private static func span(_ a: Clock, _ b: Clock, _ text: String, _ prev: Int?) -> (start: Int, minutes: Int) {
        let s: Int
        if !a.sure && b.sure {
            // "10-2pm": the latest start that is still before the end.
            let am = a.t % 720
            let end = b.t <= am ? b.t + 1440 : b.t
            s = am + 720 < end ? am + 720 : am
        } else {
            s = guess(a, text, prev)
        }
        let e: Int
        if b.sure {
            e = b.t <= s ? b.t + 1440 : b.t
        } else {
            e = [b.t % 720, b.t % 720 + 720, b.t % 720 + 1440].first { $0 > s } ?? s
        }
        return (s % 1440, e - s)
    }

    // MARK: Parsing

    static func parse(_ line: String) -> [Entry] {
        var out: [Entry] = []
        var prev: Int?
        for raw in replace(splitter, line, "\u{1}").components(separatedBy: "\u{1}") {
            var t = " " + raw.trimmingCharacters(in: .whitespacesAndNewlines) + " "
            t = replace(rx(#"\bnoon\b"#), t, "12:00pm")
            t = replace(rx(#"\bmidnight\b"#), t, "12:00am")
            var minutes: Int?
            var at: Int?
            var edge = PinEdge.start
            func cut(_ m: Match) { t = (t as NSString).replacingCharacters(in: m.range, with: " ") }

            if let m = first(hourAndHalf, t) { minutes = 90; cut(m) }
            else if let m = first(halfHour, t) { minutes = 30; cut(m) }
            else if let m = first(hourMin, t) {
                // Cap before Int(): a huge typed number must not trap.
                let h = min(Double(m[1] ?? "") ?? 0, 24)
                minutes = Int((h * 60).rounded()) + (m[2].flatMap { Int($0) } ?? 0)
                cut(m)
            }
            else if let m = first(mins, t) { minutes = Int(m[1] ?? "") ?? 1440; cut(m) }
            else if let m = first(oneHour, t) { minutes = 60; cut(m) }

            if let m = first(range, t), let a = clock(m, 1), let b = clock(m, 5) {
                let r = span(a, b, t, prev)
                at = r.start
                minutes = r.minutes
                cut(m)
            }
            if at == nil {
                var hit: (Clock, Match)?
                if let m = first(by, t), let c = clock(m, 1) {
                    edge = .end
                    hit = (c, m)
                } else if let m = first(atTime, t), let c = clock(m, 1) {
                    hit = (c, m)
                }
                if hit == nil {
                    // A bare number is a time only at the very end ("lunch 12"),
                    // and not when it's counting something ("dinner for 4").
                    for m in matches(any, t) {
                        guard let c = clock(m, 1) else { continue }
                        let ns = t as NSString
                        let after = ns.substring(from: m.range.location + m.range.length)
                        let bareOK = after.trimmingCharacters(in: .whitespaces).isEmpty
                            && !has(counting, ns.substring(to: m.range.location))
                        if c.typed || bareOK { hit = (c, m); break }
                    }
                }
                if let (c, m) = hit {
                    at = guess(c, t, prev) % 1440
                    cut(m)
                }
            }

            var name = replace(rx(#"\s+"#), t, " ").trimmingCharacters(in: .whitespaces)
            var was: String?
            while was != name {
                was = name
                for r in trims { name = replace(r, name, "") }
            }
            if let m = minutes { minutes = m > 0 ? min(1440, m) : nil }
            if let at { prev = at }
            if name.isEmpty {
                // "climbing, 10-12": a bare time belongs to the thing before it.
                guard let i = out.indices.last else { continue }
                if let at, out[i].at == nil { out[i].at = at; out[i].edge = edge }
                if let minutes, out[i].guessed { out[i].minutes = minutes; out[i].guessed = false }
                continue
            }
            let usual = guesses.first { has($0.0, name) }?.1 ?? 30
            out.append(Entry(name: name.prefix(1).uppercased() + name.dropFirst(), at: at, edge: edge,
                             minutes: minutes ?? usual, guessed: minutes == nil))
        }
        return out
    }

    /// "10:00 AM–12:00 PM · about 1 hr": what the line was understood as.
    static func describe(_ e: Entry) -> String {
        let base = Calendar.current.date(from: DateComponents(year: 2000, month: 1, day: 1)) ?? Date()
        func clock(_ m: Int) -> String { Fmt.time(base.addingTimeInterval(TimeInterval(m * 60))) }
        let when: String
        if let at = e.at {
            when = e.edge == .end ? "done by \(clock(at))" : "\(clock(at))–\(clock(at + e.minutes))"
        } else {
            when = "fits around the rest"
        }
        return "\(when) · \(e.guessed ? "about " : "")\(Fmt.duration(e.minutes))"
    }
}
