import SwiftUI
import PhotosUI
import UIKit

struct ClipEditorView: View {
    @Environment(ClipStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    let request: EditorRequest

    @State private var draft: Clip
    @State private var tagText: String
    @State private var reminderOn: Bool
    @State private var reminderDate: Date
    @State private var repeatRule: RepeatRule
    @State private var photoItem: PhotosPickerItem?
    @State private var createdFiles: [String] = []
    @State private var loadingImage = false
    @State private var confirmDelete = false
    @FocusState private var focusedField: Field?

    enum Field { case title, content, tags }

    init(request: EditorRequest) {
        self.request = request
        _draft = State(initialValue: request.clip)
        _tagText = State(initialValue: request.clip.tags.map { "#\($0)" }.joined(separator: " "))
        _reminderOn = State(initialValue: request.clip.reminder != nil)
        _reminderDate = State(initialValue: request.clip.reminder?.date ?? ReminderPresets.defaultDate())
        _repeatRule = State(initialValue: request.clip.reminder?.repeatRule ?? .never)
    }

    private var canSave: Bool {
        switch draft.kind {
        case .image: return draft.imageFilename != nil
        case .text, .link: return !draft.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private var linkIsInvalid: Bool {
        draft.kind == .link && !draft.content.isEmpty && ContentClassifier.url(from: draft.content) == nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    kindPicker
                    contentSection
                    FieldBox(label: "Title") {
                        TextField(TitleSuggester.suggest(content: draft.content, kind: draft.kind), text: $draft.title)
                            .font(.system(size: 17))
                            .focused($focusedField, equals: .title)
                            .submitLabel(.next)
                            .onSubmit { focusedField = .tags }
                    }
                    categorySection
                    tagSection
                    pinToggle
                    reminderSection
                    if !request.isNew {
                        Button { confirmDelete = true } label: {
                            Label("Delete clip", systemImage: "trash")
                        }
                        .buttonStyle(PillButtonStyle(kind: .destructive))
                        .padding(.top, 8)
                    }
                }
                .padding(Theme.pagePadding)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle(request.isNew ? "New Clip" : "Edit Clip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.background, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { cancel() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .fontWeight(.semibold)
                        .disabled(!canSave)
                }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task { await loadPhoto(item) }
            }
            .onAppear {
                if request.isNew && draft.kind != .image && draft.content.isEmpty { focusedField = .content }
            }
            .confirmationDialog("Delete this clip?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    store.delete(draft.id)
                    dismiss()
                }
            }
        }
        .interactiveDismissDisabled(hasChanges)
    }

    private var hasChanges: Bool { draft != request.clip }

    // MARK: Sections

    private var kindPicker: some View {
        HStack(spacing: 8) {
            ForEach(ClipKind.allCases) { kind in
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { draft.kind = kind }
                } label: {
                    Label(kind.label, systemImage: kind.symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(draft.kind == kind ? Theme.onAccent : Theme.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: Theme.cornerControl).fill(draft.kind == kind ? Theme.accent : Theme.surface))
                        .overlay(RoundedRectangle(cornerRadius: Theme.cornerControl).strokeBorder(draft.kind == kind ? Color.clear : Theme.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(draft.kind == kind ? .isSelected : [])
            }
        }
    }

    @ViewBuilder
    private var contentSection: some View {
        switch draft.kind {
        case .text:
            FieldBox(label: "Text") {
                TextField("Type or paste the text you want to keep", text: $draft.content, axis: .vertical)
                    .font(.system(size: 17))
                    .lineLimit(4...14)
                    .focused($focusedField, equals: .content)
            }
            pasteHelper
        case .link:
            FieldBox(label: "Link") {
                TextField("https://", text: $draft.content)
                    .font(.system(size: 17))
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .content)
            }
            if linkIsInvalid {
                Text("That doesn't look like a web address. It will still be saved as text you can copy.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.danger)
            }
            pasteHelper
        case .image:
            VStack(alignment: .leading, spacing: 10) {
                Text("Image").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.textSecondary)
                if let file = draft.imageFilename {
                    ClipThumbnail(filename: file, maxPixel: 1200, contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: 280)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerControl, style: .continuous))
                } else if loadingImage {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                }
                HStack(spacing: 10) {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(draft.imageFilename == nil ? "Choose photo" : "Replace", systemImage: "photo.on.rectangle")
                    }
                    .buttonStyle(PillButtonStyle(kind: .outlined, height: 48))
                    Button { pasteImage() } label: {
                        Label("Paste image", systemImage: "doc.on.clipboard")
                    }
                    .buttonStyle(PillButtonStyle(kind: .outlined, height: 48))
                }
                FieldBox(label: "Note (optional)") {
                    TextField("What is this image?", text: $draft.content, axis: .vertical)
                        .font(.system(size: 17))
                        .lineLimit(1...4)
                }
            }
        }
    }

    private var pasteHelper: some View {
        Button {
            if let content = Clipboard.read() {
                switch content {
                case .text(let s):
                    draft.content = s
                    draft.kind = ContentClassifier.kind(for: s)
                case .link(let url):
                    draft.content = url.absoluteString
                    draft.kind = .link
                case .image(let data):
                    draft.kind = .image
                    storeImage(data)
                }
            } else {
                app.show(Toast(message: "Clipboard is empty"))
            }
        } label: {
            Label("Paste from clipboard", systemImage: "doc.on.clipboard")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Category").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.textSecondary)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    FilterChip(title: "None", isSelected: draft.categoryID == nil) { draft.categoryID = nil }
                    ForEach(store.categories) { category in
                        FilterChip(title: category.name, emoji: category.emoji, isSelected: draft.categoryID == category.id) {
                            draft.categoryID = category.id
                        }
                    }
                }
                .padding(.horizontal, Theme.pagePadding)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -Theme.pagePadding)
        }
    }

    private var tagSection: some View {
        let current = TagParser.parse(tagText)
        let suggestions = store.tagCounts.map(\.tag).filter { !current.contains($0) }.prefix(10)
        return VStack(alignment: .leading, spacing: 8) {
            FieldBox(label: "Tags") {
                TextField("#work #email", text: $tagText)
                    .font(.system(size: 17))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .tags)
                    .submitLabel(.done)
            }
            if !suggestions.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(Array(suggestions), id: \.self) { tag in
                            Button {
                                tagText = (current + [tag]).map { "#\($0)" }.joined(separator: " ")
                            } label: {
                                TagPill(tag: tag).frame(minHeight: 44)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private var pinToggle: some View {
        Toggle(isOn: $draft.isPinned) {
            Label("Pin to top", systemImage: "bookmark")
                .font(.system(size: 16))
                .foregroundStyle(Theme.textPrimary)
        }
        .tint(Theme.accent)
        .padding(.horizontal, 14)
        .frame(minHeight: 52)
        .background(RoundedRectangle(cornerRadius: Theme.cornerControl).fill(Theme.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: Theme.cornerControl).strokeBorder(Theme.border, lineWidth: 1))
    }

    private var reminderSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $reminderOn.animation()) {
                Label("Remind me", systemImage: "bell")
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.textPrimary)
            }
            .tint(Theme.accent)
            .frame(minHeight: 44)

            if reminderOn {
                DatePicker("When", selection: $reminderDate, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.textPrimary)
                Picker("Repeat", selection: $repeatRule) {
                    ForEach(RepeatRule.allCases) { rule in Text(rule.label).tag(rule) }
                }
                .pickerStyle(.segmented)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: Theme.cornerControl).fill(Theme.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: Theme.cornerControl).strokeBorder(Theme.border, lineWidth: 1))
    }

    // MARK: Actions

    private func loadPhoto(_ item: PhotosPickerItem) async {
        loadingImage = true
        defer { loadingImage = false; photoItem = nil }
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            app.show(Toast(message: "Couldn't load that photo"))
            return
        }
        storeImage(data)
    }

    private func pasteImage() {
        if case .image(let data) = Clipboard.read() {
            storeImage(data)
        } else {
            app.show(Toast(message: "No image on the clipboard"))
        }
    }

    /// Normalises to JPEG (max 2048 px) and saves it to disk.
    private func storeImage(_ data: Data) {
        guard let image = UIImage(data: data) else { return }
        let maxSide: CGFloat = 2048
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let target = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let resized = scale < 1 ? (image.preparingThumbnail(of: target) ?? image) : image
        guard let jpeg = resized.jpegData(compressionQuality: 0.88),
              let file = try? store.images.save(jpeg) else { return }
        if let previous = draft.imageFilename, createdFiles.contains(previous) {
            store.images.delete(previous)
        }
        createdFiles.append(file)
        draft.imageFilename = file
    }

    private func cancel() {
        for file in createdFiles where file != request.clip.imageFilename {
            store.images.delete(file)
        }
        dismiss()
    }

    private func save() async {
        var clip = draft
        clip.tags = TagParser.parse(tagText)
        clip.title = clip.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if clip.kind == .link, ContentClassifier.url(from: clip.content) == nil {
            clip.kind = .text
        }
        if clip.kind != .image, let file = clip.imageFilename {
            store.images.delete(file)
            clip.imageFilename = nil
        }
        if clip.kind == .link { clip.content = clip.content.trimmingCharacters(in: .whitespacesAndNewlines) }

        clip.reminder = reminderOn ? Reminder(date: reminderDate, repeatRule: repeatRule) : nil
        // Discard leftover image files from replaced picks.
        for file in createdFiles where file != clip.imageFilename { store.images.delete(file) }

        if clip.reminder != nil {
            let allowed = await NotificationPermission.request()
            if !allowed {
                app.show(Toast(message: "Turn on notifications in Settings to get reminders"))
            }
        }

        if request.isNew {
            store.add(clip)
        } else {
            store.update(clip)
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}
