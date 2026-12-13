import SwiftUI
import UIKit
import Observation

enum AppTab: String, CaseIterable, Identifiable {
    case home, categories, search, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .categories: return "Categories"
        case .search: return "Search"
        case .settings: return "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house"
        case .categories: return "folder"
        case .search: return "magnifyingglass"
        case .settings: return "gearshape"
        }
    }
}

struct ClipRef: Identifiable, Hashable { let id: UUID }

struct EditorRequest: Identifiable {
    let id = UUID()
    var clip: Clip
    var isNew: Bool
}

struct Toast: Identifiable, Equatable {
    let id = UUID()
    var message: String
    var actionTitle: String?
    var clipID: UUID?
}

/// UI-level state shared across tabs: navigation, sheets and feedback.
@Observable
final class AppState {
    var selectedTab: AppTab = .home
    var toast: Toast?
    var editor: EditorRequest?
    var detail: ClipRef?

    func show(_ toast: Toast) {
        withAnimation(.spring(duration: 0.3)) { self.toast = toast }
        let id = toast.id
        DispatchQueue.main.asyncAfter(deadline: .now() + (toast.actionTitle == nil ? 1.6 : 3.5)) { [weak self] in
            guard self?.toast?.id == id else { return }
            withAnimation(.easeOut(duration: 0.25)) { self?.toast = nil }
        }
    }

    func copy(_ clip: Clip, store: ClipStore) {
        Clipboard.copy(clip, images: store.images)
        store.markCopied(clip.id)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        show(Toast(message: "Copied “\(TitleSuggester.truncate(clip.displayTitle, limit: 24))”"))
    }

    func newClip(kind: ClipKind = .text, categoryID: UUID? = nil) {
        editor = EditorRequest(clip: Clip(title: "", content: "", kind: kind, categoryID: categoryID), isNew: true)
    }

    func edit(_ clip: Clip) {
        editor = EditorRequest(clip: clip, isNew: false)
    }

    /// One tap: saves whatever is on the clipboard as a new clip.
    func pasteFromClipboard(store: ClipStore, categoryID: UUID? = nil) {
        guard let content = Clipboard.read(), var draft = content.makeDraft(images: store.images) else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            show(Toast(message: "Clipboard is empty"))
            return
        }
        draft.categoryID = categoryID
        let saved = store.add(draft)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        show(Toast(message: "Saved from clipboard", actionTitle: "Edit", clipID: saved.id))
    }
}
