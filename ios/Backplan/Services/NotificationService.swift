import Foundation
import UserNotifications

/// Thin wrapper over UNUserNotificationCenter for scheduling per-step alerts.
/// All Backplan notifications share an identifier prefix so disarm can cancel
/// exactly the ones we created.
final class NotificationService: Sendable {
    static let shared = NotificationService()
    private init() {}

    private let idPrefix = "backplan.step."
    private var center: UNUserNotificationCenter { .current() }

    @discardableResult
    func requestAuthorization() async -> Bool {
        #if DEBUG
        // Simulator screenshots: the permission alert can't be tapped away, and
        // arming awaits it, so -BPNoAuth skips the ask (alerts just won't show).
        if ProcessInfo.processInfo.arguments.contains("-BPNoAuth") { return false }
        #endif
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    /// Schedule one local notification per future step boundary plus the target.
    /// Boundaries already in the past are skipped. Returns the count scheduled.
    @discardableResult
    /// `finalAlert` overrides the target alert's title/body — a Day has no
    /// single event to announce, only the end of its last block.
    func arm(name: String, result: PlanResult, finalAlert: (title: String, body: String)? = nil,
             now: Date = Date()) async -> Int {
        // Awaited, not the fire-and-forget `cancelAll()`: ids are positional
        // ("backplan.step.2"), so a late-landing removal from the callback form
        // could delete the very request we're about to add under the same id.
        // Re-scheduling an adjusted chain (Now skin's Done / Running late) hits
        // exactly that window.
        let stale = await center.pendingNotificationRequests()
            .map(\.identifier).filter { $0.hasPrefix(idPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: stale)

        var requests: [UNNotificationRequest] = []
        for (i, seg) in result.segments.enumerated() {
            guard seg.start > now else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Time to start: \(seg.name)"
            content.body = name.isEmpty
                ? "Next up in your plan."
                : "Next up for \(name)."
            content.sound = .default
            requests.append(makeRequest(id: "\(idPrefix)\(i)", fireAt: seg.start, content: content, now: now))
        }

        if result.target > now {
            let content = UNMutableNotificationContent()
            content.title = finalAlert?.title ?? (name.isEmpty ? "It's time." : "Time for \(name).")
            content.body = finalAlert?.body ?? "Your target has arrived."
            content.sound = .default
            requests.append(makeRequest(id: "\(idPrefix)target", fireAt: result.target, content: content, now: now))
        }

        for req in requests {
            try? await center.add(req)
        }
        return requests.count
    }

    /// Awaitable for the same reason `arm` awaits its own removal: a caller
    /// that schedules next (Stop → Start) must be able to wait for this to land
    /// first, or it deletes the new requests sharing the old ids.
    func cancelAll() async {
        let ids = await center.pendingNotificationRequests()
            .map(\.identifier).filter { $0.hasPrefix(idPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    struct ChecklistReminder: Sendable {
        let id: String
        let title: String
        let body: String
        let hour: Int
        let minute: Int
    }

    /// Daily reminders for checklists with a time. Their own id prefix, so
    /// arming or stopping a countdown (`cancelAll`) never touches them.
    func syncChecklistReminders(_ reminders: [ChecklistReminder]) async {
        let prefix = "backplan.checklist."
        let stale = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: stale)
        for r in reminders {
            let content = UNMutableNotificationContent()
            content.title = r.title
            content.body = r.body
            content.sound = .default
            var when = DateComponents()
            when.hour = r.hour
            when.minute = r.minute
            let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: true)
            try? await center.add(UNNotificationRequest(identifier: prefix + r.id, content: content, trigger: trigger))
        }
    }

    /// Install the foreground presenter. Called once at launch, before any
    /// alert can fire.
    func installDelegate() {
        center.delegate = NotificationPresenter.shared
    }

    private func makeRequest(id: String, fireAt: Date, content: UNNotificationContent, now: Date) -> UNNotificationRequest {
        let interval = max(1, fireAt.timeIntervalSince(now))
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }
}

/// Without a delegate, iOS silently drops a local notification that fires
/// while the app is in the foreground — so a step boundary went unannounced
/// exactly when the user had Backplan open on the counter. Present it like a
/// background alert instead.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationPresenter()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}
