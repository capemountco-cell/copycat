import SwiftUI
import SwiftData

struct ClipDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let clipID: UUID

    @State private var showReminder = false
    @State private var confirmDelete = false
    @State private var now = Date()

    var body: some View {
        if let clip = model.clip(clipID), clip.deletedAt == nil {
            content(clip)
        } else {
            VStack(spacing: 16) {
                Text("This clip was deleted.").foregroundStyle(Palette.muted)
                Button("Close") { dismiss() }.buttonStyle(SecondaryButtonStyle())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.sheet)
        }
    }

    private func content(_ clip: Clip) -> some View {
        VStack(spacing: 0) {
            topBar(clip)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    metaRow(clip)
                    Text(clip.title)
                        .font(.system(size: 26, weight: .bold))
                        .tracking(-0.5)
                        .foregroundStyle(Palette.text)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    body(of: clip)
                    actions(clip)
                    reminderCard(clip)
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 32)
            }
        }
        .background(Palette.sheet)
        .sheet(isPresented: $showReminder) {
            ReminderSheet(initialDate: clip.remindAt, initialRule: clip.repeatRule) { date, rule in
                model.setReminder(clip, at: date, rule: rule)
            }
            .presentationDetents([.large])
            .sheetChrome()
        }
        .confirmationDialog("Delete this clip?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete clip", role: .destructive) {
                model.delete(clip)
                dismiss()
            }
        } message: {
            Text("You can undo for a few seconds afterwards.")
        }
    }

    private func topBar(_ clip: Clip) -> some View {
        HStack(spacing: 8) {
            CircleIconButton(symbol: "xmark", label: "Close") { dismiss() }
            Spacer()
            Button { model.togglePin(clip) } label: {
                Label(clip.pinned ? "Pinned" : "Pin", systemImage: clip.pinned ? "pin.fill" : "pin")
                    .font(.system(size: 14, weight: .semibold))
            }
            .buttonStyle(SecondaryButtonStyle(height: 44))
            .accessibilityHint(clip.pinned ? "Unpins the clip" : "Pins the clip to the top")
            Button("Edit") { model.sheet = .edit(clip.id) }
                .buttonStyle(SecondaryButtonStyle(height: 44))
            Menu {
                ShareLink(item: shareText(clip)) { Label("Share", systemImage: "square.and.arrow.up") }
                Button(role: .destructive) { confirmDelete = true } label: { Label("Delete", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Palette.text)
                    .frame(width: 44, height: 44)
                    .background(Palette.raised, in: Circle())
            }
            .accessibilityLabel("More actions")
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    private func metaRow(_ clip: Clip) -> some View {
        FlowLayout(spacing: 8) {
            ForEach(clip.categoryIDs, id: \.self) { id in
                if let category = model.category(id), category.deletedAt == nil {
                    pill(category.name)
                }
            }
            ForEach(clip.tags, id: \.self) { pill("#\($0)") }
            Text("Saved \(clip.createdAt.formatted(.relative(presentation: .named)))")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.muted)
                .frame(minHeight: 26)
        }
    }

    private func pill(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Palette.text)
            .padding(.horizontal, 10)
            .frame(minHeight: 26)
            .background(Palette.raised, in: Capsule())
    }

    @ViewBuilder
    private func body(of clip: Clip) -> some View {
        switch clip.kind {
        case .text, .todo:
            Text(clip.content)
                .font(.system(size: 16))
                .lineSpacing(5)
                .foregroundStyle(Palette.body)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        case .link:
            Button {
                if let url = clip.url { openURL(url) }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "link").foregroundStyle(Palette.muted)
                    Text(clip.content)
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.body)
                        .underline()
                        .multilineTextAlignment(.leading)
                        .lineLimit(3)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right").foregroundStyle(Palette.muted)
                }
                .padding(16)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open link \(clip.content)")
        case .image:
            VStack(alignment: .leading, spacing: 10) {
                if let data = clip.imageData, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .accessibilityLabel(clip.content.isEmpty ? "Image" : clip.content)
                } else {
                    Text("This image was saved on another device.")
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.muted)
                        .frame(maxWidth: .infinity, minHeight: 120)
                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                if !clip.content.isEmpty {
                    Text(clip.content).font(.system(size: 15)).foregroundStyle(Palette.body)
                }
            }
        }
    }

    private func actions(_ clip: Clip) -> some View {
        HStack(spacing: 10) {
            Button { model.copy(clip) } label: {
                Label(model.copiedID == clip.id ? "Copied" : "Copy",
                      systemImage: model.copiedID == clip.id ? "checkmark" : "doc.on.doc")
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(PrimaryButtonStyle())

            ShareLink(item: shareText(clip)) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .frame(width: 54, height: 54)
                    .background(Palette.raised, in: Circle())
            }
            .accessibilityLabel("Share")
        }
    }

    private func shareText(_ clip: Clip) -> String {
        clip.kind == .image ? (clip.content.isEmpty ? clip.title : clip.content) : clip.content
    }

    private func reminderCard(_ clip: Clip) -> some View {
        let presets = model.math.presets(now: now)
        let status = model.reminderLabel(for: clip, now: now)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Remind me", systemImage: "bell")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Spacer()
                if status != nil {
                    Button("Remove") { model.clearReminder(clip) }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                        .frame(minHeight: 44)
                }
                Button("Custom…") { showReminder = true }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .frame(minHeight: 44)
                    .padding(.leading, 8)
            }
            if let status {
                ReminderBadge(text: "Reminder set for \(status)")
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(presets) { preset in
                    let on = clip.remindAt.map { abs($0.timeIntervalSince(preset.date)) < 60 } ?? false
                    Button { model.setReminder(clip, at: preset.date, rule: .once) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.label).font(.system(size: 15, weight: .semibold))
                            Text(shortLabel(preset.date))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(on ? Color(hex: 0x3F3F46) : Palette.muted)
                        }
                        .foregroundStyle(on ? .black : Palette.text)
                        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                        .padding(.horizontal, 12)
                        .background(on ? Palette.text : Palette.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .padding(16)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onAppear { now = .now }
    }

    private func shortLabel(_ date: Date) -> String {
        "\(date.formatted(.dateTime.weekday(.abbreviated))) \(model.math.timeString(date))"
    }
}
