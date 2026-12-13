import UIKit
import UserNotifications
import Observation

/// Carries "open this clip" requests from notification taps into the UI.
@Observable
final class NotificationRouter {
    static let shared = NotificationRouter()
    var pendingClipID: UUID?
    var pendingCopyClipID: UUID?
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let copy = UNNotificationAction(identifier: ReminderConstants.copyActionIdentifier, title: "Copy", options: [.foreground])
        let category = UNNotificationCategory(identifier: ReminderConstants.categoryIdentifier, actions: [copy], intentIdentifiers: [], options: [])
        center.setNotificationCategories([category])
        return true
    }

    // Show reminders even while the app is open.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        if let raw = info[ReminderConstants.clipIDKey] as? String, let id = UUID(uuidString: raw) {
            DispatchQueue.main.async {
                if response.actionIdentifier == ReminderConstants.copyActionIdentifier {
                    NotificationRouter.shared.pendingCopyClipID = id
                } else {
                    NotificationRouter.shared.pendingClipID = id
                }
            }
        }
        completionHandler()
    }
}

/// Notification permission helpers.
enum NotificationPermission {
    static func status() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Asks for permission if not yet decided; returns whether notifications are allowed.
    @discardableResult
    static func request() async -> Bool {
        let center = UNUserNotificationCenter.current()
        switch await status() {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        default:
            return false
        }
    }
}
