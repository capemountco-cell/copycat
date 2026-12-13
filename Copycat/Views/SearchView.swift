import SwiftUI

struct SearchView: View {
    @Environment(ClipStore.self) private var store
    @State private var query = ""
    @State private var filter: ClipFilter = .all
    @FocusState private var focused: Bool

    private var results: [Clip] {
        SearchEngine.results(in: store.clips, query: query, filter: filter, categories: store.categories)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 14) {
                searchField
                chips
            }
            .padding(.top, 12)
            .padding(.bottom, 12)
            Rectangle().fill(Theme.divider).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    let found = results
                    Text(found.count == 1 ? "1 result" : "\(found.count) results")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.textSecondary)
                    if found.isEmpty {
                        EmptyStateView(
                            symbol: "magnifyingglass",
                            title: store.clips.isEmpty ? "No clips yet" : "No matches",
                            message: store.clips.isEmpty
                                ? "Save something from your clipboard on the Home tab and it will show up here."
                                : "Try another word, or search by #tag or category name."
                        )
                    } else {
                        ClipList(clips: found)
                    }
                }
                .padding(Theme.pagePadding)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)
        }
        .background(Theme.background)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 17))
                .foregroundStyle(Theme.textSecondary)
            TextField("Search snippets...", text: $query)
                .font(.system(size: 17))
                .foregroundStyle(Theme.textPrimary)
                .focused($focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.textTertiary)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, query.isEmpty ? 16 : 4)
        .frame(minHeight: 52)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.border, lineWidth: 1.5))
        .padding(.horizontal, Theme.pagePadding)
        .onTapGesture { focused = true }
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip("All", .all)
                chip("Pinned", .pinned)
                chip("Recent", .recent)
                chip("Reminders", .reminders)
                ForEach(store.categories) { category in
                    chip(category.name, .category(category.id))
                }
                chip("Links", .kind(.link))
                chip("Images", .kind(.image))
                ForEach(store.tagCounts.prefix(12), id: \.tag) { item in
                    chip("#\(item.tag)", .tag(item.tag))
                }
            }
            .padding(.horizontal, Theme.pagePadding)
        }
        .scrollIndicators(.hidden)
    }

    private func chip(_ title: String, _ value: ClipFilter) -> some View {
        FilterChip(title: title, isSelected: filter == value) {
            filter = (filter == value && value != .all) ? .all : value
        }
    }
}
