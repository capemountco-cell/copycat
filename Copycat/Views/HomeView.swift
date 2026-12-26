import SwiftUI
import SwiftData

struct HomeView: View {
    /// Height of the docked "Paste From Clipboard" bar above the tab bar.
    static let pasteBarHeight: CGFloat = 89

    @Environment(AppModel.self) private var model
    @Query(filter: #Predicate<Clip> { $0.deletedAt == nil && $0.parentID == nil }, sort: \Clip.createdAt, order: .reverse)
    private var clips: [Clip]
    @Query(filter: #Predicate<Clip> { $0.deletedAt == nil && $0.parentID != nil })
    private var steps: [Clip]
    @Query(filter: #Predicate<ClipCategory> { $0.deletedAt == nil }, sort: \ClipCategory.sortOrder)
    private var categories: [ClipCategory]
    @State private var search = ""
    @FocusState private var searchFocused: Bool

    private var names: [UUID: String] {
        Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0.name) })
    }

    /// Picked categories that still exist; one deleted on another phone no longer hides everything.
    private var activeFilter: Set<UUID> {
        Set(model.filterIDs).intersection(categories.map(\.id))
    }

    private var visible: [Clip] {
        let names = self.names
        let filter = activeFilter
        return clips.filter { clip in
            guard CategoryPick.shows(clip.categoryIDs, filter: filter) else { return false }
            return ClipText.matches(query: search, title: clip.title, content: clip.content,
                                    tags: clip.tags, category: clip.categoryIDs.compactMap { names[$0] }.joined(separator: " "))
        }
    }

    var body: some View {
        let visible = self.visible
        let todos = visible.filter(\.isTodo).sorted(by: Self.todoOrder)
        let pinned = visible.filter { $0.pinned && !$0.isTodo }
        let recent = visible.filter { !$0.pinned && !$0.isTodo }
        let searching = !search.trimmingCharacters(in: .whitespaces).isEmpty

        List {
            header
                .plainRow(top: 8, bottom: 0)

            if clips.isEmpty {
                EmptyClipsView().plainRow(top: 32, bottom: 0)
            } else if visible.isEmpty {
                Text(searching ? "No clips match “\(search)”." : (activeFilter.count > 1 ? "No clips in these categories yet." : "No clips in this category yet."))
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .plainRow(top: 40, bottom: 0)
            } else if searching {
                section("Results", rows: visible)
            } else {
                if !todos.isEmpty { section("To-do", rows: todos, style: .todo) }
                if !pinned.isEmpty { section("Pinned", rows: pinned, style: .pinned) }
                if !recent.isEmpty { section("Recent", rows: recent) }
            }

            if !visible.isEmpty {
                Text(visible.allSatisfy(\.isTodo)
                     ? "Tap the circle when it's done · swipe left to delete"
                     : "Swipe right to highlight · left to delete · hold for colours")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .plainRow(top: 16, bottom: 16)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Palette.background)
        .scrollDismissesKeyboard(.immediately)
        .refreshable { await model.syncNow() }
        .safeAreaInset(edge: .bottom, spacing: 0) { PasteBar() }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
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

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Chip(title: "All", selected: activeFilter.isEmpty) { model.filterIDs = [] }
                    ForEach(categories) { category in
                        Chip(title: category.name, selected: activeFilter.contains(category.id)) {
                            model.filterIDs = CategoryPick.toggle(category.id, in: model.filterIDs)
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

    private enum SectionStyle { case plain, pinned, todo }

    /// To-dos with a time come first, soonest first; then the rest, newest first.
    static func todoOrder(_ a: Clip, _ b: Clip) -> Bool {
        switch (a.remindAt, b.remindAt) {
        case let (x?, y?): return x < y
        case (.some, nil): return true
        case (nil, .some): return false
        default: return a.createdAt > b.createdAt
        }
    }

    private var stepCounts: [UUID: (done: Int, total: Int)] {
        var counts: [UUID: (done: Int, total: Int)] = [:]
        for step in steps {
            guard let parent = step.parentID else { continue }
            let current = counts[parent] ?? (0, 0)
            counts[parent] = (current.done + (step.done ? 1 : 0), current.total + 1)
        }
        return counts
    }

    /// A centred small-caps label with a thin line on each side.
    @ViewBuilder
    private func section(_ title: String, rows: [Clip], style: SectionStyle = .plain) -> some View {
        HStack(spacing: 12) {
            Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)
            Text(title.uppercased())
                .font(.system(size: 13, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(style == .pinned ? Palette.pinned : style == .todo ? Palette.reminder : Palette.muted)
                .fixedSize()
                .accessibilityLabel(title)
                .accessibilityAddTraits(.isHeader)
            Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)
        }
        .padding(.horizontal, 4)
        .plainRow(top: 22, bottom: 8)

        let counts = stepCounts
        ForEach(rows) { clip in
            if clip.isTodo {
                TodoRow(todo: clip, steps: counts[clip.id])
            } else {
                ClipRow(clip: clip, categoryName: CategoryPick.label(clip.categoryIDs.compactMap { names[$0] }))
            }
        }
    }
}

/// One clip as a card. Collapsed by default; tap the card to open it.
/// Touch and hold shows the whole clip. Swipe left to delete, right to highlight.
struct ClipRow: View {
    @Environment(AppModel.self) private var model
    let clip: Clip
    let categoryName: String?
    @State private var revealed = false

    private var expanded: Bool { model.expandedIDs.contains(clip.id) }

    private var meta: String {
        let when = clip.createdAt.formatted(.relative(presentation: .named))
        return categoryName.map { "\($0) · \(when)" } ?? (when.prefix(1).uppercased() + when.dropFirst())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Button {
                    withAnimation(.snappy(duration: 0.25)) { model.toggleExpanded(clip) }
                } label: {
                    HStack(spacing: 10) {
                        if clip.kind == .image, let image = clip.uiImage {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 44, height: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .accessibilityHidden(true)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            TitleText(title: clip.listTitle, highlight: clip.highlight)
                            HStack(spacing: 8) {
                                if let reminder = model.reminderLabel(for: clip) {
                                    ReminderBadge(text: reminder)
                                        .layoutPriority(1)
                                }
                                Text(meta).lineLimit(1)
                            }
                            .font(.system(size: 14))
                            .foregroundStyle(Palette.muted)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                            .rotationEffect(.degrees(expanded ? 180 : 0))
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(clip.listTitle)
                .accessibilityValue(expanded ? "Expanded" : "Collapsed")
                .accessibilityHint(expanded ? "Collapses the clip" : "Shows the clip's contents")

                CircleIconButton(symbol: model.copiedID == clip.id ? "checkmark" : "doc.on.doc",
                                 label: "Copy \(clip.listTitle)",
                                 filled: model.copiedID == clip.id,
                                 size: 48,
                                 background: Palette.track) {
                    model.copy(clip)
                }
            }

            if expanded {
                ClipContentsPanel(clip: clip, revealed: $revealed)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.vertical, 14)
        .padding(.leading, 18)
        .padding(.trailing, 14)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Palette.raised)
                .overlay {
                    if let color = clip.highlight {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(color.color.opacity(0.35), lineWidth: 2)
                    } else {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(Color.white.opacity(0.06))
                    }
                }
        }
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 20, style: .continuous))
        .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .onChange(of: expanded) { _, open in if !open { revealed = false } }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { withAnimation { model.toggleHighlight(clip) } } label: {
                Label(clip.highlighted ? String("Remove highlight") : String("Highlight \(model.lastHighlightColor.name)"),
                      systemImage: clip.highlighted ? "xmark" : "highlighter")
            }
            .tint(clip.highlighted ? Palette.track : model.lastHighlightColor.actionColor)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) { withAnimation { model.delete(clip) } } label: {
                Label("Delete", systemImage: "trash")
            }
            .tint(Palette.danger)
        }
        .contextMenu {
            Button { model.copy(clip) } label: { Label("Copy", systemImage: "doc.on.doc") }
            Button { model.sheet = .detail(clip.id) } label: { Label("Open full clip", systemImage: "arrow.up.left.and.arrow.down.right") }
            Button { model.togglePin(clip) } label: {
                Label(clip.pinned ? "Unpin" : "Pin to top", systemImage: clip.pinned ? "pin.slash" : "pin")
            }
            HighlightPicker(clip: clip)
            if clip.kind == .text {
                Button { model.setHidden(clip, !clip.isSecret) } label: {
                    Label(clip.isSecret ? "Stop hiding contents" : "Hide contents",
                          systemImage: clip.isSecret ? "eye" : "eye.slash")
                }
            }
            Button { model.sheet = .edit(clip.id) } label: { Label("Edit", systemImage: "pencil") }
            if clip.kind != .image {
                ShareLink(item: clip.content) { Label("Share", systemImage: "square.and.arrow.up") }
            }
            Divider()
            Button(role: .destructive) { model.delete(clip) } label: { Label("Delete", systemImage: "trash") }
        } preview: {
            ClipPeek(clip: clip, meta: meta)
        }
    }
}

/// A to-do on Home: a circle to tick it off, the title, its time and step progress.
/// Tap the card to open it (steps, Break it down). Swipe left to delete.
struct TodoRow: View {
    @Environment(AppModel.self) private var model
    let todo: Clip
    let steps: (done: Int, total: Int)?
    @State private var ticking = false

    var body: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.snappy(duration: 0.2)) { ticking = true }
                Task {
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    withAnimation(.snappy(duration: 0.3)) { model.complete(todo) }
                }
            } label: {
                ZStack {
                    Circle()
                        .strokeBorder(ticking ? Palette.reminder : Palette.muted, lineWidth: 2)
                        .background(Circle().fill(ticking ? Palette.reminder : .clear))
                        .frame(width: 24, height: 24)
                    if ticking {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundStyle(.black)
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(ticking)
            .accessibilityLabel("Mark \(todo.title) completed")

            Button { model.sheet = .todo(todo.id) } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(todo.title)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(ticking ? Palette.muted : Palette.text)
                            .strikethrough(ticking, color: Palette.muted)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        let reminder = model.reminderLabel(for: todo)
                        let progress = steps.flatMap { TodoLogic.progress(done: $0.done, total: $0.total) }
                        if reminder != nil || progress != nil {
                            HStack(spacing: 8) {
                                if let reminder { ReminderBadge(text: reminder).layoutPriority(1) }
                                if let progress {
                                    Label(progress, systemImage: "list.bullet")
                                        .labelStyle(.titleAndIcon)
                                        .lineLimit(1)
                                }
                            }
                            .font(.system(size: 14))
                            .foregroundStyle(Palette.muted)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the to-do and its steps")
        }
        .padding(.vertical, 10)
        .padding(.leading, 6)
        .padding(.trailing, 16)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Palette.raised)
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.06)))
        }
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 20, style: .continuous))
        .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .onAppear { ticking = false }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) { withAnimation { model.delete(todo) } } label: {
                Label("Delete", systemImage: "trash")
            }
            .tint(Palette.danger)
        }
        .contextMenu {
            Button { withAnimation { model.complete(todo) } } label: { Label("Completed", systemImage: "checkmark.circle") }
            Button { model.sheet = .todo(todo.id) } label: { Label("Open", systemImage: "list.bullet") }
            Button { model.copy(todo) } label: { Label("Copy text", systemImage: "doc.on.doc") }
            Divider()
            Button(role: .destructive) { model.delete(todo) } label: { Label("Delete", systemImage: "trash") }
        }
    }
}

/// The darker inset inside an open card: the text (up to 8 lines) or dots for a secret.
struct ClipContentsPanel: View {
    @Environment(AppModel.self) private var model
    let clip: Clip
    @Binding var revealed: Bool

    private var hidden: Bool { clip.isSecret && !revealed }

    private var footer: String {
        if clip.isSecret { return revealed ? "Visible · tap Hide when done" : "Hidden · copy to paste it" }
        switch clip.kind {
        case .image: return "Image"
        case .link: return "Link"
        case .text, .todo: return ClipText.plural(max(ClipText.lineCount(clip.content), 1), "line")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if clip.kind == .image, let image = clip.uiImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityLabel(clip.title)
            } else if hidden {
                Text(String(repeating: "•", count: 16))
                    .font(.system(size: 17, weight: .bold))
                    .tracking(3)
                    .foregroundStyle(Palette.body)
                    .accessibilityLabel("Hidden contents")
            } else {
                Text(clip.content)
                    .font(.system(size: 15))
                    .lineSpacing(4)
                    .foregroundStyle(Palette.body)
                    .lineLimit(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            HStack {
                Text(footer)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.muted)
                Spacer()
                if clip.isSecret {
                    Button(revealed ? "Hide" : "Show") { revealed.toggle() }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .frame(minWidth: 44, minHeight: 44)
                        .buttonStyle(.plain)
                } else {
                    Button { model.sheet = .detail(clip.id) } label: {
                        HStack(spacing: 4) {
                            Text("Open full clip")
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold))
                        }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Palette.inset)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.05)))
        }
        .padding(.leading, -4)
    }
}

/// A row title. The highlight is shown by the card outline; here it only adds to the spoken label.
struct TitleText: View {
    let title: String
    let highlight: HighlightColor?

    var body: some View {
        Text(title)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Palette.text)
            .lineLimit(1)
        .accessibilityLabel(highlight.map { "\(title), highlighted \($0.name)" } ?? title)
    }
}

/// Touch-and-hold menu: a row of colour swatches, with None to remove the highlight.
struct HighlightPicker: View {
    @Environment(AppModel.self) private var model
    let clip: Clip

    var body: some View {
        Picker("Highlight", selection: Binding(
            get: { clip.highlight?.rawValue ?? "none" },
            set: { value in withAnimation { model.setHighlight(clip, HighlightColor(rawValue: value)) } }
        )) {
            Label("None", systemImage: "circle.slash")
                .tint(Palette.muted)
                .tag("none")
            ForEach(HighlightColor.allCases) { color in
                Label(color.name, systemImage: "circle.fill")
                    .tint(color.color)
                    .tag(color.rawValue)
            }
        }
        .pickerStyle(.palette)
    }
}

extension HighlightColor {
    var color: Color { Color(hex: hex) }
    var actionColor: Color { Color(hex: actionHex) }
}

/// What touch-and-hold shows: the whole clip on a raised card.
struct ClipPeek: View {
    let clip: Clip
    let meta: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(clip.listTitle)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(2)
                Text(meta)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.muted)
            }
            if clip.kind == .image, let image = clip.uiImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 360)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else if clip.isSecret {
                Text("Hidden · copy to paste it")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.muted)
            } else {
                Text(clip.content)
                    .font(.system(size: 15))
                    .lineSpacing(4)
                    .foregroundStyle(Palette.body)
                    .lineLimit(30)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(18)
        .frame(width: 340, alignment: .leading)
        .background(Palette.raised)
    }
}

/// The big white button docked above the tab bar. Disabled when there's nothing new to paste.
struct PasteBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let enabled = model.clipboardKind != nil
        VStack(spacing: 0) {
            Rectangle().fill(Palette.line).frame(height: 1)
            Button { model.saveGeneralPasteboard() } label: {
                HStack(spacing: 10) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 18, weight: .semibold))
                    Text("Paste From Clipboard")
                        .font(.system(size: 18, weight: .semibold))
                }
                .foregroundStyle(enabled ? Color.black : Palette.disabledText)
                .frame(maxWidth: .infinity)
                .frame(height: 60)
                .background(enabled ? Palette.text : Palette.raised, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!enabled)
            .accessibilityHint(enabled ? String("Saves what you copied as a new clip") : String("Nothing new on the clipboard"))
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
        .frame(height: HomeView.pasteBarHeight)
        .background(Palette.background)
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
            Text("Copy something, then tap Paste From Clipboard below to keep it. Or tap + to write a clip.")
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

extension Clip {
    var uiImage: UIImage? { imageData.flatMap(UIImage.init(data:)) }
}
