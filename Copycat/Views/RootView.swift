import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            HomeView()
                .tabItem { Label("Clips", systemImage: "doc.on.doc") }
                .tag(AppTab.clips)
            CategoriesView()
                .tabItem { Label("Categories", systemImage: "folder") }
                .tag(AppTab.categories)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
        .toolbarBackground(Palette.background, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .toastOverlay(model.sheet == nil ? model.toast : nil, bottom: model.tab == .clips ? 64 + HomeView.pasteBarHeight : 64)
        .sheet(item: $model.sheet) { sheet in
            Group {
                switch sheet {
                case .newClip(let prefill): ClipEditorView(editingID: nil, prefill: prefill)
                case .edit(let id): ClipEditorView(editingID: id, prefill: nil)
                case .detail(let id): ClipDetailView(clipID: id)
                }
            }
            .environment(model)
            .toastOverlay(model.toast, bottom: 24)
            .sheetChrome()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                model.refreshClipboard()
                model.purgeOldDeletions()
                model.publishWidgets()
                Task { await model.syncNow() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in
            model.refreshClipboard()
        }
        .task { await model.syncNow() }
    }
}
