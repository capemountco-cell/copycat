import Foundation

/// What a clip looks like on the wire. Images stay on the device.
struct ClipPayload: Codable, Equatable {
    var kind: String
    var content: String
    var customTitle: String
    var categoryID: UUID?
    var tags: [String]
    var pinned: Bool
    var remindAt: Date?
    var repeatRule: String
    var createdAt: Date
    var hasImage: Bool
    /// Optional so payloads from older versions still decode.
    var highlighted: Bool?
    var sensitivity: String?
    var highlightColor: String?
    var parentID: UUID?
    var done: Bool?
    var sortIndex: Int?
    var categoryIDs: [UUID]?
}

struct CategoryPayload: Codable, Equatable {
    var name: String
    var symbol: String
    var sortOrder: Int
}

enum SyncKind: String, Codable { case clip, category }

/// One change sent to or received from the server.
struct SyncItem: Codable, Equatable {
    var id: UUID
    var kind: SyncKind
    var payload: JSONValue
    var updatedAt: Date
    var deleted: Bool
}

struct SyncRequest: Encodable {
    var action: String
    var deviceId: String
    var deviceSecret: String
    var since: String?
    var changes: [SyncItem]
}

struct SyncResponse: Decodable {
    var ok: Bool
    var error: String?
    var cursor: String?
    var items: [SyncItem]?
}

enum SyncDecision: Equatable {
    case insert, update, skip
}

enum SyncMerge {
    /// Last writer wins. Equal timestamps keep the local copy.
    static func decide(localUpdatedAt: Date?, remoteUpdatedAt: Date) -> SyncDecision {
        guard let local = localUpdatedAt else { return .insert }
        return remoteUpdatedAt.timeIntervalSince(local) > 0.001 ? .update : .skip
    }
}

/// Minimal JSON tree so payloads round-trip through Codable without losing shape.
enum JSONValue: Codable, Equatable {
    case string(String), number(Double), bool(Bool), object([String: JSONValue]), array([JSONValue]), null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n)
        case .bool(let b): try c.encode(b)
        case .object(let o): try c.encode(o)
        case .array(let a): try c.encode(a)
        case .null: try c.encodeNil()
        }
    }

    static func from<T: Encodable>(_ value: T) throws -> JSONValue {
        let data = try SyncCoding.encoder.encode(value)
        return try SyncCoding.decoder.decode(JSONValue.self, from: data)
    }

    func decode<T: Decodable>(_ type: T.Type) throws -> T {
        let data = try SyncCoding.encoder.encode(self)
        return try SyncCoding.decoder.decode(type, from: data)
    }
}

enum SyncCoding {
    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .custom { date, encoder in
            var c = encoder.singleValueContainer()
            try c.encode(iso.string(from: date))
        }
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let c = try decoder.singleValueContainer()
            let s = try c.decode(String.self)
            if let date = parse(s) { return date }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Bad date \(s)")
        }
        return d
    }()

    static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// Postgres returns "2026-12-13T05:00:00.123456+00:00"; trim to milliseconds before parsing.
    static func parse(_ s: String) -> Date? {
        if let d = iso.date(from: s) ?? isoPlain.date(from: s) { return d }
        let trimmed = s.replacingOccurrences(of: #"(\.\d{3})\d+"#, with: "$1", options: .regularExpression)
        return iso.date(from: trimmed) ?? isoPlain.date(from: trimmed)
    }
}
