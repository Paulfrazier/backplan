import Foundation
import Observation

@MainActor
@Observable
final class TodoStore {
    static let key = "backplan.todos"
    var todos: [Todo] {
        didSet { persist() }
    }
    /// Bumped on app-active so views re-rank against the new day.
    var now = Date()
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let saved = try? BPJSON.decoder().decode([Todo].self, from: data) {
            // Drop done todos older than 60 days to keep storage bounded.
            let cutoff = Date().addingTimeInterval(-60 * 86400)
            todos = saved.filter { ($0.doneAt ?? .distantFuture) >= cutoff }
        } else {
            todos = []
        }
    }

    private func persist() {
        if let data = try? BPJSON.encoder().encode(todos) { defaults.set(data, forKey: Self.key) }
    }

    func refresh() { now = Date() }

    var today: String { LocalDay.key(now) }
    var ranked: [(todo: Todo, scored: TodoRanker.Scored)] { TodoRanker.ranked(todos, now: now) }
    var done: [Todo] {
        todos.filter { $0.doneAt != nil }.sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }
    }
    var snoozed: [Todo] {
        todos.filter { $0.doneAt == nil && $0.isSnoozed(today: today) }
    }

    func add(_ title: String) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        todos.append(Todo(title: t, createdAt: Date()))
    }
    func update(_ id: String, _ change: (inout Todo) -> Void) {
        guard let i = todos.firstIndex(where: { $0.id == id }) else { return }
        change(&todos[i])
    }
    func complete(_ id: String) { update(id) { $0.doneAt = Date() } }
    func undo(_ id: String) { update(id) { $0.doneAt = nil } }
    func snooze(_ id: String) {
        let tomorrow = TodoRanker.dayKey(offset: 1)
        update(id) { $0.snoozedUntil = tomorrow }
    }
    func unsnooze(_ id: String) { update(id) { $0.snoozedUntil = nil } }
    func delete(_ id: String) { todos.removeAll { $0.id == id } }
}
