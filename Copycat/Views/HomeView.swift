import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Query(filter: #Predicate<Clip> { $0.deletedAt == nil }, sort: \Clip.createdAt, order: .reverse)
    private var clips: [Clip]
    @Query(filter: #Predicate<ClipCategory> { $0.deletedAt == nil }, sort: \ClipCategory.sortOrder)
    private var categories: [ClipCategory]
    @State private var search = ""
    @FocusState private var searchFocused: Bool

    private var names: [UUID: String] {
        Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0.name) })
    }

    private var visible: [Clip] {
        let names = self.names
        return clips.filter { clip in
            if let chip = model.chip, clip.categoryID != chip { return false }
            return ClipText.matches(query: search, title: clip.title, content: clip.content,
                                    tags: clip.tags, category: clip.categoryID.flatMap { names[$0] })
        }
    }

    var body: some View {
        let visible = self.visible
        let pinned = visible.filter(\.pinned)
        let recent = visible.filter { !$0.pinned }
        let searching = !search.trimmingCharacters(in: .whitespaces).isEmpty

        List {
            header
                .plainRow(top: 8, bottom: 0)

            if clips.isEmpty {
                EmptyClipsView().plainRow(top: 32, bottom: 0)
            } else if visible.isEmpty {
                Text(searching ? "No clips match “\(search)”." : "No clips in this category yet.")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .plainRow(top: 40, bottom: 0)
            } else if searching {
                section("Results", rows: visible)
            } else {
                if !pinned.isEmpty { section("Pinned", rows: pinned) }
                if !recent.isEmpty { section("Recent", rows: recent, hint: "Swipe left to delete") }
            }

            Color.clear.frame(height: 24).plainRow(top: 0, bottom: 0)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Palette.background)
        .scrollDismissesKeyboard(.immediately)
        .refreshable { await model.syncNow() }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Copycat")
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.8)
                    .foregroundStyle(Palette.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                CircleIconButton(symbol: "plus", label: "New clip") { model.sheet = .newClip(prefill: nil) }
            }

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                TextField("", text: $search, prompt: Text("Search").foregroundStyle(Palette.muted))
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Palette.text)
                    .focused($searchFocused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                if !search.isEmpty {
                    Button { search = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.muted)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.leading, 14)
            .frame(height: 44)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            if model.clipboardKind != nil && !searching {
                ClipboardCard(kind: model.clipboardKind ?? .text)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Chip(title: "All", selected: model.chip == nil) { model.chip = nil }
                    ForEach(categories) { category in
                        Chip(title: category.name, selected: model.chip == category.id) {
                            model.chip = model.chip == category.id ? nil : category.id
                        }
                    }
                }
                .padding(.trailing, 20)
            }
            .scrollClipDisabled()
        }
    }

    private var searching: Bool { !search.trimmingCharacters(in: .whitespaces).isEmpty }

    // MARK: Sections

    @ViewBuilder
    private func section(_ title: String, rows: [Clip], hint: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline) {
            SectionLabel(text: title)
            Spacer()
            if let hint { Text(hint).font(.system(size: 12)).foregroundStyle(Palette.muted) }
        }
        .plainRow(top: 18, bottom: 4)

        ForEach(rows) { clip in
            ClipRow(clip: clip, categoryName: clip.categoryID.flatMap { names[$0] })
        }
    }
}

/// One clip in a list. Swipe left to delete, like Mail.
struct ClipRow: View {
    @Environment(AppModel.self) private var model
    let clip: Clip
    let categoryName: String?

    private var meta: String {
        let when = clip.createdAt.formatted(.relative(presentation: .named))
        if let categoryName { return "\(categoryName) · \(when)" }
        return when.prefix(1).uppercased() + when.dropFirst()
    }

    var body: some View {
        HStack(spacing: 12) {
            Button { model.sheet = .detail(clip.id) } label: {
                HStack(spacing: 12) {
                    if clip.kind == .image, let data = clip.imageData, let image = UIImage(data: data) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(clip.title)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.text)
                            .lineLimit(1)
                        HStack(spacing: 8) {
                            Text(meta).lineLimit(1)
                            if let reminder = model.reminderLabel(for: clip) {
                                ReminderBadge(text: reminder)
                            }
                        }
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.muted)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            CircleIconButton(symbol: model.copiedID == clip.id ? "checkmark" : "doc.on.doc",
                             label: "Copy \(clip.title)",
                             filled: model.copiedID == clip.id) {
                model.copy(clip)
            }
        }
        .frame(minHeight: 64)
        .listRowInsets(EdgeInsets(top: 10, leading: 20, bottom: 10, trailing: 20))
        .listRowBackground(Palette.background)
        .listRowSeparatorTint(Palette.line)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) { withAnimation { model.delete(clip) } } label: {
                Label("Delete", systemImage: "trash")
            }
            .tint(Palette.danger)
        }
        .contextMenu {
            Button { model.copy(clip) } label: { Label("Copy", systemImage: "doc.on.doc") }
            Button { model.togglePin(clip) } label: {
                Label(clip.pinned ? "Unpin" : "Pin to top", systemImage: clip.pinned ? "pin.slash" : "pin")
            }
            Button { model.sheet = .edit(clip.id) } label: { Label("Edit", systemImage: "pencil") }
            Button(role: .destructive) { model.delete(clip) } label: { Label("Delete", systemImage: "trash") }
        }
    }
}

/// "On your clipboard" card. PasteButton reads the clipboard without iOS's paste prompt.
struct ClipboardCard: View {
    @Environment(AppModel.self) private var model
    let kind: ClipKind

    private var line: String {
        switch kind {
        case .text: return "Text ready to save"
        case .link: return "A link ready to save"
        case .image: return "An image ready to save"
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("On your clipboard").font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.muted)
                Text(line).font(.system(size: 15, weight: .medium)).foregroundStyle(Palette.text).lineLimit(1)
            }
            Spacer(minLength: 0)
            PasteButton(supportedContentTypes: [.image, .url, .plainText]) { providers in
                Task { @MainActor in
                    if let imported = await ClipboardImporter.load(from: providers) {
                        model.save(imported: imported)
                    }
                }
            }
            .buttonBorderShape(.capsule)
            .labelStyle(.titleOnly)
            .tint(Palette.text)
        }
        .padding(.vertical, 14)
        .padding(.leading, 16)
        .padding(.trailing, 14)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct EmptyClipsView: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.on.doc")
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(Palette.muted)
            Text("Nothing saved yet")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.text)
            Text("Copy something, then tap Paste above to keep it. Or tap + to write a clip.")
                .font(.system(size: 15))
                .foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
    }
}

extension View {
    /// A full-width list row without separator or highlight, used for headers and blocks.
    func plainRow(top: CGFloat, bottom: CGFloat) -> some View {
        self.listRowInsets(EdgeInsets(top: top, leading: 20, bottom: bottom, trailing: 20))
            .listRowSeparator(.hidden)
            .listRowBackground(Palette.background)
    }
}
