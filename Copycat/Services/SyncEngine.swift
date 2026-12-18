import Foundation
import SwiftData

enum SyncConfig {
    /// The publishable key is meant for apps; the service-role key stays in the edge function.
    static let endpoint = URL(string: "https://qxicmbqqyedtggaowvrr.supabase.co/functions/v1/copycat-sync")!
    static let publishableKey = "sb_publishable_2DraoIRP7pOVEWa6syJeFQ_iA6qyw5M"
    static let aiEndpoint = URL(string: "https://qxicmbqqyedtggaowvrr.supabase.co/functions/v1/copycat-ai")!
}

enum SyncError: LocalizedError {
    case server(String)
    case offline

    var errorDescription: String? {
        switch self {
        case .server(let message): return message
        case .offline: return "Couldn't reach the backup. Check your connection."
        }
    }
}

/// Pushes local changes and pulls remote ones through the copycat-sync edge function.
@MainActor
final class SyncEngine {
    private let defaults: UserDefaults
    private let session: URLSession

    init(defaults: UserDefaults = .standard, session: URLSession = .shared) {
        self.defaults = defaults
        self.session = session
    }

    var isEnabled: Bool {
        get { defaults.object(forKey: "sync.enabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "sync.enabled") }
    }

    var lastSyncedAt: Date? {
        get { defaults.object(forKey: "sync.lastSyncedAt") as? Date }
        set { defaults.set(newValue, forKey: "sync.lastSyncedAt") }
    }

    private var cursor: String? {
        get { defaults.string(forKey: "sync.cursor") }
        set { defaults.set(newValue, forKey: "sync.cursor") }
    }

    private var lastPushedAt: Date {
        get { defaults.object(forKey: "sync.lastPushedAt") as? Date ?? .distantPast }
        set { defaults.set(newValue, forKey: "sync.lastPushedAt") }
    }

    func resetCursor() {
        cursor = nil
        lastPushedAt = .distantPast
    }

    /// Returns how many items changed on this device because of the pull.
    @discardableResult
    func sync(context: ModelContext, credentials: DeviceCredentials) async throws -> Int {
        let started = Date()
        let changes = try localChanges(context: context, since: lastPushedAt)
        let request = SyncRequest(
            action: "sync",
            deviceId: credentials.deviceId,
            deviceSecret: credentials.secret,
            since: cursor,
            changes: changes
        )
        let response = try await send(request)
        let applied = try apply(response.items ?? [], context: context)
        try context.save()
        lastPushedAt = started
        cursor = response.cursor
        lastSyncedAt = .now
        return applied
    }

    func deleteRemote(credentials: DeviceCredentials) async throws {
        _ = try await send(SyncRequest(action: "delete", deviceId: credentials.deviceId,
                                       deviceSecret: credentials.secret, since: nil, changes: []))
        resetCursor()
    }

    // MARK: Local -> remote

    func localChanges(context: ModelContext, since: Date) throws -> [SyncItem] {
        let clips = try context.fetch(FetchDescriptor<Clip>(predicate: #Predicate { $0.updatedAt > since }))
        let categories = try context.fetch(FetchDescriptor<ClipCategory>(predicate: #Predicate { $0.updatedAt > since }))
        var items: [SyncItem] = []
        for clip in clips {
            let payload = ClipPayload(
                kind: clip.kindRaw, content: clip.content, customTitle: clip.customTitle,
                categoryID: clip.categoryID, tags: clip.tags, pinned: clip.pinned,
                remindAt: clip.remindAt, repeatRule: clip.repeatRaw, createdAt: clip.createdAt,
                hasImage: clip.imageData != nil, highlighted: clip.highlighted,
                sensitivity: clip.sensitivityRaw, highlightColor: clip.highlightColorRaw,
                parentID: clip.parentID, done: clip.done, sortIndex: clip.sortIndex,
                categoryIDs: clip.categoryIDs
            )
            items.append(SyncItem(id: clip.id, kind: .clip, payload: try JSONValue.from(payload),
                                  updatedAt: clip.updatedAt, deleted: clip.deletedAt != nil))
        }
        for category in categories {
            let payload = CategoryPayload(name: category.name, symbol: category.symbol, sortOrder: category.sortOrder)
            items.append(SyncItem(id: category.id, kind: .category, payload: try JSONValue.from(payload),
                                  updatedAt: category.updatedAt, deleted: category.deletedAt != nil))
        }
        return Array(items.prefix(1000))
    }

    // MARK: Remote -> local

    func apply(_ items: [SyncItem], context: ModelContext) throws -> Int {
        var applied = 0
        for item in items {
            switch item.kind {
            case .clip:
                guard let payload = try? item.payload.decode(ClipPayload.self) else { continue }
                let id = item.id
                let existing = try context.fetch(FetchDescriptor<Clip>(predicate: #Predicate { $0.id == id })).first
                switch SyncMerge.decide(localUpdatedAt: existing?.updatedAt, remoteUpdatedAt: item.updatedAt) {
                case .skip: continue
                case .insert:
                    let clip = Clip(id: id, kind: ClipKind(rawValue: payload.kind) ?? .text, content: payload.content,
                                    createdAt: payload.createdAt)
                    update(clip, from: payload, item: item)
                    context.insert(clip)
                case .update:
                    if let existing { update(existing, from: payload, item: item) }
                }
                applied += 1
            case .category:
                guard let payload = try? item.payload.decode(CategoryPayload.self) else { continue }
                let id = item.id
                let existing = try context.fetch(FetchDescriptor<ClipCategory>(predicate: #Predicate { $0.id == id })).first
                switch SyncMerge.decide(localUpdatedAt: existing?.updatedAt, remoteUpdatedAt: item.updatedAt) {
                case .skip: continue
                case .insert:
                    let category = ClipCategory(id: id, name: payload.name, symbol: payload.symbol, sortOrder: payload.sortOrder)
                    category.updatedAt = item.updatedAt
                    category.deletedAt = item.deleted ? item.updatedAt : nil
                    context.insert(category)
                case .update:
                    guard let existing else { continue }
                    existing.name = payload.name
                    existing.symbol = payload.symbol
                    existing.sortOrder = payload.sortOrder
                    existing.updatedAt = item.updatedAt
                    existing.deletedAt = item.deleted ? item.updatedAt : nil
                }
                applied += 1
            }
        }
        return applied
    }

    private func update(_ clip: Clip, from payload: ClipPayload, item: SyncItem) {
        clip.kindRaw = payload.kind
        clip.content = payload.content
        clip.customTitle = payload.customTitle
        clip.categoryIDs = payload.categoryIDs ?? (payload.categoryID.map { [$0] } ?? [])
        clip.tags = payload.tags
        clip.pinned = payload.pinned
        clip.highlighted = payload.highlighted ?? false
        clip.sensitivityRaw = payload.sensitivity ?? "auto"
        clip.highlightColorRaw = HighlightColor(stored: payload.highlightColor).rawValue
        clip.parentID = payload.parentID
        clip.done = payload.done ?? false
        clip.sortIndex = payload.sortIndex ?? 0
        clip.remindAt = payload.remindAt
        clip.repeatRaw = payload.repeatRule
        clip.createdAt = payload.createdAt
        clip.updatedAt = item.updatedAt
        clip.deletedAt = item.deleted ? item.updatedAt : nil
    }

    // MARK: Network

    private func send(_ body: SyncRequest) async throws -> SyncResponse {
        var request = URLRequest(url: SyncConfig.endpoint, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(SyncConfig.publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(SyncConfig.publishableKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try SyncCoding.encoder.encode(body)
        let data: Data
        do {
            (data, _) = try await session.data(for: request)
        } catch {
            throw SyncError.offline
        }
        guard let response = try? SyncCoding.decoder.decode(SyncResponse.self, from: data) else {
            throw SyncError.server("The backup sent an unexpected reply.")
        }
        guard response.ok else { throw SyncError.server(response.error ?? "Sync failed.") }
        return response
    }
}
