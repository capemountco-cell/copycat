import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        ZStack {
            // Both screens stay alive so search text and scroll position survive a tab switch.
            screen(HomeView(), for: .clips)
            screen(SettingsHubView(), for: .settings)
        }
        .background(Palette.background)
        .safeAreaInset(edge: .bottom, spacing: 0) { AppTabBar() }
        .toastOverlay(model.sheet == nil ? model.toast : nil,
                      bottom: model.tab == .clips ? 12 + HomeView.pasteBarHeight + AppTabBar.height : 12 + AppTabBar.height)
        .sheet(item: $model.sheet) { sheet in
            Group {
                switch sheet {
                case .newClip(let prefill): ClipEditorView(editingID: nil, prefill: prefill)
                case .edit(let id): ClipEditorView(editingID: id, prefill: nil)
                case .detail(let id): ClipDetailView(clipID: id)
                case .todo(let id): TodoDetailView(todoID: id)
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
                model.expireTodos()
                model.publishWidgets()
                Task { await model.syncNow() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in
            model.refreshClipboard()
        }
        .task { await model.syncNow() }
        .task {
            // While the app is open, to-dos whose reminder time passes are removed as it happens.
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                if scenePhase == .active { model.expireTodos() }
            }
        }
    }

    private func screen(_ view: some View, for tab: AppTab) -> some View {
        let on = model.tab == tab
        return view
            .opacity(on ? 1 : 0)
            .allowsHitTesting(on)
            .accessibilityHidden(!on)
    }
}

/// Clips · New clip · Settings. The + in the middle opens New clip; it isn't a tab.
struct AppTabBar: View {
    static let height: CGFloat = 60
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            tab(.clips, title: "Clips", symbol: "doc.on.doc.fill")
            Button { model.sheet = .newClip(prefill: nil) } label: {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 54, height: 54)
                    .background(Palette.text, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("New clip")
            tab(.settings, title: "Settings", symbol: "gearshape.fill")
        }
        .padding(.horizontal, 12)
        .frame(height: Self.height)
        .background {
            Palette.surface
                .overlay(alignment: .top) { Rectangle().fill(Palette.line).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func tab(_ tab: AppTab, title: String, symbol: String) -> some View {
        let on = model.tab == tab
        return Button { model.tab = tab } label: {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 20, weight: .semibold))
                Text(title).font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(on ? Palette.text : Palette.muted)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
    }
}

/// The Settings tab: a toggle at the top switches between Categories and Settings.
/// It remembers whichever one was used last.
struct SettingsHubView: View {
    @AppStorage("settingsPane") private var pane = "categories"

    var body: some View {
        VStack(spacing: 0) {
            Segmented(options: [("categories", "Categories", nil), ("settings", "Settings", nil)], selection: $pane)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 4)
            if pane == "settings" {
                SettingsView()
            } else {
                CategoriesView()
            }
        }
        .background(Palette.background)
    }
}
