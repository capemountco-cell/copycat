import SwiftUI
import SwiftData
import WidgetKit

enum AppTab: Hashable { case clips, settings }

enum AppSheet: Identifiable {
    case newClip(prefill: ImportedClip?)
    case edit(UUID)
    case detail(UUID)
    case todo(UUID)

    var id: String {
        switch self {
        case .todo(let id): return "todo-\(id)"
        case .newClip: return "new"
        case .edit(let id): return "edit-\(id)"
        case .detail(let id): return "detail-\(id)"
        }
    }
}

struct Toast: Identifiable, Equatable {
    enum Style: Equatable { case copied, undo(UUID), saved(UUID), completed(UUID), expired(UUID), message }
    let id = UUID()
    var text: String
    var style: Style
}

enum SyncState: Equatable {
    case idle, syncing, failed(String)
}

/// App-wide state and the actions every screen shares.
@MainActor
@Observable
final class AppModel {
    var tab: AppTab = .clips
    var sheet: AppSheet?
    var toast: Toast?
    /// Category filters picked on Home, in the order they were tapped. Empty = All.
    var filterIDs: [UUID] = []
    var syncState: SyncState = .idle
    var clipboardKind: ClipKind?
    var copiedID: UUID?
    /// Rows the person has opened on Home. Every row is collapsed by default.
    var expandedIDs: Set<UUID> = []
    @ObservationIgnored private var copiedTask: Task<Void, Never>?

    @ObservationIgnored let math = ReminderMath()
    @ObservationIgnored let sync = SyncEngine()
    @ObservationIgnored private(set) var context: ModelContext?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var syncTask: Task<Void, Never>?
    private var ownChangeCount: Int {
        get { UserDefaults.standard.integer(forKey: "clipboard.ownChangeCount") }
        set { UserDefaults.standard.set(newValue, forKey: "clipboard.ownChangeCount") }
    }

    func attach(_ context: ModelContext) {
        guard self.context == nil else { return }
        self.context = context
        seedCategoriesIfNeeded()
        refreshClipboard()
        publishWidgets()
    }

    // MARK: Lookup

    func clip(_ id: UUID) -> Clip? {
        guard let context else { return nil }
        return try? context.fetch(FetchDescriptor<Clip>(predicate: #Predicate { $0.id == id })).first
    }

    func category(_ id: UUID?) -> ClipCategory? {
        guard let id, let context else { return nil }
        return try? context.fetch(FetchDescriptor<ClipCategory>(predicate: #Predicate { $0.id == id })).first
    }

    // MARK: Clipboard

    func refreshClipboard() {
        let board = UIPasteboard.general
        clipboardKind = board.changeCount == ownChangeCount ? nil : ClipboardImporter.pendingKind()
    }

    func copy(_ clip: Clip) {
        let board = UIPasteboard.general
        switch clip.kind {
        case .image:
            if let data = clip.imageData, let image = UIImage(data: data) { board.image = image }
        case .link:
            if let url = clip.url { board.url = url; board.string = url.absoluteString } else { board.string = clip.content }
        case .text, .todo:
            board.string = clip.content
        }
        ownChangeCount = board.changeCount
        clipboardKind = nil
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        copiedID = clip.id
        copiedTask?.cancel()
        copiedTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            guard !Task.isCancelled else { return }
            self?.copiedID = nil
        }
        show(Toast(text: "Copied", style: .copied))
    }

    /// Saves pasted or quickly typed content straight away as a new clip.
    func save(imported: ImportedClip, fromClipboard: Bool = true) {
        guard let context else { return }
        let clip = Clip(kind: imported.kind, content: imported.content, imageData: imported.imageData)
        clip.categoryIDs = filterIDs
        context.insert(clip)
        if fromClipboard {
            ownChangeCount = UIPasteboard.general.changeCount
            clipboardKind = nil
        }
        didChange()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        show(Toast(text: "Saved to Clips", style: .saved(clip.id)))
    }

    /// Undo for "Saved to Clips": removes the clip and lets the clipboard be pasted again.
    func undoSave(_ id: UUID) {
        guard let clip = clip(id) else { return }
        clip.deletedAt = .now
        clip.touch()
        didChange()
        ownChangeCount = -1
        refreshClipboard()
        toast = nil
    }

    func toggleExpanded(_ clip: Clip) {
        if expandedIDs.contains(clip.id) { expandedIDs.remove(clip.id) } else { expandedIDs.insert(clip.id) }
    }

    func saveGeneralPasteboard() {
        if let imported = ClipboardImporter.loadGeneralPasteboard() {
            save(imported: imported)
        } else {
            show(Toast(text: "Nothing to save on the clipboard", style: .message))
        }
    }

    // MARK: Editing

    func insert(_ clip: Clip) {
        context?.insert(clip)
        scheduleReminder(for: clip)
        didChange()
    }

    /// The colour swipe right uses: whichever was picked last.
    var lastHighlightColor: HighlightColor = HighlightColor(stored: UserDefaults.standard.string(forKey: "lastHighlightColor")) {
        didSet { UserDefaults.standard.set(lastHighlightColor.rawValue, forKey: "lastHighlightColor") }
    }

    /// Swipe right: highlight with the last colour, or remove the highlight.
    func toggleHighlight(_ clip: Clip) {
        setHighlight(clip, clip.highlighted ? nil : lastHighlightColor)
    }

    /// Highlight a clip in a colour, or pass nil to remove it.
    func setHighlight(_ clip: Clip, _ color: HighlightColor?) {
        if let color {
            clip.highlighted = true
            clip.highlightColor = color
            lastHighlightColor = color
        } else {
            clip.highlighted = false
        }
        clip.touch()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        didChange()
    }

    /// Hide or show a clip's contents in lists, overriding the automatic guess.
    func setHidden(_ clip: Clip, _ hidden: Bool) {
        clip.sensitivity = hidden ? .hidden : .shown
        clip.touch()
        didChange()
    }

    func togglePin(_ clip: Clip) {
        clip.pinned.toggle()
        clip.touch()
        didChange()
    }

    func delete(_ clip: Clip) {
        let now = Date()
        clip.deletedAt = now
        clip.touch()
        for step in steps(of: clip) { step.deletedAt = now; step.touch() }
        ReminderScheduler.cancel(id: clip.id)
        if case .detail(let current)? = sheet, current == clip.id { sheet = nil }
        if case .todo(let current)? = sheet, current == clip.id { sheet = nil }
        didChange()
        show(Toast(text: clip.isTodo ? "To-do deleted" : "Clip deleted", style: .undo(clip.id)))
    }

    func undoDelete(_ id: UUID) {
        guard let clip = clip(id) else { return }
        restoreSteps(of: clip)
        clip.deletedAt = nil
        clip.touch()
        scheduleReminder(for: clip)
        didChange()
        toast = nil
    }

    // MARK: To-dos

    /// The steps of a to-do, in order (deleted ones left out).
    func steps(of todo: Clip) -> [Clip] {
        guard let context else { return [] }
        let id: UUID? = todo.id
        let predicate = #Predicate<Clip> { clip in clip.parentID == id }
        let all = ((try? context.fetch(FetchDescriptor<Clip>(predicate: predicate))) ?? []).filter { $0.deletedAt == nil }
        return all.sorted { a, b in
            a.sortIndex != b.sortIndex ? a.sortIndex < b.sortIndex : a.createdAt < b.createdAt
        }
    }

    /// Brings back the steps removed together with their to-do.
    private func restoreSteps(of todo: Clip) {
        guard let context, let when = todo.deletedAt else { return }
        let id: UUID? = todo.id
        let predicate = #Predicate<Clip> { clip in clip.parentID == id }
        let all = (try? context.fetch(FetchDescriptor<Clip>(predicate: predicate))) ?? []
        for step in all where step.deletedAt.map({ abs($0.timeIntervalSince(when)) < 1 }) == true {
            step.deletedAt = nil
            step.touch()
        }
    }

    @discardableResult
    func addTodo(_ title: String, remindAt: Date?, rule: RepeatRule = .once) -> Clip? {
        let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let context else { return nil }
        let todo = Clip(kind: .todo, content: text, remindAt: remindAt, repeatRule: remindAt == nil ? .once : rule)
        context.insert(todo)
        if remindAt != nil {
            Task { _ = await ReminderScheduler.requestAuthorization(); scheduleReminder(for: todo) }
        }
        didChange()
        return todo
    }

    /// Adds several to-dos at once (from a brain dump). Later ones are a moment older so the list keeps their order.
    func addTodos(_ titles: [String], remindAt: Date?, rule: RepeatRule = .once) {
        guard let context else { return }
        let base = Date()
        var added = 0
        for (index, title) in titles.enumerated() {
            let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let todo = Clip(kind: .todo, content: text, remindAt: remindAt,
                            repeatRule: remindAt == nil ? .once : rule,
                            createdAt: base.addingTimeInterval(-Double(index) * 0.001))
            context.insert(todo)
            added += 1
        }
        guard added > 0 else { return }
        didChange()
        if remindAt != nil {
            Task { _ = await ReminderScheduler.requestAuthorization(); rescheduleAllReminders() }
        }
        show(Toast(text: "Added \(ClipText.plural(added, "to-do"))", style: .message))
    }

    /// Tick the circle: the to-do is done and leaves the list (Undo brings it back).
    func complete(_ todo: Clip) {
        let now = Date()
        todo.done = true
        todo.deletedAt = now
        todo.touch()
        for step in steps(of: todo) { step.deletedAt = now; step.touch() }
        ReminderScheduler.cancel(id: todo.id)
        if case .todo(let current)? = sheet, current == todo.id { sheet = nil }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        didChange()
        show(Toast(text: "Completed · \(todo.title)", style: .completed(todo.id)))
    }

    func undoComplete(_ id: UUID) {
        guard let todo = clip(id) else { return }
        restoreSteps(of: todo)
        todo.done = false
        todo.deletedAt = nil
        todo.touch()
        scheduleReminder(for: todo)
        didChange()
        toast = nil
    }

    /// One-off to-dos whose reminder has gone off are over: remove them.
    func expireTodos(now: Date = .now) {
        guard let context else { return }
        let kind = ClipKind.todo.rawValue
        let predicate = #Predicate<Clip> { clip in clip.kindRaw == kind && clip.deletedAt == nil }
        let todos = ((try? context.fetch(FetchDescriptor<Clip>(predicate: predicate))) ?? [])
            .filter { $0.parentID == nil && $0.remindAt != nil }
        let expired = todos.filter { TodoLogic.isExpired(remindAt: $0.remindAt, rule: $0.repeatRule, now: now) }
        guard !expired.isEmpty else { return }
        for todo in expired {
            todo.deletedAt = now
            todo.touch()
            for step in steps(of: todo) { step.deletedAt = now; step.touch() }
            if case .todo(let current)? = sheet, current == todo.id { sheet = nil }
        }
        didChange()
        if expired.count == 1, let only = expired.first {
            show(Toast(text: "Reminder done · \(only.title)", style: .expired(only.id)))
        } else {
            show(Toast(text: "\(ClipText.plural(expired.count, "to-do")) finished their reminders", style: .message))
        }
    }

    /// Undo for an expired to-do: it comes back without a time, so it stays until ticked off.
    func undoExpire(_ id: UUID) {
        guard let todo = clip(id) else { return }
        restoreSteps(of: todo)
        todo.deletedAt = nil
        todo.remindAt = nil
        todo.repeatRule = .once
        todo.touch()
        didChange()
        toast = nil
    }

    func addStep(_ text: String, to todo: Clip) {
        addSteps([text], to: todo)
    }

    func addSteps(_ texts: [String], to todo: Clip) {
        guard let context else { return }
        var next = (steps(of: todo).map(\.sortIndex).max() ?? -1) + 1
        for text in texts {
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { continue }
            context.insert(Clip(kind: .todo, content: value, parentID: todo.id, sortIndex: next))
            next += 1
        }
        todo.touch()
        didChange()
    }

    func toggleStep(_ step: Clip) {
        step.done.toggle()
        step.touch()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        didChange()
    }

    func deleteStep(_ step: Clip) {
        step.deletedAt = .now
        step.touch()
        didChange()
    }

    func rename(_ clip: Clip, to text: String) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value != clip.content else { return }
        clip.content = value
        clip.touch()
        if clip.remindAt != nil { scheduleReminder(for: clip) }
        didChange()
    }

    func setReminder(_ clip: Clip, at date: Date, rule: RepeatRule) {
        clip.remindAt = date
        clip.repeatRule = rule
        clip.touch()
        didChange()
        Task {
            let allowed = await ReminderScheduler.requestAuthorization()
            scheduleReminder(for: clip)
            if !allowed {
                show(Toast(text: "Turn on notifications in Settings to get reminders", style: .message))
            }
        }
    }

    func clearReminder(_ clip: Clip) {
        clip.remindAt = nil
        clip.repeatRule = .once
        clip.touch()
        ReminderScheduler.cancel(id: clip.id)
        didChange()
    }

    func scheduleReminder(for clip: Clip) {
        guard clip.deletedAt == nil, let anchor = clip.remindAt else {
            ReminderScheduler.cancel(id: clip.id)
            return
        }
        if clip.isTodo {
            let count = steps(of: clip).filter { !$0.done }.count
            ReminderScheduler.schedule(id: clip.id, title: clip.title,
                                       body: count > 0 ? "To-do · \(ClipText.plural(count, "step")) left" : "To-do",
                                       anchor: anchor, rule: clip.repeatRule, math: math, todo: true)
            return
        }
        let body = clip.kind == .image ? (clip.content.isEmpty ? "Image" : clip.content) : clip.content
        ReminderScheduler.schedule(id: clip.id, title: clip.title, body: String(body.prefix(180)),
                                   anchor: anchor, rule: clip.repeatRule, math: math)
    }

    func rescheduleAllReminders() {
        guard let context else { return }
        let predicate = #Predicate<Clip> { clip in clip.deletedAt == nil && clip.remindAt != nil }
        let clips = ((try? context.fetch(FetchDescriptor<Clip>(predicate: predicate))) ?? []).filter { $0.parentID == nil }
        ReminderScheduler.cancelAll()
        clips.forEach(scheduleReminder(for:))
    }

    func reminderLabel(for clip: Clip, now: Date = .now) -> String? {
        math.reminderLabel(anchor: clip.remindAt, rule: clip.repeatRule, now: now)
    }

    // MARK: Categories

    func seedCategoriesIfNeeded() {
        guard let context else { return }
        if !UserDefaults.standard.bool(forKey: "seeded.categories") {
            let count = (try? context.fetchCount(FetchDescriptor<ClipCategory>())) ?? 0
            if count == 0 {
                for (index, item) in ClipCategory.defaults.enumerated() {
                    context.insert(ClipCategory(name: item.0, symbol: item.1, sortOrder: index))
                }
                try? context.save()
            }
            UserDefaults.standard.set(true, forKey: "seeded.categories")
            for batch in ClipCategory.addedLater { UserDefaults.standard.set(true, forKey: batch.key) }
        }
        // Older installs get each later batch once, so a category deleted since then stays deleted.
        let batches = ClipCategory.addedLater.filter { !UserDefaults.standard.bool(forKey: $0.key) }
        guard !batches.isEmpty else { return }
        let wanted = batches.flatMap(\.items)
        let all = (try? context.fetch(FetchDescriptor<ClipCategory>())) ?? []
        let live = all.filter { $0.deletedAt == nil }
        let names = CategoryPick.missing(wanted.map(\.0), existing: live.map(\.name))
        var order = (all.map(\.sortOrder).max() ?? -1) + 1
        for (name, symbol) in wanted where names.contains(name) {
            context.insert(ClipCategory(name: name, symbol: symbol, sortOrder: order))
            order += 1
        }
        for batch in batches { UserDefaults.standard.set(true, forKey: batch.key) }
        if !names.isEmpty { didChange() }
    }

    func addCategory(name: String, symbol: String) {
        guard let context else { return }
        let all = (try? context.fetch(FetchDescriptor<ClipCategory>())) ?? []
        let order = (all.map(\.sortOrder).max() ?? -1) + 1
        context.insert(ClipCategory(name: name, symbol: symbol, sortOrder: order))
        didChange()
    }

    func delete(_ category: ClipCategory) {
        guard let context else { return }
        let id = category.id
        let clips = (try? context.fetch(FetchDescriptor<Clip>())) ?? []
        for clip in clips where clip.isIn(id) {
            clip.categoryIDs = clip.categoryIDs.filter { $0 != id }
            clip.touch()
        }
        category.deletedAt = .now
        category.updatedAt = .now
        filterIDs.removeAll { $0 == id }
        didChange()
    }

    // MARK: Deep links

    func handle(_ url: URL) {
        guard let link = DeepLink(url: url) else { return }
        handle(link)
    }

    func handle(_ link: DeepLink) {
        switch link {
        case .newClip:
            tab = .clips
            sheet = .newClip(prefill: nil)
        case .saveClipboard:
            tab = .clips
            saveGeneralPasteboard()
        case .open(let id):
            guard let found = clip(id), found.deletedAt == nil else { return }
            tab = .clips
            sheet = found.isTodo ? .todo(id) : .detail(id)
        case .copy(let id):
            guard let clip = clip(id), clip.deletedAt == nil else { return }
            tab = .clips
            copy(clip)
        }
    }

    // MARK: Toasts

    func show(_ toast: Toast) {
        self.toast = toast
        toastTask?.cancel()
        let seconds: UInt64 = {
            switch toast.style {
            case .undo, .saved, .completed, .expired: return 4
            case .copied, .message: return 2
            }
        }()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { self?.toast = nil }
        }
    }

    // MARK: Persistence, widgets and sync

    func didChange() {
        try? context?.save()
        publishWidgets()
        scheduleSync()
    }

    func publishWidgets() {
        guard let context else { return }
        let topLevel = #Predicate<Clip> { clip in clip.deletedAt == nil && clip.parentID == nil }
        var descriptor = FetchDescriptor<Clip>(predicate: topLevel,
                                               sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        descriptor.fetchLimit = 40
        let clips = (try? context.fetch(descriptor)) ?? []
        let now = Date()
        func widgetClip(_ clip: Clip) -> WidgetClip {
            WidgetClip(id: clip.id, title: clip.listTitle, reminder: reminderLabel(for: clip, now: now))
        }
        let pinned = clips.first(where: \.pinned)
        let snapshot = WidgetSnapshot(recent: clips.prefix(3).map(widgetClip), pinned: pinned.map(widgetClip), updatedAt: now)
        SharedContainer.write(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func scheduleSync(delay: Double = 3) {
        guard sync.isEnabled else { return }
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await self?.syncNow()
        }
    }

    func syncNow() async {
        guard let context, sync.isEnabled, syncState != .syncing else { return }
        syncState = .syncing
        do {
            let changed = try await sync.sync(context: context, credentials: CredentialStore.load())
            syncState = .idle
            if changed > 0 {
                rescheduleAllReminders()
                publishWidgets()
            }
        } catch {
            syncState = .failed(error.localizedDescription)
        }
    }

    /// Attach this install to another backup and pull everything from it.
    func restore(code: String) async -> Bool {
        guard let credentials = RecoveryCode.parse(code) else {
            show(Toast(text: "That recovery code isn't valid", style: .message))
            return false
        }
        let previous = CredentialStore.load()
        CredentialStore.save(credentials)
        sync.resetCursor()
        sync.isEnabled = true
        await syncNow()
        if case .failed(let message) = syncState {
            CredentialStore.save(previous)
            sync.resetCursor()
            show(Toast(text: message, style: .message))
            return false
        }
        show(Toast(text: "Backup restored", style: .message))
        return true
    }

    /// Permanently removes everything, locally and from the backup.
    func deleteEverything() async {
        guard let context else { return }
        if sync.isEnabled { try? await sync.deleteRemote(credentials: CredentialStore.load()) }
        try? context.delete(model: Clip.self)
        try? context.delete(model: ClipCategory.self)
        try? context.save()
        ReminderScheduler.cancelAll()
        UserDefaults.standard.set(false, forKey: "seeded.categories")
        seedCategoriesIfNeeded()
        CredentialStore.save(.generate())
        sync.resetCursor()
        filterIDs = []
        publishWidgets()
        show(Toast(text: "Everything deleted", style: .message))
    }

    /// Clears tombstones older than 30 days once they've synced.
    func purgeOldDeletions() {
        guard let context else { return }
        let cutoff = Date().addingTimeInterval(-30 * 86_400)
        let synced = sync.lastSyncedAt ?? .distantPast
        guard synced > cutoff || !sync.isEnabled else { return }
        let old = (try? context.fetch(FetchDescriptor<Clip>(predicate: #Predicate { $0.deletedAt != nil }))) ?? []
        for clip in old where (clip.deletedAt ?? .now) < cutoff { context.delete(clip) }
        try? context.save()
    }
}
