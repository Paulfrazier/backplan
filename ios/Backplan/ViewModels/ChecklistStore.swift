import Foundation
import Observation

@MainActor
@Observable
final class ChecklistStore {
    static let key = "backplan.checklists"
    var lists: [Checklist] {
        didSet { persist() }
    }
    /// Set from a Plan step's checklist chip; ChecklistsView opens it and
    /// clears it. `from` ("plan" / "day") puts a way back on the run screen.
    var openRequest: String?
    var from: String?
    /// What the reminders were last scheduled from, so ticking items doesn't
    /// reschedule them.
    @ObservationIgnored private var reminderSig = ""

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let saved = try? BPJSON.decoder().decode([Checklist].self, from: data) {
            lists = saved
        } else if defaults.object(forKey: Self.key) == nil {
            lists = ChecklistStarters.make()
        } else {
            lists = []
        }
        resetStale()
        persist()
    }

    private func persist() {
        if let data = try? BPJSON.encoder().encode(lists) { defaults.set(data, forKey: Self.key) }
        syncReminders()
    }

    /// One daily reminder per list with a time. KEEP IN SYNC: iOS only (the
    /// web has no push).
    private func syncReminders() {
        let timed = lists.compactMap { l -> NotificationService.ChecklistReminder? in
            guard let at = l.at else { return nil }
            let parts = at.split(separator: ":").compactMap { Int($0) }
            guard parts.count == 2 else { return nil }
            let n = l.items.count
            return .init(id: l.id, title: "\(l.glyph) \(l.name)",
                         body: n == 0 ? "Time for this one." : "\(n) thing\(n == 1 ? "" : "s") to tick off.",
                         hour: parts[0], minute: parts[1])
        }
        let sig = timed.map { "\($0.id)|\($0.title)|\($0.body)|\($0.hour):\($0.minute)" }.joined(separator: ";")
        guard sig != reminderSig else { return }
        reminderSig = sig
        Task { await NotificationService.shared.syncChecklistReminders(timed) }
    }

    func setTime(_ id: String, _ at: String?) {
        guard let i = index(id) else { return }
        lists[i].at = at
        if at != nil { Task { _ = await NotificationService.shared.requestAuthorization() } }
    }

    /// Open a list's run screen from a Plan step.
    func open(_ id: String, from: String?) {
        guard list(id) != nil else { return }
        self.from = from
        openRequest = id
    }

    func list(_ id: String) -> Checklist? { lists.first { $0.id == id } }
    private func index(_ id: String) -> Int? { lists.firstIndex { $0.id == id } }

    /// A run older than 3 hours is a new occasion: clear it silently.
    func resetStale(now: Date = Date()) {
        for i in lists.indices {
            if let run = lists[i].run, now.timeIntervalSince(run.startedAt) > Checklist.staleAfter {
                lists[i].run = nil
            }
        }
    }

    func toggle(_ itemID: String, in id: String, now: Date = Date()) {
        guard let i = index(id) else { return }
        if lists[i].run == nil { lists[i].run = ChecklistRun(startedAt: now) }
        if lists[i].run?.checked[itemID] != nil {
            lists[i].run?.checked[itemID] = nil
            if let run = lists[i].run, run.checked.isEmpty, run.clearedAt == nil { lists[i].run = nil }
        } else {
            lists[i].run?.checked[itemID] = now
            if lists[i].isComplete, lists[i].run?.clearedAt == nil {
                lists[i].run?.clearedAt = now
                lists[i].lastCleared = now
                lists[i].timesCleared += 1
            }
        }
    }

    func startOver(_ id: String) {
        guard let i = index(id) else { return }
        lists[i].run = nil
    }

    @discardableResult
    func addList() -> String {
        let c = Checklist(name: "New checklist", glyph: "✅")
        lists.append(c)
        return c.id
    }
    func delete(_ id: String) { lists.removeAll { $0.id == id } }

    func rename(_ id: String, _ name: String) { if let i = index(id) { lists[i].name = name } }
    func setMinutes(_ id: String, _ minutes: Int?) {
        guard let i = index(id) else { return }
        lists[i].minutes = minutes.flatMap { $0 > 0 ? min($0, 1440) : nil }
    }

    func setItemMinutes(_ itemID: String, in id: String, _ minutes: Int?) {
        guard let i = index(id), let k = lists[i].items.firstIndex(where: { $0.id == itemID }) else { return }
        lists[i].items[k].minutes = minutes.flatMap { $0 > 0 ? min($0, 600) : nil }
    }

    func setGlyph(_ id: String, _ glyph: String) {
        guard let i = index(id) else { return }
        // One emoji: keep the first grapheme.
        lists[i].glyph = glyph.first.map(String.init) ?? ""
    }
    func addItem(_ text: String, to id: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let i = index(id) else { return }
        lists[i].items.append(ChecklistItem(text: t))
    }
    func editItem(_ itemID: String, in id: String, text: String) {
        guard let i = index(id), let j = lists[i].items.firstIndex(where: { $0.id == itemID }) else { return }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return } // empty text is never saved
        lists[i].items[j].text = t
    }
    func deleteItem(_ itemID: String, in id: String) {
        guard let i = index(id) else { return }
        lists[i].items.removeAll { $0.id == itemID }
        lists[i].run?.checked[itemID] = nil
    }
    func moveItem(_ itemID: String, by delta: Int, in id: String) {
        guard let i = index(id), let j = lists[i].items.firstIndex(where: { $0.id == itemID }) else { return }
        let k = j + delta
        guard lists[i].items.indices.contains(k) else { return }
        lists[i].items.swapAt(j, k)
    }
}
