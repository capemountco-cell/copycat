import Foundation
import UserNotifications

/// The subset of UNUserNotificationCenter used by the app, so it can be faked in tests.
protocol NotificationScheduling: AnyObject {
    func add(_ request: UNNotificationRequest) async throws
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
    func removeDeliveredNotifications(withIdentifiers identifiers: [String])
}

/// Production implementation backed by the system notification center.
final class SystemNotificationCenter: NotificationScheduling {
    private var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }

    func add(_ request: UNNotificationRequest) async throws {
        try await center.add(request)
    }

    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    func removeDeliveredNotifications(withIdentifiers identifiers: [String]) {
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }
}

enum ReminderConstants {
    static let categoryIdentifier = "CLIP_REMINDER"
    static let copyActionIdentifier = "COPY_CLIP"
    static let clipIDKey = "clipID"
}

final class ReminderScheduler {
    private let center: NotificationScheduling
    private let calendar: Calendar

    init(center: NotificationScheduling, calendar: Calendar = .current) {
        self.center = center
        self.calendar = calendar
    }

    static func identifier(for clipID: UUID) -> String { "clip-\(clipID.uuidString)" }

    /// Date components for a calendar trigger, depending on how the reminder repeats.
    static func triggerComponents(for reminder: Reminder, calendar: Calendar = .current) -> DateComponents {
        switch reminder.repeatRule {
        case .never:
            return calendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.date)
        case .daily:
            return calendar.dateComponents([.hour, .minute], from: reminder.date)
        case .weekly:
            return calendar.dateComponents([.weekday, .hour, .minute], from: reminder.date)
        }
    }

    /// Builds the notification request for a clip, or nil if the clip has no reminder left to fire.
    func request(for clip: Clip, now: Date = Date()) -> UNNotificationRequest? {
        guard let reminder = clip.reminder, reminder.nextFireDate(after: now, calendar: calendar) != nil else { return nil }

        let content = UNMutableNotificationContent()
        content.title = clip.displayTitle
        let body = clip.kind == .image ? "Image clip · tap to open" : clip.content
        content.body = TitleSuggester.truncate(body.replacingOccurrences(of: "\n", with: " "), limit: 140)
        content.sound = .default
        content.categoryIdentifier = ReminderConstants.categoryIdentifier
        content.userInfo = [ReminderConstants.clipIDKey: clip.id.uuidString]

        let trigger = UNCalendarNotificationTrigger(
            dateMatching: Self.triggerComponents(for: reminder, calendar: calendar),
            repeats: reminder.repeatRule != .never
        )
        return UNNotificationRequest(identifier: Self.identifier(for: clip.id), content: content, trigger: trigger)
    }

    /// Replaces whatever is scheduled for the clip with its current reminder (or nothing).
    func sync(_ clip: Clip, now: Date = Date()) async {
        cancel(clip.id)
        guard let request = request(for: clip, now: now) else { return }
        try? await center.add(request)
    }

    func cancel(_ clipID: UUID) {
        let id = Self.identifier(for: clipID)
        center.removePendingNotificationRequests(withIdentifiers: [id])
    }
}
