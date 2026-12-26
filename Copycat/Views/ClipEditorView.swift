import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers

/// New clip and Edit clip.
struct ClipEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<ClipCategory> { $0.deletedAt == nil }, sort: \ClipCategory.sortOrder)
    private var categories: [ClipCategory]

    let editingID: UUID?
    let prefill: ImportedClip?

    @State private var mode: EditorMode = .text
    @State private var content = ""
    @State private var quickText = ""
    @State private var link = ""
    @State private var note = ""
    @State private var title = ""
    @State private var imageData: Data?
    @State private var categoryIDs: [UUID] = []
    @State private var tags: [String] = []
    @State private var tagDraft = ""
    @State private var pinned = false
    @State private var remind = false
    @State private var remindAt: Date?
    @State private var repeatRule: RepeatRule = .once
    @State private var showReminder = false
    @State private var photo: PhotosPickerItem?
    @State private var loaded = false
    @FocusState private var focus: Field?

    private enum Field { case content, link, note, title, tags }

    /// Media covers both links and images; which one is decided by what's filled in.
    private var kind: ClipKind {
        switch mode {
        case .text: return .text
        case .media: return imageData != nil ? .image : .link
        case .quick: return .text // Not used: QuickComposer decides from what was typed.
        case .todo: return .todo
        }
    }

    private var canSave: Bool {
        switch kind {
        case .text: return !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .link: return ClipText.normalizedURL(link) != nil
        case .image: return imageData != nil
        case .todo: return false
        }
    }

    private var modes: [(EditorMode, String, String?)] {
        let all: [EditorMode] = editingID == nil ? [.text, .quick, .todo] : [.text, .media]
        return all.map { ($0, $0.label, $0.symbol) }
    }

    var body: some View {
        Group {
            switch mode {
            case .todo: TodoComposer(mode: $mode, modes: modes)
            case .quick: QuickComposer(mode: $mode, text: $quickText, modes: modes)
            case .text, .media: clipForm
            }
        }
        .onChange(of: mode) { old, new in
            // Switching to Text to add a title or category keeps what was typed in Quick.
            if old == .quick, new == .text, content.isEmpty { content = quickText }
        }
    }

    private var clipForm: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Segmented(options: modes, selection: $mode)
                    contentField
                    titleField
                    categoryField
                    tagsField
                    optionsGroup
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Palette.sheet)
        .onAppear(perform: load)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    imageData = ClipboardImporter.compress(image)
                }
            }
        }
        .sheet(isPresented: $showReminder) {
            ReminderSheet(initialDate: remindAt, initialRule: repeatRule) { date, rule in
                remindAt = date
                repeatRule = rule
                remind = true
            }
            .presentationDetents([.large])
            .sheetChrome()
        }
    }

    // MARK: Pieces

    private var topBar: some View {
        HStack {
            Button("Cancel") { dismiss() }
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Palette.muted)
                .frame(minHeight: 44)
            Spacer()
            Text(editingID == nil ? "New clip" : "Edit clip")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.text)
            Spacer()
            Button("Save", action: save)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(canSave ? Color.black : Palette.muted)
                .padding(.horizontal, 18)
                .frame(minHeight: 36)
                .background(canSave ? Palette.text : Palette.raised, in: Capsule())
                .disabled(!canSave)
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var contentField: some View {
        switch kind {
        case .todo:
            EmptyView()
        case .text:
            VStack(alignment: .leading, spacing: 0) {
                FieldLabel(text: "Text").padding(.horizontal, 14).padding(.top, 12)
                ZStack(alignment: .topLeading) {
                    if content.isEmpty {
                        Text("Type or paste what you want to keep")
                            .font(.system(size: 16))
                            .foregroundStyle(Palette.muted)
                            .padding(.horizontal, 14).padding(.top, 8)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $content)
                        .font(.system(size: 16))
                        .foregroundStyle(Palette.text)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 120)
                        .padding(.horizontal, 9)
                        .focused($focus, equals: .content)
                }
                pasteFooter(types: [.plainText, .url])
            }
            .fieldBackground(radius: 16)
        case .link:
            VStack(alignment: .leading, spacing: 0) {
                FieldLabel(text: "Link").padding(.horizontal, 14).padding(.top, 12)
                TextField("", text: $link, prompt: Text("https://").foregroundStyle(Palette.muted))
                    .font(.system(size: 16))
                    .foregroundStyle(Palette.text)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .link)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                pasteFooter(types: [.url, .plainText])
            }
            .fieldBackground(radius: 16)
            VStack(alignment: .leading, spacing: 8) {
                FieldLabel(text: "Or an image")
                imageButtons
            }
        case .image:
            VStack(alignment: .leading, spacing: 12) {
                if let imageData, let image = UIImage(data: imageData) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 220)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(alignment: .topTrailing) {
                            Button { self.imageData = nil; photo = nil } label: {
                                Image(systemName: "xmark").font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(.black)
                                    .frame(width: 30, height: 30)
                                    .background(Palette.text, in: Circle())
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Remove image")
                        }
                }
                imageButtons
                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: "Note · optional")
                    TextField("", text: $note, prompt: Text("What is this image?").foregroundStyle(Palette.muted))
                        .font(.system(size: 16))
                        .foregroundStyle(Palette.text)
                        .focused($focus, equals: .note)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 46)
                        .fieldBackground()
                }
            }
        }
    }

    private var imageButtons: some View {
        HStack(spacing: 10) {
            PhotosPicker(selection: $photo, matching: .images) {
                Label("Choose photo", systemImage: "photo.on.rectangle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryButtonStyle())
            PasteButton(supportedContentTypes: [.image]) { providers in
                Task { @MainActor in
                    if let imported = await ClipboardImporter.load(from: providers), imported.kind == .image {
                        imageData = imported.imageData
                    }
                }
            }
            .buttonBorderShape(.capsule)
            .tint(Palette.raised)
            .labelStyle(.titleAndIcon)
        }
    }

    private func pasteFooter(types: [UTType]) -> some View {
        HStack {
            Text(model.clipboardKind == nil ? "Paste replaces what's here" : "Clipboard has \(model.clipboardKind == .image ? "an image" : "text")")
                .font(.system(size: 12))
                .foregroundStyle(Palette.muted)
            Spacer()
            PasteButton(supportedContentTypes: types) { providers in
                Task { @MainActor in
                    guard let imported = await ClipboardImporter.load(from: providers) else { return }
                    if imported.kind == .link {
                        link = imported.content
                        if mode == .text { content = imported.content }
                    } else {
                        content = imported.content
                    }
                }
            }
            .buttonBorderShape(.capsule)
            .labelStyle(.titleAndIcon)
            .tint(Palette.raised)
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .padding(.vertical, 8)
        .overlay(alignment: .top) { Rectangle().fill(Palette.line).frame(height: 1) }
    }

    private var titleField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                FieldLabel(text: "Title")
                Text("· optional").font(.system(size: 12)).foregroundStyle(Palette.muted)
            }
            TextField("", text: $title, prompt: Text(placeholderTitle).foregroundStyle(Palette.muted))
                .font(.system(size: 16))
                .foregroundStyle(Palette.text)
                .focused($focus, equals: .title)
                .submitLabel(.next)
                .onSubmit { focus = .tags }
                .padding(.horizontal, 14)
                .frame(minHeight: 46)
                .fieldBackground()
        }
    }

    private var placeholderTitle: String {
        let source = kind == .link ? link : (kind == .image ? note : content)
        let derived = ClipText.displayTitle(custom: "", content: source, kind: kind)
        return source.isEmpty ? "Untitled" : derived
    }

    private var categoryField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                FieldLabel(text: "Category")
                Text("· pick any").font(.system(size: 12)).foregroundStyle(Palette.muted)
            }
            FlowLayout(spacing: 8) {
                Chip(title: "None", selected: categoryIDs.isEmpty) { categoryIDs = [] }
                ForEach(categories) { category in
                    Chip(title: category.name, selected: categoryIDs.contains(category.id)) {
                        withAnimation(.snappy(duration: 0.15)) {
                            categoryIDs = CategoryPick.toggle(category.id, in: categoryIDs)
                        }
                    }
                }
            }
        }
    }

    private var tagsField: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: "Tags")
            FlowLayout(spacing: 6) {
                ForEach(tags, id: \.self) { tag in
                    Button { tags.removeAll { $0 == tag } } label: {
                        HStack(spacing: 6) {
                            Text("#\(tag)").foregroundStyle(Palette.text)
                            Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Palette.muted)
                        }
                        .font(.system(size: 14, weight: .medium))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 32)
                        .background(Palette.raised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove tag \(tag)")
                }
                TextField("", text: $tagDraft, prompt: Text(tags.isEmpty ? "#work #email" : "Add tag").foregroundStyle(Palette.muted))
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .tags)
                    .submitLabel(.done)
                    .frame(minWidth: 110, minHeight: 32)
                    .onSubmit(commitTags)
                    .onChange(of: tagDraft) { _, value in
                        if value.last == " " || value.last == "," { commitTags() }
                    }
            }
            .padding(8)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .fieldBackground()
        }
    }

    private var optionsGroup: some View {
        VStack(spacing: 0) {
            Toggle(isOn: $pinned) {
                Label("Pin to top", systemImage: "pin").foregroundStyle(Palette.text)
            }
            .toggleStyle(CopycatToggleStyle())
            .padding(.horizontal, 14)
            .frame(minHeight: 54)

            Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 44)

            Toggle(isOn: Binding(get: { remind }, set: { on in
                if on {
                    if remindAt == nil { remindAt = ReminderMath().presets(now: .now)[1].date }
                    remind = true
                } else {
                    remind = false
                }
            })) {
                HStack(spacing: 8) {
                    Label("Remind me", systemImage: "bell").foregroundStyle(Palette.text)
                    if remind, let remindAt {
                        Button {
                            showReminder = true
                        } label: {
                            ReminderBadge(text: ReminderMath().reminderLabel(anchor: remindAt, rule: repeatRule, now: .now) ?? "Pick a time")
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Change the reminder time")
                    }
                }
            }
            .toggleStyle(CopycatToggleStyle())
            .padding(.horizontal, 14)
            .frame(minHeight: 54)
        }
        .font(.system(size: 16, weight: .medium))
        .fieldBackground(radius: 16)
    }

    // MARK: Load & save

    private func commitTags() {
        let new = ClipText.parseTags(tagDraft)
        for tag in new where !tags.contains(tag) { tags.append(tag) }
        tagDraft = ""
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let editingID, let clip = model.clip(editingID) {
            mode = EditorMode(clip.kind)
            switch clip.kind {
            case .text, .todo: content = clip.content
            case .link: link = clip.content
            case .image: note = clip.content; imageData = clip.imageData
            }
            title = clip.customTitle
            categoryIDs = clip.categoryIDs
            tags = clip.tags
            pinned = clip.pinned
            remindAt = clip.remindAt
            remind = clip.remindAt != nil
            repeatRule = clip.repeatRule
            return
        }
        categoryIDs = model.chip.map { [$0] } ?? []
        if let prefill {
            mode = EditorMode(prefill.kind)
            switch prefill.kind {
            case .text, .todo: content = prefill.content
            case .link: link = prefill.content
            case .image: imageData = prefill.imageData
            }
        } else {
            focus = .content
        }
    }

    private func save() {
        commitTags()
        guard canSave else { return }
        let body: String
        switch kind {
        case .text, .todo: body = content
        case .link: body = ClipText.normalizedURL(link)?.absoluteString ?? link
        case .image: body = note.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let reminder = remind ? remindAt : nil
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)

        if let editingID, let clip = model.clip(editingID) {
            clip.kind = kind
            clip.content = body
            clip.customTitle = trimmedTitle
            clip.imageData = kind == .image ? imageData : nil
            clip.categoryIDs = categoryIDs
            clip.tags = tags
            clip.pinned = pinned
            clip.remindAt = reminder
            clip.repeatRule = reminder == nil ? .once : repeatRule
            clip.touch()
            model.didChange()
            if reminder != nil {
                Task { _ = await ReminderScheduler.requestAuthorization(); model.scheduleReminder(for: clip) }
            } else {
                ReminderScheduler.cancel(id: clip.id)
            }
        } else {
            let clip = Clip(kind: kind, content: body, customTitle: trimmedTitle,
                            imageData: kind == .image ? imageData : nil, categoryID: categoryIDs.first,
                            tags: tags, pinned: pinned, remindAt: reminder,
                            repeatRule: reminder == nil ? .once : repeatRule)
            clip.categoryIDs = categoryIDs
            model.insert(clip)
            if reminder != nil {
                Task { _ = await ReminderScheduler.requestAuthorization(); model.scheduleReminder(for: clip) }
            }
        }
        dismiss()
    }
}

/// The choices at the top of the editor: Text, Quick and To-do for a new clip,
/// Text and Media when editing one that already exists.
enum EditorMode: Hashable {
    case text, quick, media, todo

    init(_ kind: ClipKind) {
        switch kind {
        case .text: self = .text
        case .link, .image: self = .media
        case .todo: self = .todo
        }
    }

    var label: String {
        switch self {
        case .text: return "Text"
        case .quick: return "Quick"
        case .media: return "Media"
        case .todo: return "To-do"
        }
    }

    var symbol: String {
        switch self {
        case .text: return "text.alignleft"
        case .quick: return "bolt.fill"
        case .media: return "photo.on.rectangle"
        case .todo: return "checklist"
        }
    }
}
