import Foundation

struct DayLegCacheEntry: Codable, Sendable {
    var minutes: Int
    var fetchedAt: Date
}

/// Day view state and the Plan ↔ Day link. KEEP IN SYNC with the web Day view
/// in index.html (`computeDay`, `syncLinked`, `refreshLinkedBlocks`).
extension PlanStore {
    // MARK: - Computing

    func dayResult(now: Date = Date()) -> DayResult {
        DayPlanner.compute(day, places: places, now: now) { mode, from, to in
            let key = DayPlanner.legKey(mode, from, to)
            if let hit = dayLegs[key] { return .ok(hit.minutes) }
            if let err = dayLegErrors[key] { return .error(err) }
            return .loading
        }
    }

    /// Route every leg the last compute couldn't answer. Called from a `.task`
    /// keyed on the set of missing legs, so it reruns only when that changes.
    func fetchDayLegs(_ requests: [LegRequest]) async {
        await withTaskGroup(of: Void.self) { group in
            for req in requests where !dayLegsInFlight.contains(req.key) {
                dayLegsInFlight.insert(req.key)
                group.addTask { [weak self] in
                    let outcome: Result<TravelResult, TravelError>
                    do {
                        outcome = .success(try await RouteService.shared.route(mode: req.mode, from: req.from, to: req.to))
                    } catch let e as TravelError {
                        outcome = .failure(e)
                    } catch {
                        outcome = .failure(.network)
                    }
                    await self?.applyDayLeg(req.key, outcome)
                }
            }
        }
    }

    private func applyDayLeg(_ key: String, _ outcome: Result<TravelResult, TravelError>) {
        dayLegsInFlight.remove(key)
        switch outcome {
        case .success(let r):
            dayLegs[key] = DayLegCacheEntry(minutes: r.minutes, fetchedAt: r.fetchedAt)
            persistDayLegs()
            publishDayWidget()
        case .failure(let e):
            dayLegErrors[key] = e
        }
    }

    func retryDayLeg(_ key: String) {
        dayLegErrors.removeValue(forKey: key)
    }

    // MARK: - Editing

    func addBlock(_ item: TrayItem, at index: Int? = nil) -> UUID? {
        var block: DayBlock
        var pin = false
        switch item {
        case .flex:
            block = DayBlock()
        case .anchor:
            block = DayBlock()
            pin = true
        case .preset(let i):
            guard TrayItem.presets.indices.contains(i) else { return nil }
            let p = TrayItem.presets[i]
            block = DayBlock(name: p.name, duration: p.duration, unit: p.unit)
        case .template(let id):
            guard let t = templates.first(where: { $0.id == id }) else { return nil }
            // A template comes in as a linked plan-block, steps intact.
            block = DayBlock(name: t.name, steps: t.plan.steps, link: t.id)
        case .newPlan:
            // Not a plain add: it opens Plan. See `newPlanBlock`.
            return newPlanBlock(at: index)
        case .checklist:
            // Needs the list; see `addChecklistBlock`.
            return nil
        }
        let at = min(max(index ?? day.blocks.count, 0), day.blocks.count)
        day.blocks.insert(block, at: at)
        if pin {
            // Pin it where it landed, so a dropped fixed time doesn't reshuffle the day.
            let start = dayResult().items[at].start
            day.blocks[at].at = DayPlanner.hhmm(DayPlanner.round5(start))
        }
        return block.id
    }

    /// A routine checklist as a block as long as the list takes (5 min if
    /// untimed). KEEP IN SYNC with the web tray's `cl` items.
    @discardableResult
    func addChecklistBlock(_ list: Checklist, at index: Int? = nil) -> UUID {
        let block = DayBlock(name: list.name, duration: Double(list.totalMinutes > 0 ? list.totalMinutes : 5),
                             unit: .min, checklist: list.id)
        day.blocks.insert(block, at: min(max(index ?? day.blocks.count, 0), day.blocks.count))
        return block.id
    }

    /// Put a typed line on the day. Timed things land in clock order; untimed
    /// ones stay next to their neighbour on the line. KEEP IN SYNC with the
    /// web `addDayLine`.
    func addDayLine(_ entries: [DayLine.Entry], now: Date = Date()) {
        let made = entries.map(\.block)
        func minuteOf(_ b: DayBlock) -> Int {
            let p = (b.at ?? "00:00").split(separator: ":").compactMap { Int($0) }
            let t = (p.first ?? 0) * 60 + (p.count > 1 ? p[1] : 0)
            return b.edge == .end && !b.isPlan ? t - b.minutes : t
        }
        var d = day
        let dayStart = d.effectiveDay(now: now)
        for b in made where b.isAnchor {
            let t = minuteOf(b)
            let items = DayPlanner.compute(d, places: places, now: now) { mode, from, to in
                dayLegs[DayPlanner.legKey(mode, from, to)].map { .ok($0.minutes) } ?? .loading
            }.items
            var idx = items.firstIndex { DayBar.minute($0.start, dayStart: dayStart) >= t } ?? d.blocks.count
            // Never ahead of something pinned earlier.
            for (i, x) in d.blocks.enumerated() where x.isAnchor && minuteOf(x) < t { idx = max(idx, i + 1) }
            d.blocks.insert(b, at: idx)
        }
        for (i, b) in made.enumerated() where !b.isAnchor {
            func place(_ id: UUID) -> Int? { d.blocks.firstIndex { $0.id == id } }
            if i > 0, let before = place(made[i - 1].id) {
                d.blocks.insert(b, at: before + 1)
            } else if let next = made[(i + 1)...].first(where: \.isAnchor), let at = place(next.id) {
                d.blocks.insert(b, at: at)
            } else {
                d.blocks.append(b)
            }
        }
        day = d
    }

    func togglePin(_ id: UUID) {
        guard let i = day.blocks.firstIndex(where: { $0.id == id }) else { return }
        if day.blocks[i].at != nil {
            day.blocks[i].at = nil
        } else {
            let it = dayResult().items[i]
            day.blocks[i].at = DayPlanner.hhmm(DayPlanner.round5(day.blocks[i].edge == .end ? it.end : it.start))
        }
    }

    func cycleVia(_ id: UUID) {
        guard let i = day.blocks.firstIndex(where: { $0.id == id }) else { return }
        let all = TravelMode.allCases
        day.blocks[i].via = all[(all.firstIndex(of: day.blocks[i].via)! + 1) % all.count]
    }

    // MARK: - Plan ↔ Day link
    //
    // Saved templates are the identity a Day block links to. While the plan is
    // linked, every edit is written through to that template and to every Day
    // block made from it. Pins stay per block — they belong to the day.

    var linkedTemplate: Template? {
        linkedTemplateID.flatMap { id in templates.first { $0.id == id } }
    }

    /// Called from `plan.didSet`.
    func syncLinked() {
        guard let id = linkedTemplateID else { return }
        guard let idx = templates.firstIndex(where: { $0.id == id }) else {
            linkedTemplateID = nil
            return
        }
        let next = plan.asTemplate
        // Retitling a linked plan renames it (template and Day block) so the
        // block reads what the plan says. Only on a change of title, and only
        // to a name no other template has. KEEP IN SYNC with the web syncLinked.
        let title = next.eventName.trimmingCharacters(in: .whitespaces)
        if !title.isEmpty,
           title != templates[idx].plan.eventName.trimmingCharacters(in: .whitespaces),
           title != templates[idx].name,
           !nameTaken(title, except: id) {
            renameTemplate(at: idx, to: title)
        }
        var moved: (link: UUID, from: String, to: String)?
        if templates[idx].plan != next {
            let was = templates[idx].plan.target
            templates[idx].plan = next
            if was != next.target { moved = (id, was, next.target) }
        }
        refreshLinkedBlocks(moved: moved)
    }

    /// Bring linked blocks up to date with their templates. `moved` carries a
    /// target-time edit: a block still pinned "done by" the old target follows
    /// it — that pin came from the plan, and the link banner promises edits
    /// carry through. A block re-pinned by hand to some other time keeps it,
    /// because pins belong to the day.
    func refreshLinkedBlocks(moved: (link: UUID, from: String, to: String)? = nil) {
        let byID = Dictionary(uniqueKeysWithValues: templates.map { ($0.id, $0) })
        var blocks = day.blocks
        var changed = false
        for i in blocks.indices {
            guard let link = blocks[i].link, let t = byID[link] else { continue }
            if blocks[i].steps != t.plan.steps {
                blocks[i].steps = t.plan.steps
                changed = true
            }
            guard let moved, moved.link == link else { continue }
            if blocks[i].id == dayFocusID {
                // The block this plan was opened from: setting the time in
                // Plan is setting it for that block.
                if blocks[i].at != moved.to || blocks[i].edge != .end {
                    blocks[i].at = moved.to
                    blocks[i].edge = .end
                    changed = true
                }
            } else if blocks[i].edge == .end, blocks[i].at == moved.from {
                blocks[i].at = moved.to
                changed = true
            }
        }
        if changed { day.blocks = blocks }
    }

    /// The name "Add to Day" will link under, or nil if the plan needs one.
    var addToDayName: String? {
        if let t = linkedTemplate { return t.name }
        let n = plan.eventName.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? nil : n
    }

    /// True when adding under `name` would overwrite an unrelated template.
    func addToDayConflicts(_ name: String) -> Bool {
        guard let t = templates.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { return false }
        return t.id != linkedTemplateID
    }

    /// Where Add to Day would put the plan. The Day holds today or tomorrow,
    /// one date at a time, so a plan for the other one moves the Day there
    /// (blocks and all) only with a yes, and a plan for any other date is
    /// refused. KEEP IN SYNC with the web `send-to-day` handler, wording too.
    enum AddToDayDate: Equatable {
        case fits
        /// Ask: "This plan is for {plan}, and your Day is planning {day}…"
        case move(plan: String, day: String)
        case refused(String)
    }

    func addToDayDate(now: Date = Date()) -> AddToDayDate {
        let planOff = LocalDay.days(from: now, to: resolved(activeKey, now: now).effectiveDay(now: now))
        guard planOff == 0 || planOff == 1 else {
            return .refused("Your Day plans today or tomorrow, and this plan is for "
                + (planOff < 0 ? "a day that has passed." : "later than tomorrow."))
        }
        let dayOff = LocalDay.days(from: now, to: day.effectiveDay(now: now))
        guard !day.blocks.isEmpty, dayOff != planOff else { return .fits }
        func word(_ off: Int) -> String { off == 1 ? "tomorrow" : "today" }
        return .move(plan: word(planOff), day: word(dayOff))
    }

    /// Plan → Day: save the plan as a template, link to it, and drop it into
    /// the day as one block pinned "done by" the target, slotted in where it
    /// falls chronologically. The block always lands on the plan's own date:
    /// see `addToDayDate`; `moveDay` is the user's yes to `.move`. Without it
    /// nothing is added, so a tomorrow plan never lands silently in today.
    @discardableResult
    func addPlanToDay(name: String, moveDay: Bool = false) -> UUID? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !plan.steps.isEmpty else { return nil }
        let now = Date()
        switch addToDayDate(now: now) {
        case .refused: return nil
        case .move where !moveDay: return nil
        default: break
        }
        let templateID: UUID
        if let idx = templates.firstIndex(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            templates[idx].plan = plan.asTemplate
            templateID = templates[idx].id
        } else {
            let t = Template(name: trimmed, plan: plan.asTemplate)
            templates.append(t)
            templateID = t.id
        }
        linkedTemplateID = templateID
        let planOff = LocalDay.days(from: now, to: resolved(activeKey, now: now).effectiveDay(now: now))
        if LocalDay.days(from: now, to: day.effectiveDay(now: now)) != planOff {
            // One write, so `day.didSet` sees the date and its anchor together.
            var d = day
            d.date = planOff == 1 ? .tomorrow : .today
            d.baseDate = LocalDay.key(now)
            day = d
        }
        let due = DayPlanner.clock(plan.target, on: day, now: now)
        let idx = dayResult().items.firstIndex { $0.start >= due } ?? day.blocks.count
        let block = DayBlock(name: trimmed, at: plan.target, edge: .end, steps: plan.steps, link: templateID)
        day.blocks.insert(block, at: idx)
        dayFocusID = block.id
        return block.id
    }

    func unlink() {
        linkedTemplateID = nil
        dayFocusID = nil
    }

    // MARK: - Seamless Day ↔ Plan
    //
    // A Day block and its plan are one thing at two zooms: open it from the
    // Day and Plan shows the same date and finish time; edit it there and the
    // block follows; "Back to your day" lands on it. Nothing asks "replace
    // your plan?": unsaved work is set aside in `draft`. KEEP IN SYNC with
    // the web openBlockInPlan / blockToPlan / newPlanBlock / backToDay.

    /// Is the open plan already a block in the Day? Then "Add to Day" would
    /// only add it twice, so it becomes "Show in Day".
    var planInDay: Bool {
        guard let id = linkedTemplateID else { return false }
        return day.blocks.contains { $0.link == id }
    }

    private func needsSetAside(for templateID: UUID?) -> Bool {
        if let templateID, linkedTemplateID == templateID { return false }
        return linkedTemplateID == nil && hasMeaningfulSteps
    }

    /// True when setting the open plan aside would discard an older draft,
    /// the one case that still asks.
    func setAsideWouldDiscard(for templateID: UUID?) -> Bool {
        needsSetAside(for: templateID) && draft != nil
    }

    private func setAsideOpenPlan(for templateID: UUID?) {
        if needsSetAside(for: templateID) { draft = plan }
    }

    func restoreDraft() {
        guard let d = draft else { return }
        linkedTemplateID = nil
        dayFocusID = nil
        plan = d
        draft = nil
    }

    func uniqueTemplateName(_ base: String) -> String {
        let trimmed = base.trimmingCharacters(in: .whitespaces)
        let root = trimmed.isEmpty ? "New plan" : trimmed
        if !nameTaken(root) { return root }
        var n = 2
        while nameTaken("\(root) \(n)") { n += 1 }
        return "\(root) \(n)"
    }

    private func nameTaken(_ name: String, except id: UUID? = nil) -> Bool {
        templates.contains { $0.id != id && $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    /// Day → Plan: open a linked block's plan, linked, on the Day's date and
    /// the block's finish time, titled with the block's name.
    func openBlockInPlan(_ blockID: UUID, asideDone: Bool = false, now: Date = Date()) {
        guard let item = dayResult(now: now).items.first(where: { $0.id == blockID }),
              let link = item.block.link,
              let ti = templates.firstIndex(where: { $0.id == link }) else { return }
        if !asideDone { setAsideOpenPlan(for: link) }
        let b = item.block
        var p = templates[ti].plan
        if let at = b.at, b.edge == .end {
            p.target = at
        } else {
            p.target = DayPlanner.hhmm(DayPlanner.round5(item.end))
        }
        p.day = day.date
        p.eventName = templates[ti].name
        // Into the template first (dateless), so syncLinked doesn't read the
        // open as a target edit and drag other blocks' pins along.
        p.baseDate = nil
        templates[ti].plan = p
        // Set the link before the plan, so syncLinked writes to the right template.
        linkedTemplateID = link
        dayFocusID = blockID
        p.baseDate = day.baseDate ?? LocalDay.key(now)
        plan = p
    }

    /// A plain block becomes a plan of one step (itself), linked, and opens in
    /// Plan to be broken down. Its pin and place stay.
    func blockToPlan(_ blockID: UUID) {
        guard let i = day.blocks.firstIndex(where: { $0.id == blockID }), !day.blocks[i].isPlan else { return }
        setAsideOpenPlan(for: nil)
        let b = day.blocks[i]
        let name = uniqueTemplateName(b.name)
        let trimmed = b.name.trimmingCharacters(in: .whitespaces)
        let steps = !trimmed.isEmpty || b.minutes > 0 ? [Step(name: trimmed, duration: b.duration, unit: b.unit)] : []
        let t = Template(name: name, plan: Plan(eventName: name, target: plan.target, day: day.date, steps: steps))
        templates.append(t)
        var nb = b
        nb.name = name
        nb.steps = steps
        nb.link = t.id
        day.blocks[i] = nb
        openBlockInPlan(blockID, asideDone: true)
    }

    /// Tray "New plan": an empty linked plan-block, opened in Plan.
    @discardableResult
    func newPlanBlock(at index: Int? = nil) -> UUID {
        setAsideOpenPlan(for: nil)
        let name = uniqueTemplateName("New plan")
        let t = Template(name: name, plan: Plan(eventName: name, target: plan.target, day: day.date, steps: []))
        templates.append(t)
        let block = DayBlock(name: name, steps: [], link: t.id)
        day.blocks.insert(block, at: min(max(index ?? day.blocks.count, 0), day.blocks.count))
        openBlockInPlan(block.id, asideDone: true)
        return block.id
    }

    /// Plan → Day: ask DayView to land on this plan's block.
    func requestBackToDay() {
        guard let id = linkedTemplateID else { return }
        let focus = day.blocks.first { $0.id == dayFocusID && $0.link == id } ?? day.blocks.first { $0.link == id }
        dayScrollRequest = focus?.id
    }

    // MARK: - Names follow

    /// Rename template `idx`, and Day blocks still carrying its old name.
    private func renameTemplate(at idx: Int, to name: String) {
        let from = templates[idx].name
        let id = templates[idx].id
        templates[idx].name = name
        var blocks = day.blocks
        var changed = false
        for i in blocks.indices where blocks[i].link == id
            && blocks[i].name.trimmingCharacters(in: .whitespaces) == from {
            blocks[i].name = name
            changed = true
        }
        if changed { day.blocks = blocks }
    }

    /// Day → Plan rename, from `day.didSet`: a linked block renamed away from
    /// its template's name renames the template, and the plan's title when
    /// that was the block's name (or blank).
    func renameLinkedFromDay(_ old: DayPlan) {
        let before = Dictionary(old.blocks.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        for b in day.blocks {
            guard let link = b.link, let was = before[b.id], was != b.name,
                  let ti = templates.firstIndex(where: { $0.id == link }),
                  was.trimmingCharacters(in: .whitespaces) == templates[ti].name else { continue }
            let to = b.name.trimmingCharacters(in: .whitespaces)
            let from = templates[ti].name
            guard !to.isEmpty, to != from, !nameTaken(to, except: link) else { continue }
            func followed(_ t: String) -> Bool {
                let x = t.trimmingCharacters(in: .whitespaces)
                return x.isEmpty || x == from
            }
            var t = templates[ti]
            t.name = to
            if followed(t.plan.eventName) { t.plan.eventName = to }
            templates[ti] = t
            if linkedTemplateID == link, followed(plan.eventName) { plan.eventName = to }
        }
    }
}
