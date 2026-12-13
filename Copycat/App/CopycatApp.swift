import SwiftUI

@main
struct CopycatApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = ClipStore.live()
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(appState)
                .preferredColorScheme(.light)
                .tint(Theme.accent)
        }
    }
}
