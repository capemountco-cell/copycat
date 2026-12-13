import SwiftUI

struct CategoriesView: View {
    @Environment(ClipStore.self) private var store
    @State private var path: [ClipRefCategory] = []
    @State private var editing: CategoryEditorRequest?
    @State private var pendingDelete: Category?

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                ScreenHeader(title: "Categories", subtitle: store.categories.count == 1 ? "1 group" : "\(store.categories.count) groups")
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(store.categories) { category in
                            Button {
                                path.append(ClipRefCategory(id: category.id))
                            } label: {
                                CategoryTile(category: category, count: store.count(in: category.id))
                            }
                            .buttonStyle(TileButtonStyle())
                            .contextMenu {
                                Button { editing = CategoryEditorRequest(category: category) } label: { Label("Edit", systemImage: "pencil") }
                                Button(role: .destructive) { pendingDelete = category } label: { Label("Delete", systemImage: "trash") }
                            }
                        }
                    }
                    Button {
                        editing = CategoryEditorRequest(category: nil)
                    } label: {
                        VStack(spacing: 10) {
                            Image(systemName: "plus").font(.system(size: 28, weight: .light))
                            Text("New Category").font(.system(size: 16, weight: .medium))
                        }
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 150)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Theme.textTertiary, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TileButtonStyle())
                    .padding(.top, 14)
                }
                .contentMargins(.horizontal, Theme.pagePadding, for: .scrollContent)
                .contentMargins(.vertical, 16, for: .scrollContent)
                .scrollIndicators(.hidden)
            }
            .background(Theme.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ClipRefCategory.self) { ref in
                CategoryDetailView(categoryID: ref.id)
            }
        }
        .sheet(item: $editing) { request in
            CategoryEditorView(category: request.category)
        }
        .confirmationDialog(
            "Delete “\(pendingDelete?.name ?? "")”?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete category", role: .destructive) {
                if let category = pendingDelete { store.deleteCategory(category.id) }
                pendingDelete = nil
            }
        } message: {
            Text("Its clips are kept and become uncategorised.")
        }
    }
}

struct ClipRefCategory: Hashable { let id: UUID }

struct CategoryEditorRequest: Identifiable {
    let id = UUID()
    var category: Category?
}

struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct CategoryTile: View {
    var category: Category
    var count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(category.emoji)
                .font(.system(size: 34))
                .padding(.bottom, 10)
            Text(category.name)
                .font(Theme.headingFont(20))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
            Text(count == 1 ? "1 clip" : "\(count) clips")
                .font(.system(size: 16))
                .foregroundStyle(category.color.color)
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.surface)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(category.color.fill))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(category.color.stroke, lineWidth: 1.5)
        )
        .accessibilityElement(children: .combine)
    }
}

struct CategoryDetailView: View {
    @Environment(ClipStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    var categoryID: UUID
    @State private var editing = false
    @State private var confirmDelete = false

    var body: some View {
        let clips = SearchEngine.results(in: store.clips, query: "", filter: .category(categoryID), categories: store.categories)
        VStack(spacing: 0) {
            if let category = store.category(id: categoryID) {
                HStack(spacing: 8) {
                    IconButton(symbol: "chevron.left", label: "Back") { dismiss() }
                    Spacer()
                    Menu {
                        Button { editing = true } label: { Label("Edit category", systemImage: "pencil") }
                        Button(role: .destructive) { confirmDelete = true } label: { Label("Delete category", systemImage: "trash") }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Theme.surface))
                            .overlay(Circle().strokeBorder(Theme.border, lineWidth: 1))
                    }
                    .accessibilityLabel("More")
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 4)

                ScreenHeader(title: "\(category.emoji) \(category.name)", subtitle: clips.count == 1 ? "1 clip" : "\(clips.count) clips")

                ScrollView {
                    VStack(spacing: 16) {
                        HStack(spacing: 12) {
                            Button { app.pasteFromClipboard(store: store, categoryID: categoryID) } label: {
                                Label("Paste", systemImage: "doc.on.clipboard")
                            }
                            .buttonStyle(PillButtonStyle(kind: .outlined))
                            Button { app.newClip(categoryID: categoryID) } label: {
                                Label("New clip", systemImage: "plus")
                            }
                            .buttonStyle(PillButtonStyle(kind: .filled))
                        }
                        if clips.isEmpty {
                            EmptyStateView(symbol: category.emoji.isEmpty ? "folder" : "tray", title: "No clips yet", message: "Paste or create a clip here and it's filed under \(category.name).")
                        } else {
                            ClipList(clips: clips, showsCategory: false)
                        }
                    }
                    .padding(Theme.pagePadding)
                }
                .scrollIndicators(.hidden)
                .sheet(isPresented: $editing) { CategoryEditorView(category: category) }
            } else {
                EmptyStateView(symbol: "folder", title: "Category removed", message: "This category no longer exists.")
            }
        }
        .background(Theme.background)
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("Delete this category?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete category", role: .destructive) {
                store.deleteCategory(categoryID)
                dismiss()
            }
        } message: {
            Text("Its clips are kept and become uncategorised.")
        }
    }
}

struct CategoryEditorView: View {
    @Environment(ClipStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var category: Category?

    @State private var name = ""
    @State private var emoji = "📁"
    @State private var color: CategoryColor = .blue

    private let emojiChoices = ["📁", "✉️", "📅", "👥", "🔗", "🏢", "⭐️", "💼", "🏦", "💳", "🏠", "✈️", "🛒", "📱", "💡", "📝", "🎵", "📸", "🔑", "❤️", "🎓", "🍽️", "🚗", "🧾"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    CategoryTile(category: Category(name: name.isEmpty ? "Name" : name, emoji: emoji, color: color), count: category.map { store.count(in: $0.id) } ?? 0)
                        .frame(maxWidth: 200)
                        .frame(maxWidth: .infinity)

                    FieldBox(label: "Name") {
                        TextField("e.g. Banking", text: $name)
                            .font(.system(size: 17))
                            .textInputAutocapitalization(.words)
                            .submitLabel(.done)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Icon").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.textSecondary)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                            ForEach(emojiChoices, id: \.self) { choice in
                                Button { emoji = choice } label: {
                                    Text(choice)
                                        .font(.system(size: 24))
                                        .frame(maxWidth: .infinity, minHeight: 48)
                                        .background(RoundedRectangle(cornerRadius: 10).fill(emoji == choice ? color.fill : Theme.surfaceRaised))
                                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(emoji == choice ? color.color : Theme.border, lineWidth: emoji == choice ? 2 : 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Colour").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.textSecondary)
                        HStack(spacing: 0) {
                            ForEach(CategoryColor.allCases) { option in
                                Button { color = option } label: {
                                    Circle()
                                        .fill(option.color)
                                        .frame(width: 30, height: 30)
                                        .overlay(Circle().strokeBorder(.white, lineWidth: color == option ? 3 : 0))
                                        .overlay(Circle().strokeBorder(option.color, lineWidth: color == option ? 1 : 0).padding(-3))
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(option.name)
                                .accessibilityAddTraits(color == option ? .isSelected : [])
                            }
                        }
                    }
                }
                .padding(Theme.pagePadding)
            }
            .background(Theme.background)
            .navigationTitle(category == nil ? "New Category" : "Edit Category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let category {
                    name = category.name
                    emoji = category.emoji
                    color = category.color
                }
            }
        }
        .presentationDetents([.large])
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if var existing = category {
            existing.name = trimmed
            existing.emoji = emoji
            existing.color = color
            store.updateCategory(existing)
        } else {
            store.addCategory(name: trimmed, emoji: emoji, color: color)
        }
        dismiss()
    }
}
