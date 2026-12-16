import Foundation

enum TodoAIError: LocalizedError, Equatable {
    case notSetUp
    case offline
    case server(String)

    var errorDescription: String? {
        switch self {
        case .notSetUp: return "AI isn't set up on the server yet."
        case .offline: return "Couldn't reach the server. Check your connection."
        case .server(let message): return message
        }
    }
}

struct TodoAIRequest: Encodable {
    var action: String
    var deviceId: String
    var deviceSecret: String
    var text: String
    var detail: String?
    var context: String?
}

struct TodoAIResponse: Decodable {
    var ok: Bool
    var error: String?
    var code: String?
    var steps: [String]?
    var tasks: [String]?
}

/// Talks to the copycat-ai edge function. The AI key stays on the server;
/// the app only sends its device id and secret, like it does for backup.
@MainActor
struct TodoAI {
    var session: URLSession = .shared

    /// Splits one to-do into steps. `existing` are steps already on the to-do, so they aren't repeated.
    func breakDown(_ todo: String, detail: TodoLogic.Detail, existing: [String]) async throws -> [String] {
        let response = try await send(TodoAIRequest(
            action: "breakdown", deviceId: "", deviceSecret: "", text: todo,
            detail: detail.rawValue, context: existing.isEmpty ? nil : existing.joined(separator: "\n")))
        return response.steps ?? []
    }

    /// Turns a brain dump into separate to-dos.
    func compile(_ text: String) async throws -> [String] {
        try await send(TodoAIRequest(action: "compile", deviceId: "", deviceSecret: "", text: text)).tasks ?? []
    }

    private func send(_ body: TodoAIRequest) async throws -> TodoAIResponse {
        let credentials = CredentialStore.load()
        var body = body
        body.deviceId = credentials.deviceId
        body.deviceSecret = credentials.secret
        var request = URLRequest(url: SyncConfig.aiEndpoint, timeoutInterval: 60)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(SyncConfig.publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(SyncConfig.publishableKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)
        let data: Data
        do {
            (data, _) = try await session.data(for: request)
        } catch {
            throw TodoAIError.offline
        }
        guard let response = try? JSONDecoder().decode(TodoAIResponse.self, from: data) else {
            throw TodoAIError.server("The server sent an unexpected reply.")
        }
        if response.code == "no_key" { throw TodoAIError.notSetUp }
        guard response.ok else { throw TodoAIError.server(response.error ?? "Something went wrong.") }
        return response
    }
}
