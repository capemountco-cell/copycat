import WidgetKit
import SwiftUI
import AppIntents

@main
struct CopycatWidgetBundle: WidgetBundle {
    var body: some Widget {
        QuickCopyWidget()
    }
}

struct QuickCopyEntry: TimelineEntry {
    let date: Date
    let clips: [WidgetClip]
    let totalCount: Int
    let copiedID: UUID?
}

struct QuickCopyProvider: TimelineProvider {
    /// How long the "Copied" tick stays on a row after tapping it.
    static let copiedFeedback: TimeInterval = 2

    func placeholder(in context: Context) -> QuickCopyEntry {
        QuickCopyEntry(date: Date(), clips: Self.sample, totalCount: Self.sample.count, copiedID: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (QuickCopyEntry) -> Void) {
        let entry = load(for: context.family, now: Date(), showCopied: false)
        completion(context.isPreview && entry.clips.isEmpty ? placeholder(in: context) : entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuickCopyEntry>) -> Void) {
        let now = Date()
        let current = load(for: context.family, now: now, showCopied: true)
        var entries = [current]
        if current.copiedID != nil {
            entries.append(load(for: context.family, now: now.addingTimeInterval(Self.copiedFeedback), showCopied: false))
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(60 * 60))))
    }

    private func load(for family: WidgetFamily, now: Date, showCopied: Bool) -> QuickCopyEntry {
        let snapshot = (try? FileLibraryStorage(directory: AppGroup.libraryDirectory).load()) ?? nil
        let clips = snapshot.map { WidgetClip.make(from: $0, limit: Self.limit(for: family)) } ?? []
        var copied: UUID?
        if showCopied, let last = WidgetCopyLog.last(), now.timeIntervalSince(last.date) < Self.copiedFeedback {
            copied = last.clipID
        }
        return QuickCopyEntry(date: now, clips: clips, totalCount: snapshot?.clips.count ?? 0, copiedID: copied)
    }

    static func limit(for family: WidgetFamily) -> Int {
        switch family {
        case .systemSmall: return 2
        case .systemMedium: return 3
        case .systemLarge: return 7
        default: return 3
        }
    }

    static let sample: [WidgetClip] = [
        WidgetClip(id: UUID(), title: "Work email", subtitle: "hi@example.com", kind: .text, isPinned: true, color: .blue, emoji: "✉️"),
        WidgetClip(id: UUID(), title: "Team standup link", subtitle: "https://meet.example.com/daily", kind: .link, isPinned: true, color: .purple, emoji: "📅"),
        WidgetClip(id: UUID(), title: "Office address", subtitle: "123 Market Street, Suite 200", kind: .text, isPinned: false, color: .green, emoji: "🏢"),
    ]
}

struct QuickCopyWidget: Widget {
    let kind = "QuickCopyWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: QuickCopyProvider()) { entry in
            QuickCopyWidgetView(entry: entry)
                .containerBackground(for: .widget) { Theme.background }
        }
        .configurationDisplayName("Quick Copy")
        .description("Tap a clip to copy it instantly. Shows your pinned clips first.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct QuickCopyWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: QuickCopyEntry

    var body: some View {
        if entry.clips.isEmpty {
            emptyView
        } else {
            VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 8) {
                header
                ForEach(entry.clips) { clip in
                    if family == .systemSmall {
                        SmallClipButton(clip: clip, copied: entry.copiedID == clip.id)
                    } else {
                        ClipRowButton(clip: clip, copied: entry.copiedID == clip.id)
                    }
                }
                Spacer(minLength: 0)
            }
            .widgetURL(URL(string: "copycat://home"))
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text("Copycat")
                .font(.system(size: family == .systemSmall ? 15 : 17, weight: .bold, design: .serif))
                .foregroundStyle(Theme.textPrimary)
            Spacer(minLength: 0)
            if family != .systemSmall {
                Text("Tap to copy")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                Link(destination: URL(string: "copycat://paste")!) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Theme.accent))
                }
                .accessibilityLabel("Save clipboard in Copycat")
            }
        }
    }

    private var emptyView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Copycat")
                .font(.system(size: 17, weight: .bold, design: .serif))
                .foregroundStyle(Theme.textPrimary)
            Spacer(minLength: 0)
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Theme.accent)
            Text("Save or pin clips in Copycat to copy them from here.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(URL(string: "copycat://new"))
    }
}

/// Full-width row: colour bar, title, preview, copy icon. The whole row copies.
struct ClipRowButton: View {
    let clip: WidgetClip
    let copied: Bool

    var body: some View {
        Button(intent: CopyClipIntent(clipID: clip.id)) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(clip.color?.color ?? Theme.accent)
                    .frame(width: 4)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        if clip.isPinned {
                            Image(systemName: "bookmark.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Text(clip.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                    }
                    Text(clip.subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(clip.kind == .link ? CategoryColor.blue.color : Theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 8).fill(copied ? Theme.accentPressed : Theme.accent))
            }
            .padding(.vertical, 6)
            .padding(.leading, 6)
            .padding(.trailing, 6)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Copy \(clip.title)")
    }
}

/// Compact tile for the small widget.
struct SmallClipButton: View {
    let clip: WidgetClip
    let copied: Bool

    var body: some View {
        Button(intent: CopyClipIntent(clipID: clip.id)) {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(clip.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Text(copied ? "Copied!" : "Tap to copy")
                        .font(.system(size: 11, weight: copied ? .semibold : .regular))
                        .foregroundStyle(copied ? Theme.accent : Theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: 24, height: 24)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Theme.accent))
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.surface)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(clip.color?.color ?? Theme.accent).frame(width: 4)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            )
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Copy \(clip.title)")
    }
}
