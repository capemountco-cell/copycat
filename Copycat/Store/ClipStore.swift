import Foundation
import Observation
import WidgetKit

/// The app's single source of truth for clips and categories. Saves after every change.
@Observable
final class ClipStore {
    private(set) var clips: [Clip] = []
    private(set) var categories: [Category] = []
    private(set) var lastError: String?

    @ObservationIgnored private let storage: LibraryPersisting
    @ObservationIgnored let images: ImageStore
    @ObservationIgnored private let scheduler: ReminderScheduler?
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored var reloadsWidgets = false

    init(storage: LibraryPersisting, images: ImageStore, scheduler: ReminderScheduler?, now: @escaping () -> Date = Date.init) {
        self.storage = storage
        self.images = images
        self.scheduler = scheduler
        self.now = now
        load()
    }

    static func live() -> ClipStore {
        let dir = FileLibraryStorage.defaultDirectory()
        let store = ClipStore(
            storage: FileLibraryStorage(directory: dir),
            images: ImageStore(directory: AppGroup.imagesDirectory),
            scheduler: ReminderScheduler(center: SystemNotificationCenter())
        )
        store.reloadsWidgets = true
        return store
    }

    // MARK: Loading & saving

    private func load() {
        do {
            if let snapshot = try storage.load() {
                clips = snapshot.clips
                categories = snapshot.categories
            } else {
                categories = Category.defaults
                persist()
            }
        } catch {
            lastError = "Couldn't read your library: \(error.localizedDescription)"
            categories = Category.defaults
        }
    }

    private func persist() {
        do {
            try storage.save(LibrarySnapshot(clips: clips, categories: categories))
            lastError = nil
            if reloadsWidgets { WidgetCenter.shared.reloadAllTimelines() }
        } catch {
            lastError = "Couldn't save: \(error.localizedDescription)"
        }
    }

    // MARK: Lookups

    func clip(id: UUID) -> Clip? { clips.first { $0.id == id } }
    func category(id: UUID?) -> Category? {
        guard let id else { return nil }
        return categories.first { $0.id == id }
    }

    func count(in categoryID: UUID) -> Int { clips.filter { $0.categoryID == categoryID }.count }

    /// All tags in use with how many clips carry each, most used first.
    var tagCounts: [(tag: String, count: Int)] {
        var counts: [String: Int] = [:]
        for clip in clips { for tag in clip.tags { counts[tag, default: 0] += 1 } }
        return counts.map { (tag: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.tag < $1.tag }
    }

    var pinnedClips: [Clip] { SearchEngine.sortDefault(clips.filter(\.isPinned)) }

    var upcomingReminders: [Clip] {
        SearchEngine.results(in: clips, query: "", filter: .reminders, categories: categories, now: now())
    }

    // MARK: Clip mutations

    @discardableResult
    func add(_ clip: Clip) -> Clip {
        var clip = clip
        clip.tags = TagParser.merge([], with: clip.tags)
        clip.createdAt = now()
        clip.updatedAt = now()
        clips.insert(clip, at: 0)
        persist()
        syncReminder(clip)
        return clip
    }

    func update(_ clip: Clip) {
        guard let index = clips.firstIndex(where: { $0.id == clip.id }) else { return }
        var updated = clip
        updated.tags = TagParser.merge([], with: clip.tags)
        updated.updatedAt = now()
        if let old = clips[index].imageFilename, old != updated.imageFilename {
            images.delete(old)
        }
        clips[index] = updated
        persist()
        syncReminder(updated)
    }

    func delete(_ clipID: UUID) {
        guard let index = clips.firstIndex(where: { $0.id == clipID }) else { return }
        let removed = clips.remove(at: index)
        if let file = removed.imageFilename { images.delete(file) }
        scheduler?.cancel(clipID)
        persist()
    }

    func togglePin(_ clipID: UUID) {
        guard let index = clips.firstIndex(where: { $0.id == clipID }) else { return }
        clips[index].isPinned.toggle()
        persist()
    }

    /// Records that a clip was copied, for "Recent" ordering.
    func markCopied(_ clipID: UUID) {
        guard let index = clips.firstIndex(where: { $0.id == clipID }) else { return }
        clips[index].lastCopiedAt = now()
        clips[index].copyCount += 1
        persist()
    }

    func setReminder(_ reminder: Reminder?, for clipID: UUID) {
        guard let index = clips.firstIndex(where: { $0.id == clipID }) else { return }
        clips[index].reminder = reminder
        persist()
        syncReminder(clips[index])
    }

    /// Drops one-off reminders that have already fired.
    func pruneExpiredReminders() {
        var changed = false
        for i in clips.indices {
            if let r = clips[i].reminder, r.nextFireDate(after: now()) == nil {
                clips[i].reminder = nil
                changed = true
            }
        }
        if changed { persist() }
    }

    /// Applies copies made from the Home Screen widget (for Recent ordering and copy counts).
    func applyWidgetCopies(_ entries: [WidgetCopyLog.Entry]) {
        guard !entries.isEmpty else { return }
        for entry in entries {
            guard let index = clips.firstIndex(where: { $0.id == entry.clipID }) else { continue }
            clips[index].copyCount += 1
            clips[index].lastCopiedAt = max(clips[index].lastCopiedAt ?? .distantPast, entry.date)
        }
        persist()
    }

    func removeTag(_ tag: String) {
        for i in clips.indices { clips[i].tags.removeAll { $0 == tag } }
        persist()
    }

    func deleteAllClips() {
        for clip in clips { scheduler?.cancel(clip.id) }
        clips.removeAll()
        images.removeOrphans(keeping: [])
        persist()
    }

    /// Re-registers every reminder with the system (e.g. after permission is granted).
    func rescheduleAll() {
        for clip in clips where clip.reminder != nil { syncReminder(clip) }
    }

    private func syncReminder(_ clip: Clip) {
        guard let scheduler else { return }
        let date = now()
        Task { await scheduler.sync(clip, now: date) }
    }

    // MARK: Category mutations

    @discardableResult
    func addCategory(name: String, emoji: String, color: CategoryColor) -> Category {
        let category = Category(name: name.trimmingCharacters(in: .whitespacesAndNewlines), emoji: emoji, color: color, createdAt: now())
        categories.append(category)
        persist()
        return category
    }

    func updateCategory(_ category: Category) {
        guard let index = categories.firstIndex(where: { $0.id == category.id }) else { return }
        categories[index] = category
        persist()
    }

    /// Deletes a category; its clips stay but become uncategorised.
    func deleteCategory(_ categoryID: UUID) {
        categories.removeAll { $0.id == categoryID }
        for i in clips.indices where clips[i].categoryID == categoryID {
            clips[i].categoryID = nil
        }
        persist()
    }

    // MARK: Backup

    func exportData() throws -> Data {
        try FileLibraryStorage.encoder().encode(LibrarySnapshot(clips: clips, categories: categories))
    }
}
