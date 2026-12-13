import SwiftUI
import SwiftData

struct HomeView: View {
    /// Height of the docked "Paste From Clipboard" bar above the tab bar.
    static let pasteBarHeight: CGFloat = 89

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
                if !pinned.isEmpty { section("Pinned", rows: pinned, pinnedStyle: true) }
                if !recent.isEmpty { section("Recent", rows: recent, hint: "Swipe left to delete") }
            }

            if !visible.isEmpty {
                Text("Touch and hold a clip to read all of it")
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
    private func section(_ title: String, rows: [Clip], hint: String? = nil, pinnedStyle: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            if pinnedStyle {
                HStack(spacing: 5) {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .rotationEffect(.degrees(45))
                    Text(title).font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(Palette.pinned)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            } else {
                SectionLabel(text: title)
            }
            Spacer()
            if let hint { Text(hint).font(.system(size: 12)).foregroundStyle(Palette.muted) }
        }
        .plainRow(top: 28, bottom: 4)

        ForEach(rows) { clip in
            ClipRow(clip: clip, categoryName: clip.categoryID.flatMap { names[$0] })
                .listRowSeparator(clip.id == rows.last?.id ? .hidden : .visible, edges: .bottom)
        }
    }
}

/// One clip in a list. Collapsed by default; the chevron expands it in place.
/// Touch and hold shows the whole clip. Swipe left to delete, like Mail.
struct ClipRow: View {
    @Environment(AppModel.self) private var model
    let clip: Clip
    let categoryName: String?

    private var expanded: Bool { model.expandedID == clip.id }

    private var meta: String {
        let when = clip.createdAt.formatted(.relative(presentation: .named))
        let start = categoryName.map { "\($0) · \(when)" } ?? (when.prefix(1).uppercased() + when.dropFirst())
        return start + " · " + ClipText.lengthHint(content: clip.content, kind: clip.kind)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                Button { model.sheet = .detail(clip.id) } label: {
                    HStack(spacing: 12) {
                        if clip.kind == .image, !expanded, let image = clip.uiImage {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 44, height: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .accessibilityHidden(true)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(clip.title)
                                .font(.system(size: 17, weight: .semibold))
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

                Button {
                    withAnimation(.snappy(duration: 0.25)) { model.toggleExpanded(clip) }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(expanded ? Palette.text : Palette.muted)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(expanded ? String("Collapse \(clip.title)") : String("Expand \(clip.title)"))

                CircleIconButton(symbol: model.copiedID == clip.id ? "checkmark" : "doc.on.doc",
                                 label: "Copy \(clip.title)",
                                 filled: model.copiedID == clip.id) {
                    model.copy(clip)
                }
            }

            if expanded {
                ExpandedClipPanel(clip: clip)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(minHeight: 44)
        .listRowInsets(EdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 20))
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
            Button {
                withAnimation(.snappy(duration: 0.25)) { model.toggleExpanded(clip) }
            } label: {
                Label(expanded ? String("Collapse in list") : String("Expand in list"),
                      systemImage: expanded ? "chevron.up" : "chevron.down")
            }
            Button { model.togglePin(clip) } label: {
                Label(clip.pinned ? "Unpin" : "Pin to top", systemImage: clip.pinned ? "pin.slash" : "pin")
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

/// The inline panel under an expanded row: up to 8 lines, then a link to the full clip.
struct ExpandedClipPanel: View {
    @Environment(AppModel.self) private var model
    let clip: Clip

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if clip.kind == .image, let image = clip.uiImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityLabel(clip.title)
            } else {
                Text(clip.content)
                    .font(.system(size: 15))
                    .lineSpacing(4)
                    .foregroundStyle(Palette.body)
                    .lineLimit(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            Rectangle().fill(Palette.line).frame(height: 1)
            HStack {
                Text(ClipText.sizeSummary(content: clip.content, kind: clip.kind))
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.muted)
                Spacer()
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
            .padding(.top, -8)
            .padding(.bottom, -6)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// What touch-and-hold shows: the whole clip on a raised card.
struct ClipPeek: View {
    let clip: Clip
    let meta: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(clip.title)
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
