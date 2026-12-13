import SwiftUI
import UIKit

/// Loads a downsampled image for an image clip off the main thread.
struct ClipThumbnail: View {
    @Environment(ClipStore.self) private var store
    var filename: String
    var maxPixel: CGFloat = 600
    var contentMode: ContentMode = .fill
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                Theme.surfaceRaised
                ProgressView().tint(Theme.textSecondary)
            }
        }
        .task(id: filename) {
            let url = store.images.url(for: filename)
            let size = CGSize(width: maxPixel, height: maxPixel)
            image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                guard let data = try? Data(contentsOf: url), let full = UIImage(data: data) else { return nil }
                return full.preparingThumbnail(of: full.size.fitting(in: size)) ?? full
            }.value
        }
        .accessibilityLabel("Image")
    }
}

private extension CGSize {
    func fitting(in bounds: CGSize) -> CGSize {
        guard width > 0, height > 0 else { return bounds }
        let scale = min(1, min(bounds.width / width, bounds.height / height))
        return CGSize(width: width * scale, height: height * scale)
    }
}

/// The card used in every clip list: colour bar, title, preview, category, time and a Copy button.
struct ClipCard: View {
    @Environment(ClipStore.self) private var store
    @Environment(AppState.self) private var app
    var clip: Clip
    var showsCategory = true

    private var category: Category? { store.category(id: clip.categoryID) }
    private var barColor: Color { category?.color.color ?? Theme.accent }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(barColor)
                .frame(width: 5)

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        if clip.isPinned {
                            Label("Pinned", systemImage: "bookmark.fill")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Theme.textSecondary)
                                .labelStyle(CompactLabelStyle())
                        }
                        Text(clip.displayTitle)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 8)
                    CopyButton { app.copy(clip, store: store) }
                        .padding(.top, -4)
                        .padding(.trailing, -4)
                }

                preview

                HStack(spacing: 6) {
                    if showsCategory, let category { CategoryBadge(category: category) }
                    if let tag = clip.tags.first { TagPill(tag: tag) }
                    if clip.tags.count > 1 {
                        Text("+\(clip.tags.count - 1)")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    Spacer(minLength: 4)
                    if let next = clip.reminder?.nextFireDate(after: Date()) {
                        Label(RelativeTime.upcoming(next), systemImage: clip.reminder?.repeatRule == .never ? "bell.fill" : "repeat")
                            .labelStyle(CompactLabelStyle())
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.accent)
                            .lineLimit(1)
                    } else {
                        Text(RelativeTime.string(from: clip.lastActivity))
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 12)
            .padding(.vertical, 14)
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cornerCard, style: .continuous)
                .strokeBorder(Theme.border, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: Theme.cornerCard, style: .continuous))
        .onTapGesture { app.detail = ClipRef(id: clip.id) }
        .contextMenu { ClipContextMenu(clip: clip) }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Copy") { app.copy(clip, store: store) }
        .accessibilityAction(named: "Open") { app.detail = ClipRef(id: clip.id) }
    }

    @ViewBuilder
    private var preview: some View {
        switch clip.kind {
        case .text:
            if !clip.content.isEmpty && clip.content != clip.displayTitle {
                Text(clip.content)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
            }
        case .link:
            HStack(spacing: 6) {
                Image(systemName: "link")
                    .font(.system(size: 13, weight: .semibold))
                Text(clip.content)
                    .font(.system(size: 15))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .foregroundStyle(CategoryColor.blue.color)
        case .image:
            if let file = clip.imageFilename {
                ClipThumbnail(filename: file, maxPixel: 500)
                    .frame(height: 120)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            if !clip.content.isEmpty {
                Text(clip.content)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
        }
    }
}

struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.font(.system(size: 11, weight: .semibold))
            configuration.title
        }
    }
}

struct ClipContextMenu: View {
    @Environment(ClipStore.self) private var store
    @Environment(AppState.self) private var app
    var clip: Clip

    var body: some View {
        Button { app.copy(clip, store: store) } label: { Label("Copy", systemImage: "doc.on.doc") }
        Button { store.togglePin(clip.id) } label: {
            Label(clip.isPinned ? "Unpin" : "Pin", systemImage: clip.isPinned ? "bookmark.slash" : "bookmark")
        }
        Button { app.edit(clip) } label: { Label("Edit", systemImage: "pencil") }
        Button { app.detail = ClipRef(id: clip.id) } label: { Label("Set reminder", systemImage: "bell") }
        Divider()
        Button(role: .destructive) { store.delete(clip.id) } label: { Label("Delete", systemImage: "trash") }
    }
}

/// A vertical stack of clip cards.
struct ClipList: View {
    var clips: [Clip]
    var showsCategory = true
    var body: some View {
        LazyVStack(spacing: 12) {
            ForEach(clips) { clip in
                ClipCard(clip: clip, showsCategory: showsCategory)
            }
        }
    }
}
