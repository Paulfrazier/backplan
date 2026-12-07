import Foundation

/// One thing to do. Shape mirrors the web `backplan:todos` record.
struct Todo: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var title: String
    /// 0 = could, 1 = should, 2 = must.
    var importance: Int = 1
    /// "YYYY-MM-DD"
    var due: String?
    /// 5 minutes or less.
    var quick: Bool = false
    var createdAt: Date = Date()
    var doneAt: Date?
    /// "YYYY-MM-DD"; hidden until that day.
    var snoozedUntil: String?

    func isSnoozed(today: String) -> Bool {
        if let s = snoozedUntil { return s > today }
        return false
    }
}
