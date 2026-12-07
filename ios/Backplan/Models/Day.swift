import Foundation

/// Which edge of a block a pin fixes. A plan arrives pinned at its end — its
/// target is a "be ready by" — while a hand-made fixed time is usually a start.
enum PinEdge: String, Codable, CaseIterable, Identifiable, Sendable {
    case start, end
    var id: String { rawValue }
    var label: String { self == .start ? "starts" : "done by" }
}

/// One block in the Day view. KEEP IN SYNC with the web `normalizeBlock` in
/// index.html.
///
/// - `at` set → an anchor at a clock time; nil → floats with its neighbours.
/// - `steps` set → a plan-block: its length comes from the plan's steps, with
///   travel legs re-routed for where the day has you.
/// - `link` → the saved template this block follows; edits to it flow in.
struct DayBlock: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String = ""
    var duration: Double = 30
    var unit: DurationUnit = .min
    /// "HH:mm" (24h) when pinned.
    var at: String?
    var edge: PinEdge = .start
    var placeID: UUID?
    /// How you get to this block's place from the previous one.
    var via: TravelMode = .drive
    var steps: [Step]?
    /// The plan's first travel leg leaves from wherever the day has you, not
    /// the plan's own start. Off = the plan's start (usually home).
    var bridge: Bool = true
    var link: UUID?
    /// A routine checklist this block budgets time for (`Checklist.id`).
    var checklist: String?

    init(id: UUID = UUID(), name: String = "", duration: Double = 30, unit: DurationUnit = .min,
         at: String? = nil, edge: PinEdge = .start, placeID: UUID? = nil, via: TravelMode = .drive,
         steps: [Step]? = nil, bridge: Bool = true, link: UUID? = nil, checklist: String? = nil) {
        self.id = id
        self.name = name
        self.duration = duration
        self.unit = unit
        self.at = at
        self.edge = edge
        self.placeID = placeID
        self.via = via
        self.steps = steps
        self.bridge = bridge
        self.link = link
        self.checklist = checklist
    }

    // Lenient: defaults don't make keys optional to the synthesized decoder,
    // and one bad block must not take the whole day down with it.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        duration = try c.decodeIfPresent(Double.self, forKey: .duration) ?? 30
        unit = try c.decodeIfPresent(DurationUnit.self, forKey: .unit) ?? .min
        at = try c.decodeIfPresent(String.self, forKey: .at)
        edge = try c.decodeIfPresent(PinEdge.self, forKey: .edge) ?? .start
        placeID = try c.decodeIfPresent(UUID.self, forKey: .placeID)
        via = try c.decodeIfPresent(TravelMode.self, forKey: .via) ?? .drive
        steps = try c.decodeIfPresent([Step].self, forKey: .steps)
        bridge = try c.decodeIfPresent(Bool.self, forKey: .bridge) ?? true
        link = try c.decodeIfPresent(UUID.self, forKey: .link)
        checklist = try c.decodeIfPresent(String.self, forKey: .checklist)
    }

    var isAnchor: Bool { at != nil }
    var isPlan: Bool { steps != nil }

    /// Same normalization as `Step.minutes` / the web `stepMinutes`.
    var minutes: Int { DurationMath.minutes(duration, unit: unit) }
}

struct DayPlan: Codable, Equatable, Sendable {
    var date: TargetDay = .today
    var blocks: [DayBlock] = []
    /// The calendar date `date` is relative to — the same anchor, for the
    /// same reason, as `Plan.baseDate`. nil (a legacy record) reads as today.
    var baseDate: String?

    init(date: TargetDay = .today, blocks: [DayBlock] = [], baseDate: String? = nil) {
        self.date = date
        self.blocks = blocks
        self.baseDate = baseDate
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = try c.decodeIfPresent(TargetDay.self, forKey: .date) ?? .today
        blocks = try c.decodeIfPresent([DayBlock].self, forKey: .blocks) ?? []
        baseDate = try? c.decodeIfPresent(String.self, forKey: .baseDate)
    }

    /// The Day's dates go through the very same rules as a plan's, so the two
    /// can never disagree about which day "tomorrow" is.
    private var asPlan: Plan { Plan(target: "00:00", day: date, baseDate: baseDate) }

    /// Start of the calendar day the blocks are on.
    func effectiveDay(now: Date = Date(), calendar: Calendar = .current) -> Date {
        asPlan.effectiveDay(now: now, calendar: calendar)
    }

    func isToday(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        calendar.isDate(effectiveDay(now: now, calendar: calendar), inSameDayAs: now)
    }

    /// See `Plan.normalizeDate`. A Day has no single target time, so a Day
    /// whose date has gone by simply becomes today's — unless it is armed.
    @discardableResult
    mutating func normalizeDate(now: Date = Date(), calendar: Calendar = .current, hold: Bool = false) -> Bool {
        var p = asPlan
        // Midnight target: "has it passed today" is always yes, so a stale Day
        // would roll to tomorrow. A Day left over from before is today's.
        guard p.normalizeDate(now: now, calendar: calendar, hold: hold) else { return false }
        let wasStale = baseDate.flatMap { LocalDay.start($0, calendar: calendar) }
            .map { effectiveDay(now: now, calendar: calendar) < calendar.startOfDay(for: now) } ?? false
        date = wasStale ? .today : p.day
        baseDate = p.baseDate
        return true
    }

    /// See `Plan.anchored` — blocks plus an absolute date.
    func anchored(now: Date = Date(), calendar: Calendar = .current) -> DayPlan {
        DayPlan(date: .today, blocks: blocks,
                baseDate: LocalDay.key(effectiveDay(now: now, calendar: calendar), calendar: calendar))
    }

    /// First visit: the exact question the Day view exists to answer.
    static let seed = DayPlan(blocks: [
        DayBlock(name: "Climb", duration: 1, unit: .hr),
        DayBlock(name: "Pick-up routine", duration: 30, unit: .min, at: "15:00"),
    ])
}

/// Something you can drop onto the day from the tray.
enum TrayItem: Identifiable, Hashable {
    case flex
    case anchor
    case preset(Int)
    case template(UUID)
    /// An empty linked plan-block that opens straight into Plan.
    case newPlan
    /// A routine checklist, as a block as long as the list takes.
    case checklist(String)

    var id: String { payload }

    /// Drag payload — a plain string, so it rides an `NSItemProvider` as text.
    var payload: String {
        switch self {
        case .flex: return "bp.flex"
        case .anchor: return "bp.anchor"
        case .preset(let i): return "bp.preset.\(i)"
        case .template(let id): return "bp.tpl.\(id.uuidString)"
        case .newPlan: return "bp.newplan"
        case .checklist(let id): return "bp.cl.\(id)"
        }
    }

    init?(payload: String) {
        switch payload {
        case "bp.flex": self = .flex
        case "bp.anchor": self = .anchor
        case "bp.newplan": self = .newPlan
        default:
            if payload.hasPrefix("bp.preset."), let i = Int(payload.dropFirst("bp.preset.".count)) {
                self = .preset(i)
            } else if payload.hasPrefix("bp.cl.") {
                self = .checklist(String(payload.dropFirst("bp.cl.".count)))
            } else if payload.hasPrefix("bp.tpl."), let id = UUID(uuidString: String(payload.dropFirst("bp.tpl.".count))) {
                self = .template(id)
            } else {
                return nil
            }
        }
    }

    /// KEEP IN SYNC with the web `DAY_PRESETS` (names and lengths; iOS uses
    /// SF Symbols where the web uses emoji).
    static let presets: [(symbol: String, name: String, duration: Double, unit: DurationUnit)] = [
        ("figure.climbing", "Climb", 1, .hr),
        ("dumbbell.fill", "Gym", 1, .hr),
        ("laptopcomputer", "Focus work", 90, .min),
        ("takeoutbag.and.cup.and.straw.fill", "Lunch", 30, .min),
        ("cup.and.saucer.fill", "Coffee", 20, .min),
        ("cart.fill", "Errand", 30, .min),
        ("shower.fill", "Shower", 15, .min),
        ("hourglass", "Buffer", 10, .min),
    ]
}
