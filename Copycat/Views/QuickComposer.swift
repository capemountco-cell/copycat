import SwiftUI
import PhotosUI

/// New clip → Quick. One short line and one tap to save; no title, category or tags.
/// A link is recognised by itself. Paste and Photo save straight away, and the toast offers Undo.
struct QuickComposer: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Binding var mode: EditorMode
    @Binding var text: String
    let modes: [(EditorMode, String, String?)]

    @State private var photo: PhotosPickerItem?
    @State private var working = false
    @State private var message: String?
    @FocusState private var focused: Bool

    private var ready: ImportedClip? { ClipboardImporter.quickClip(text: text) }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Segmented(options: modes, selection: $mode)
                    field
                    Button("Save", action: submit)
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(ready == nil || working)
                        .opacity(ready == nil || working ? 0.4 : 1)
                    shortcuts
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Palette.sheet)
        .onAppear { focused = true }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task { await save(photo: item) }
        }
    }

    // MARK: Pieces

    private var topBar: some View {
        ZStack {
            Text("Quick clip")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.text)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button("Cancel") { dismiss() }
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .frame(minHeight: 44)
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var field: some View {
        TextField("", text: $text, prompt: Text("Code, address, link…").foregroundStyle(Palette.muted))
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(Palette.text)
            .focused($focused)
            .submitLabel(.done)
            .onSubmit(submit)
            .padding(.horizontal, 16)
            .frame(minHeight: 60)
            .fieldBackground(radius: 16)
            .accessibilityLabel("Quick clip")
    }

    private var shortcuts: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                // Pasting saves the clipboard by itself, so it's only offered while nothing is typed.
                if ready == nil {
                    PasteButton(supportedContentTypes: [.image, .url, .plainText]) { providers in
                        Task { @MainActor in await paste(providers) }
                    }
                    .buttonBorderShape(.capsule)
                    .labelStyle(.titleAndIcon)
                    .tint(Palette.raised)
                }
                PhotosPicker(selection: $photo, matching: .images) {
                    Label("Photo", systemImage: "photo")
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            .disabled(working)
            Text(message ?? (ready == nil ? "Paste or a photo saves straight away." : "A photo saves straight away, with this as its note."))
                .font(.system(size: 13))
                .foregroundStyle(message == nil ? Palette.muted : Palette.body)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Actions

    private func submit() {
        guard !working, let ready else { return }
        finish(ready, fromClipboard: false)
    }

    private func paste(_ providers: [NSItemProvider]) async {
        guard !working else { return }
        working = true
        defer { working = false }
        if let imported = await ClipboardImporter.load(from: providers) {
            finish(imported, fromClipboard: true)
        } else {
            message = "There was nothing to save on the clipboard."
        }
    }

    private func save(photo item: PhotosPickerItem) async {
        working = true
        defer { working = false }
        if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data),
           let compressed = ClipboardImporter.compress(image) {
            let note = text.trimmingCharacters(in: .whitespacesAndNewlines)
            finish(ImportedClip(kind: .image, content: note, imageData: compressed), fromClipboard: false)
        } else {
            photo = nil
            message = "That photo couldn't be loaded. Try another one."
        }
    }

    private func finish(_ clip: ImportedClip, fromClipboard: Bool) {
        model.save(imported: clip, fromClipboard: fromClipboard)
        dismiss()
    }
}
