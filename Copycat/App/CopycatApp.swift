import SwiftUI
import SwiftData
import UserNotifications

@main
struct CopycatApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()
    private let container: ModelContainer

    init() {
        do {
            container = try ModelContainer(for: Clip.self, ClipCategory.self)
        } catch {
            // If the store can't open (e.g. a corrupt file), fall back to memory so the app still launches.
            container = try! ModelContainer(for: Clip.self, ClipCategory.self,
                                            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        }
        UITableView.appearance().backgroundColor = .black
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(Palette.text)
                .onAppear {
                    model.attach(container.mainContext)
                    delegate.model = model
                }
                .onOpenURL { model.handle($0) }
        }
        .modelContainer(container)
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    weak var model: AppModel?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        ReminderScheduler.registerCategories()
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let raw = response.notification.request.content.userInfo["clipID"] as? String,
              let id = UUID(uuidString: raw) else { return }
        let copy = response.actionIdentifier == ReminderScheduler.copyActionID
        await MainActor.run {
            model?.handle(copy ? .copy(id) : .open(id))
            // A one-off reminder that has fired is done; clear it so the amber label goes away.
            if let model, let clip = model.clip(id), clip.repeatRule == .once,
               let at = clip.remindAt, at <= .now {
                model.clearReminder(clip)
            }
        }
    }
}
