import SwiftUI
import SwiftData

struct CategoriesView: View {
    @Environment(AppModel.self) private var model
    @Query(filter: #Predicate<ClipCategory> { $0.deletedAt == nil }, sort: \ClipCategory.sortOrder)
    private var categories: [ClipCategory]
    @Query(filter: #Predicate<Clip> { $0.deletedAt == nil }, sort: \Clip.createdAt, order: .reverse)
    private var clips: [Clip]
    @State private var showNew = false
    @State private var pendingDelete: ClipCategory?

    private var withReminders: [Clip] {
        clips.filter { model.reminderLabel(for: $0) != nil }
            .sorted { (nextFire($0) ?? .distantFuture) < (nextFire($1) ?? .distantFuture) }
    }

    private func nextFire(_ clip: Clip) -> Date? {
        clip.remindAt.flatMap { model.math.nextOccurrence(anchor: $0, rule: clip.repeatRule, after: .now) }
    }

    var body: some View {
        NavigationStack {
            List {
                remindersRow.plainRow(top: 8, bottom: 8)

                ForEach(categories) { category in
                    let items = clips.filter { $0.isIn(category.id) }
                    NavigationLink(value: category.id) {
                        HStack(spacing: 14) {
                            Image(systemName: category.symbol)
                                .font(.system(size: 18))
                                .foregroundStyle(Palette.muted)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(category.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.text)
                                Text(items.first?.title ?? "Nothing here yet")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Palette.muted)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text("\(items.count)").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.muted)
                        }
                        .frame(minHeight: 52)
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
                    .listRowBackground(Palette.background)
                    .listRowSeparatorTint(Palette.line)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) { pendingDelete = category } label: { Label("Delete", systemImage: "trash") }
                            .tint(Palette.danger)
                    }
                }

                Button { showNew = true } label: {
                    Label("New category", systemImage: "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .plainRow(top: 16, bottom: 16)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Palette.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in
                CategoryClipsView(categoryID: id)
            }
            .navigationDestination(for: String.self) { _ in
                ReminderListView()
            }
            .sheet(isPresented: $showNew) {
                NewCategoryView().sheetChrome().presentationDetents([.large])
            }
            .confirmationDialog("Delete this category?", isPresented: Binding(
                get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }
            ), titleVisibility: .visible, presenting: pendingDelete) { category in
                Button("Delete \(category.name)", role: .destructive) { model.delete(category) }
            } message: { _ in
                Text("Its clips stay, without a category.")
            }
        }
    }

    private var remindersRow: some View {
        NavigationLink(value: "reminders") {
            HStack(spacing: 14) {
                Image(systemName: "bell").font(.system(size: 18)).foregroundStyle(Palette.reminder).frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Reminders").font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.text)
                    if let first = withReminders.first, let label = model.reminderLabel(for: first) {
                        Text("Next: \(label)").font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.reminder).lineLimit(1)
                    } else {
                        Text("None scheduled").font(.system(size: 13)).foregroundStyle(Palette.muted)
                    }
                }
                Spacer()
                Text("\(withReminders.count)")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(withReminders.isEmpty ? Palette.muted : Palette.reminder)
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct CategoryClipsView: View {
    @Environment(AppModel.self) private var model
    @Query(filter: #Predicate<Clip> { $0.deletedAt == nil }, sort: \Clip.createdAt, order: .reverse)
    private var clips: [Clip]
    let categoryID: UUID

    var body: some View {
        let category = model.category(categoryID)
        let items = clips.filter { $0.isIn(categoryID) }
        List {
            if items.isEmpty {
                Text("No clips here yet. Pick this category when you save a clip.")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.muted)
                    .plainRow(top: 24, bottom: 0)
            }
            ForEach(items) { ClipRow(clip: $0, categoryName: nil) }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Palette.background)
        .navigationTitle(category?.name ?? "Category")
        .navigationBarTitleDisplayMode(.large)
        .toolbarBackground(Palette.background, for: .navigationBar)
    }
}

struct ReminderListView: View {
    @Environment(AppModel.self) private var model
    @Query(filter: #Predicate<Clip> { $0.deletedAt == nil && $0.remindAt != nil })
    private var clips: [Clip]
    @Query(filter: #Predicate<ClipCategory> { $0.deletedAt == nil }) private var categories: [ClipCategory]

    var body: some View {
        let now = Date()
        let items = clips
            .compactMap { clip -> (Clip, Date)? in
                guard let anchor = clip.remindAt,
                      let next = model.math.nextOccurrence(anchor: anchor, rule: clip.repeatRule, after: now) else { return nil }
                return (clip, next)
            }
            .sorted { $0.1 < $1.1 }
            .map(\.0)
        let names = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0.name) })
        List {
            if items.isEmpty {
                Text("No reminders scheduled. Open a clip and choose when to be reminded.")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.muted)
                    .plainRow(top: 24, bottom: 0)
            }
            ForEach(items) { ClipRow(clip: $0, categoryName: CategoryPick.label($0.categoryIDs.compactMap { names[$0] })) }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Palette.background)
        .navigationTitle("Reminders")
        .navigationBarTitleDisplayMode(.large)
        .toolbarBackground(Palette.background, for: .navigationBar)
    }
}

struct NewCategoryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var symbol = "folder"
    @FocusState private var focused: Bool

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Button("Cancel") { dismiss() }
                    .font(.system(size: 16, weight: .medium)).foregroundStyle(Palette.muted).frame(minHeight: 44)
                Spacer()
                Text("New category").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.text)
                Spacer()
                Button("Add") {
                    model.addCategory(name: trimmed, symbol: symbol)
                    dismiss()
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(trimmed.isEmpty ? Palette.muted : .black)
                .padding(.horizontal, 18)
                .frame(minHeight: 36)
                .background(trimmed.isEmpty ? Palette.raised : Palette.text, in: Capsule())
                .disabled(trimmed.isEmpty)
                .frame(minHeight: 44)
            }

            VStack(alignment: .leading, spacing: 8) {
                FieldLabel(text: "Name")
                TextField("", text: $name, prompt: Text("e.g. Recipes").foregroundStyle(Palette.muted))
                    .font(.system(size: 16))
                    .foregroundStyle(Palette.text)
                    .focused($focused)
                    .submitLabel(.done)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 46)
                    .fieldBackground()
            }

            VStack(alignment: .leading, spacing: 10) {
                FieldLabel(text: "Icon")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                    ForEach(ClipCategory.symbols, id: \.self) { item in
                        let on = item == symbol
                        Button { symbol = item } label: {
                            Image(systemName: item)
                                .font(.system(size: 18))
                                .foregroundStyle(on ? .black : Palette.text)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(on ? Palette.text : Palette.raised,
                                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.replacingOccurrences(of: ".", with: " "))
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .background(Palette.sheet)
        .onAppear { focused = true }
    }
}
