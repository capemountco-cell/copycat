import SwiftUI
import UIKit

struct ClipDetailView: View {
    @Environment(ClipStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let clipID: UUID

    @State private var showCustomReminder = false
    @State private var customDate = ReminderPresets.defaultDate()
    @State private var customRepeat: RepeatRule = .never
    @State private var confirmDelete = false
    @State private var copiedFlash = false

    var body: some View {
        NavigationStack {
            Group {
                if let clip = store.clip(id: clipID) {
                    content(clip)
                } else {
                    EmptyStateView(symbol: "trash", title: "Clip deleted", message: "This clip is no longer in your library.")
                        .frame(maxHeight: .infinity)
                }
            }
            .background(Theme.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.background, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                if let clip = store.clip(id: clipID) {
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button {
                            store.togglePin(clip.id)
                        } label: {
                            Image(systemName: clip.isPinned ? "bookmark.fill" : "bookmark")
                        }
                        .accessibilityLabel(clip.isPinned ? "Unpin" : "Pin")
                        Button("Edit") {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { app.edit(clip) }
                        }
                    }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private func content(_ clip: Clip) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        if let category = store.category(id: clip.categoryID) { CategoryBadge(category: category) }
                        Label(clip.kind.label, systemImage: clip.kind.symbol)
                            .labelStyle(CompactLabelStyle())
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Text(clip.displayTitle)
                        .font(Theme.titleFont(28))
                        .foregroundStyle(Theme.textPrimary)
                        .textSelection(.enabled)
                    Text(meta(clip))
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.textSecondary)
                }

                clipBody(of: clip)

                if !clip.tags.isEmpty {
                    FlowTags(tags: clip.tags)
                }

                HStack(spacing: 12) {
                    Button {
                        app.copy(clip, store: store)
                        withAnimation { copiedFlash = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { withAnimation { copiedFlash = false } }
                    } label: {
                        Label(copiedFlash ? "Copied" : "Copy", systemImage: copiedFlash ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(PillButtonStyle(kind: .filled))

                    shareButton(clip)
                }

                if clip.kind == .link, let url = ContentClassifier.url(from: clip.content) {
                    Button { openURL(url) } label: {
                        Label("Open link", systemImage: "safari")
                    }
                    .buttonStyle(PillButtonStyle(kind: .outlined))
                }

                reminderCard(clip)

                Button { confirmDelete = true } label: {
                    Label("Delete clip", systemImage: "trash")
                }
                .buttonStyle(PillButtonStyle(kind: .destructive))
                .confirmationDialog("Delete this clip?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) {
                        store.delete(clip.id)
                        dismiss()
                    }
                }
            }
            .padding(Theme.pagePadding)
        }
        .sheet(isPresented: $showCustomReminder) {
            customReminderSheet(clip)
        }
    }

    @ViewBuilder
    private func clipBody(of clip: Clip) -> some View {
        switch clip.kind {
        case .image:
            if let file = clip.imageFilename {
                ClipThumbnail(filename: file, maxPixel: 1600, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.cornerCard, style: .continuous))
            }
            if !clip.content.isEmpty { contentBox(clip.content) }
        case .link:
            contentBox(clip.content, color: CategoryColor.blue.color)
        case .text:
            contentBox(clip.content)
        }
    }

    private func contentBox(_ text: String, color: Color = Theme.textPrimary) -> some View {
        Text(text)
            .font(.system(size: 17))
            .foregroundStyle(color)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: Theme.cornerCard, style: .continuous).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.cornerCard, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
    }

    @ViewBuilder
    private func shareButton(_ clip: Clip) -> some View {
        switch clip.kind {
        case .image:
            if let file = clip.imageFilename {
                ShareLink(item: store.images.url(for: file)) { Label("Share", systemImage: "square.and.arrow.up") }
                    .buttonStyle(PillButtonStyle(kind: .outlined))
            }
        case .link:
            if let url = ContentClassifier.url(from: clip.content) {
                ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }
                    .buttonStyle(PillButtonStyle(kind: .outlined))
            } else {
                ShareLink(item: clip.content) { Label("Share", systemImage: "square.and.arrow.up") }
                    .buttonStyle(PillButtonStyle(kind: .outlined))
            }
        case .text:
            ShareLink(item: clip.content) { Label("Share", systemImage: "square.and.arrow.up") }
                .buttonStyle(PillButtonStyle(kind: .outlined))
        }
    }

    private func meta(_ clip: Clip) -> String {
        var parts = ["Saved \(RelativeTime.string(from: clip.createdAt))"]
        if clip.copyCount > 0 {
            parts.append(clip.copyCount == 1 ? "copied once" : "copied \(clip.copyCount) times")
        }
        return parts.joined(separator: " · ")
    }

    private func reminderCard(_ clip: Clip) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Reminder", systemImage: "bell")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                if clip.reminder != nil {
                    Button("Remove") { store.setReminder(nil, for: clip.id) }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.danger)
                        .frame(minHeight: 44)
                }
            }
            if let reminder = clip.reminder, let next = reminder.nextFireDate(after: Date()) {
                Text("\(RelativeTime.upcoming(next)) · \(reminder.repeatRule.label)")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.accent)
            } else {
                Text("Get a notification for this clip.")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.textSecondary)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(ReminderPresets.presets()) { preset in
                    Button {
                        Task { await setReminder(Reminder(date: preset.date), clip: clip) }
                    } label: {
                        VStack(spacing: 2) {
                            Text(preset.label).font(.system(size: 15, weight: .semibold))
                            Text(preset.date.formatted(.dateTime.weekday(.abbreviated).hour().minute()))
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(RoundedRectangle(cornerRadius: Theme.cornerControl).fill(Theme.surfaceRaised))
                        .overlay(RoundedRectangle(cornerRadius: Theme.cornerControl).strokeBorder(Theme.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            Button {
                customDate = clip.reminder?.date ?? ReminderPresets.defaultDate()
                if customDate < Date() { customDate = ReminderPresets.defaultDate() }
                customRepeat = clip.reminder?.repeatRule ?? .never
                showCustomReminder = true
            } label: {
                Label("Pick date & time", systemImage: "calendar")
            }
            .buttonStyle(PillButtonStyle(kind: .outlined, height: 48))
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: Theme.cornerCard, style: .continuous).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: Theme.cornerCard, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
    }

    private func customReminderSheet(_ clip: Clip) -> some View {
        NavigationStack {
            VStack(spacing: 20) {
                DatePicker("When", selection: $customDate, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.graphical)
                    .tint(Theme.accent)
                Picker("Repeat", selection: $customRepeat) {
                    ForEach(RepeatRule.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                Spacer()
            }
            .padding(Theme.pagePadding)
            .background(Theme.background)
            .navigationTitle("Reminder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showCustomReminder = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Set") {
                        showCustomReminder = false
                        Task { await setReminder(Reminder(date: customDate, repeatRule: customRepeat), clip: clip) }
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.large])
    }

    private func setReminder(_ reminder: Reminder, clip: Clip) async {
        let allowed = await NotificationPermission.request()
        store.setReminder(reminder, for: clip.id)
        UINotificationFeedbackGenerator().notificationOccurred(allowed ? .success : .warning)
        if !allowed {
            app.show(Toast(message: "Turn on notifications in Settings to get reminders"))
        }
    }
}

/// Wrapping row of tag pills.
struct FlowTags: View {
    var tags: [String]
    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(tags, id: \.self) { TagPill(tag: $0) }
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                y += rowHeight + spacing
                x = 0
                rowHeight = 0
            }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: min(widest, maxWidth), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += rowHeight + spacing
                x = bounds.minX
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
