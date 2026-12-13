import SwiftUI

struct HomeView: View {
    @Environment(ClipStore.self) private var store
    @Environment(AppState.self) private var app
    @State private var categoryFilter: UUID?

    private var filtered: [Clip] {
        SearchEngine.results(
            in: store.clips,
            query: "",
            filter: categoryFilter.map { .category($0) } ?? .all,
            categories: store.categories
        )
    }

    private var subtitle: String {
        let count = store.clips.count
        let pinned = store.clips.filter(\.isPinned).count
        var text = count == 1 ? "1 clip" : "\(count) clips"
        if pinned > 0 { text += " · \(pinned) pinned" }
        return text
    }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Copycat", subtitle: subtitle) {
                IconButton(symbol: "magnifyingglass", label: "Search") { app.selectedTab = .search }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    actionRow
                    if !store.categories.isEmpty { chipRow }
                    content
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.background)
    }

    private var actionRow: some View {
        HStack(spacing: 12) {
            Button {
                app.pasteFromClipboard(store: store, categoryID: categoryFilter)
            } label: {
                Label("Paste", systemImage: "doc.on.clipboard")
            }
            .buttonStyle(PillButtonStyle(kind: .outlined))
            .accessibilityHint("Saves what's on your clipboard as a new clip")

            Button {
                app.newClip(categoryID: categoryFilter)
            } label: {
                Label("New clip", systemImage: "plus")
            }
            .buttonStyle(PillButtonStyle(kind: .filled))
        }
    }

    private var chipRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                FilterChip(title: "All", isSelected: categoryFilter == nil) { categoryFilter = nil }
                ForEach(store.categories) { category in
                    FilterChip(title: category.name, emoji: category.emoji, isSelected: categoryFilter == category.id) {
                        categoryFilter = categoryFilter == category.id ? nil : category.id
                    }
                }
            }
            .padding(.horizontal, Theme.pagePadding)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Theme.pagePadding)
    }

    @ViewBuilder
    private var content: some View {
        if store.clips.isEmpty {
            EmptyStateView(
                symbol: "doc.on.clipboard",
                title: "Nothing saved yet",
                message: "Copy a link, image or text anywhere, then tap Paste to keep it here. Tap Copy on any clip to put it back on your clipboard."
            )
        } else if let categoryFilter {
            if filtered.isEmpty {
                EmptyStateView(
                    symbol: "folder",
                    title: "No clips here yet",
                    message: "Clips you paste or create while this category is selected go straight into \(store.category(id: categoryFilter)?.name ?? "it")."
                )
            } else {
                ClipList(clips: filtered, showsCategory: false)
            }
        } else {
            let pinned = store.pinnedClips
            let reminders = Array(store.upcomingReminders.prefix(3))
            let rest = filtered.filter { !$0.isPinned }

            if !pinned.isEmpty {
                SectionTitle(title: "Pinned", symbol: "bookmark.fill")
                ClipList(clips: pinned)
            }
            if !reminders.isEmpty {
                SectionTitle(title: "Upcoming reminders", symbol: "bell.fill")
                ForEach(reminders) { clip in ReminderRow(clip: clip) }
            }
            if !rest.isEmpty {
                SectionTitle(title: "Recent", symbol: "clock")
                ClipList(clips: rest)
            }
        }
    }
}

/// Compact row for an upcoming reminder.
struct ReminderRow: View {
    @Environment(ClipStore.self) private var store
    @Environment(AppState.self) private var app
    var clip: Clip

    var body: some View {
        Button {
            app.detail = ClipRef(id: clip.id)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: clip.reminder?.repeatRule == .never ? "bell.fill" : "repeat")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.accent))
                VStack(alignment: .leading, spacing: 2) {
                    Text(clip.displayTitle)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    if let next = clip.reminder?.nextFireDate(after: Date()) {
                        Text(RelativeTime.upcoming(next) + (clip.reminder?.repeatRule == .never ? "" : " · \(clip.reminder!.repeatRule.label)"))
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
            .padding(12)
            .frame(minHeight: 64)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surfaceRaised))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
