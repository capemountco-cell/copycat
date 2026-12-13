import SwiftUI

struct RootView: View {
    @Environment(ClipStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    private let router = NotificationRouter.shared

    var body: some View {
        @Bindable var app = app
        ZStack(alignment: .bottom) {
            Theme.background.ignoresSafeArea()

            Group {
                switch app.selectedTab {
                case .home: HomeView()
                case .categories: CategoriesView()
                case .search: SearchView()
                case .settings: SettingsView()
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                CopycatTabBar(selection: $app.selectedTab)
            }

            if let toast = app.toast {
                ToastBanner(toast: toast)
                    .padding(.bottom, 96)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(1)
            }
        }
        .sheet(item: $app.editor) { request in
            ClipEditorView(request: request)
        }
        .sheet(item: $app.detail) { ref in
            ClipDetailView(clipID: ref.id)
        }
        .onAppear {
            store.pruneExpiredReminders()
            store.applyWidgetCopies(WidgetCopyLog.drain())
            handleRoutes()
        }
        .onOpenURL { url in handle(url) }
        .onChange(of: router.pendingClipID) { _, _ in handleRoutes() }
        .onChange(of: router.pendingCopyClipID) { _, _ in handleRoutes() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.pruneExpiredReminders()
                store.applyWidgetCopies(WidgetCopyLog.drain())
            }
        }
    }

    /// copycat://clip/<id> opens a clip, copycat://new starts a new one, copycat://paste saves the clipboard.
    private func handle(_ url: URL) {
        guard url.scheme == "copycat" else { return }
        switch url.host {
        case "clip":
            if let id = UUID(uuidString: url.lastPathComponent), store.clip(id: id) != nil {
                app.editor = nil
                app.detail = ClipRef(id: id)
            }
        case "new":
            app.detail = nil
            app.selectedTab = .home
            app.newClip()
        case "paste":
            app.selectedTab = .home
            app.pasteFromClipboard(store: store)
        default:
            app.selectedTab = .home
        }
    }

    private func handleRoutes() {
        if let id = router.pendingCopyClipID {
            router.pendingCopyClipID = nil
            if let clip = store.clip(id: id) { app.copy(clip, store: store) }
        }
        if let id = router.pendingClipID {
            router.pendingClipID = nil
            guard store.clip(id: id) != nil else { return }
            app.editor = nil
            app.detail = ClipRef(id: id)
        }
    }
}

private struct ToastBanner: View {
    @Environment(AppState.self) private var app
    var toast: Toast

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
            Text(toast.message)
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(1)
            if let action = toast.actionTitle, let id = toast.clipID {
                Button(action) {
                    app.toast = nil
                    app.detail = ClipRef(id: id)
                }
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color(hex: 0xC9D6A8))
                .frame(minWidth: 44, minHeight: 32)
            }
        }
        .foregroundStyle(Theme.onAccent)
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(Capsule().fill(Theme.textPrimary.opacity(0.94)))
        .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
        .padding(.horizontal, 24)
    }
}

struct CopycatTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 8) {
            ForEach(AppTab.allCases) { tab in
                let selected = tab == selection
                Button {
                    if selection != tab {
                        UISelectionFeedbackGenerator().selectionChanged()
                        selection = tab
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 19, weight: selected ? .semibold : .regular))
                        Text(tab.title)
                            .font(.system(size: 12, weight: selected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(selected ? Theme.onAccent : Theme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(selected ? Theme.accent : Theme.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(selected ? Color.clear : Theme.border, lineWidth: 1)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 10)
        .padding(.bottom, 4)
        .background(
            Theme.surfaceRaised
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .top) { Rectangle().fill(Theme.divider).frame(height: 1) }
        )
    }
}
