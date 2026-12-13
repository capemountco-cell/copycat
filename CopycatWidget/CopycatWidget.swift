import WidgetKit
import SwiftUI

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: .now, snapshot: WidgetSnapshot(
            recent: [WidgetClip(id: UUID(), title: "Trade timing notes", reminder: nil),
                     WidgetClip(id: UUID(), title: "linear.app/copycat", reminder: nil),
                     WidgetClip(id: UUID(), title: "Polym", reminder: nil)],
            pinned: WidgetClip(id: UUID(), title: "Redesign UI to match the reference", reminder: "Today 6:00 PM"),
            updatedAt: .now))
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        let stored = SharedContainer.read()
        completion(context.isPreview && stored.recent.isEmpty ? placeholder(in: context) : SnapshotEntry(date: .now, snapshot: stored))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        // The app reloads timelines whenever clips change; refresh hourly as a fallback.
        let entry = SnapshotEntry(date: .now, snapshot: SharedContainer.read())
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(3600))))
    }
}

// MARK: Recent clips (medium)

struct RecentClipsView: View {
    let entry: SnapshotEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Copycat").font(.system(size: 13, weight: .bold))
                Spacer()
                Text("Tap to copy").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.muted)
            }
            .foregroundStyle(Palette.text)
            if entry.snapshot.recent.isEmpty {
                Spacer()
                EmptyWidgetText()
                Spacer()
            } else {
                ForEach(entry.snapshot.recent.prefix(3)) { clip in
                    Link(destination: DeepLink.copy(clip.id).url) {
                        HStack(spacing: 10) {
                            Text(clip.title)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Palette.text)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Image(systemName: "doc.on.doc").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
                        }
                        .padding(.horizontal, 10)
                        .frame(maxHeight: .infinity)
                        .background(Palette.raised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
    }
}

// MARK: Quick save (small)

struct QuickSaveView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.black)
                .frame(width: 34, height: 34)
                .background(Palette.text, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            Spacer()
            Text("Save clipboard").font(.system(size: 17, weight: .bold)).foregroundStyle(Palette.text)
            Text("One tap").font(.system(size: 12)).foregroundStyle(Palette.muted).padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(DeepLink.saveClipboard.url)
    }
}

// MARK: Pinned clip (small)

struct PinnedClipView: View {
    let entry: SnapshotEntry

    var body: some View {
        if let clip = entry.snapshot.pinned ?? entry.snapshot.recent.first {
            VStack(alignment: .leading, spacing: 0) {
                Label(entry.snapshot.pinned == nil ? "Latest" : "Pinned", systemImage: entry.snapshot.pinned == nil ? "clock" : "pin.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Text(clip.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(3)
                    .padding(.top, 8)
                if let reminder = clip.reminder {
                    Text(reminder)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.reminder)
                        .lineLimit(1)
                        .padding(.top, 4)
                }
                Spacer(minLength: 6)
                Text("Copy")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .background(Palette.text, in: Capsule())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(DeepLink.copy(clip.id).url)
        } else {
            VStack(alignment: .leading) {
                Text("Copycat").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.text)
                Spacer()
                EmptyWidgetText()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(DeepLink.newClip.url)
        }
    }
}

struct EmptyWidgetText: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Nothing saved yet").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.text)
            Text("Copy anything, then save it in Copycat.").font(.system(size: 12)).foregroundStyle(Palette.muted)
        }
    }
}

// MARK: Widgets

struct RecentClipsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CopycatRecent", provider: SnapshotProvider()) { entry in
            RecentClipsView(entry: entry).containerBackground(Color(hex: 0x0A0A0B), for: .widget)
        }
        .configurationDisplayName("Recent clips")
        .description("Your last three clips. Tap one to copy it.")
        .supportedFamilies([.systemMedium])
    }
}

struct QuickSaveWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CopycatQuickSave", provider: SnapshotProvider()) { _ in
            QuickSaveView().containerBackground(Color(hex: 0x0A0A0B), for: .widget)
        }
        .configurationDisplayName("Save clipboard")
        .description("Save what you copied with one tap.")
        .supportedFamilies([.systemSmall])
    }
}

struct PinnedClipWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CopycatPinned", provider: SnapshotProvider()) { entry in
            PinnedClipView(entry: entry).containerBackground(Color(hex: 0x0A0A0B), for: .widget)
        }
        .configurationDisplayName("Pinned clip")
        .description("Your pinned clip, ready to copy.")
        .supportedFamilies([.systemSmall])
    }
}

@main
struct CopycatWidgets: WidgetBundle {
    var body: some Widget {
        RecentClipsWidget()
        QuickSaveWidget()
        PinnedClipWidget()
    }
}
