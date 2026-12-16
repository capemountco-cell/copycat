import Foundation
import UserNotifications

/// Schedules local notifications for clips with reminders.
enum ReminderScheduler {
    static let categoryID = "COPYCAT_REMINDER"
    static let copyActionID = "COPY"
    static let todoCategoryID = "COPYCAT_TODO"
    static let completeActionID = "COMPLETE"

    static func registerCategories() {
        let copy = UNNotificationAction(identifier: copyActionID, title: "Copy", options: [.foreground])
        let category = UNNotificationCategory(identifier: categoryID, actions: [copy], intentIdentifiers: [])
        let complete = UNNotificationAction(identifier: completeActionID, title: "Completed", options: [])
        let todo = UNNotificationCategory(identifier: todoCategoryID, actions: [complete], intentIdentifiers: [])
        UNUserNotificationCenter.current().setNotificationCategories([category, todo])
    }

    /// Asks for permission the first time; returns whether notifications can be shown.
    static func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .denied: return false
        default:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        }
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    static func schedule(id: UUID, title: String, body: String, anchor: Date, rule: RepeatRule, math: ReminderMath = ReminderMath(),
                         todo: Bool = false) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id.uuidString])
        guard math.nextOccurrence(anchor: anchor, rule: rule, after: .now) != nil else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body.isEmpty ? "Tap to open the clip." : body
        content.sound = .default
        content.categoryIdentifier = todo ? todoCategoryID : categoryID
        content.userInfo = ["clipID": id.uuidString]
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: math.triggerComponents(anchor: anchor, rule: rule),
            repeats: rule != .once
        )
        center.add(UNNotificationRequest(identifier: id.uuidString, content: content, trigger: trigger))
    }

    static func cancel(id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id.uuidString])
    }

    static func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}
