import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case httpError(Int, String)
    case decodingError

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "URL del servidor invalida."
        case .httpError(let code, let body):
            return "Error HTTP \(code): \(body)"
        case .decodingError:
            return "No se pudo interpretar la respuesta del servidor."
        }
    }
}

final class APIClient: Sendable {
    static let shared = APIClient()

    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 15
        config.waitsForConnectivity = false
        self.session = URLSession(configuration: config)
    }

    private func makeRequest(path: String, method: String, body: Data? = nil) throws -> URLRequest {
        let base = AppConfig.serverBaseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)\(path)") else {
            throw APIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(AppConfig.apiToken, forHTTPHeaderField: "X-API-Token")
        request.httpBody = body
        return request
    }

    private func send<T: Decodable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.decodingError
        }
        guard (200...299).contains(http.statusCode) else {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw APIError.httpError(http.statusCode, text)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.decodingError
        }
    }

    func translate(text: String, sourceLang: String? = nil, targetLang: String? = nil) async throws -> TranslateResponsePayload {
        let payload = TranslateRequestPayload(text: text, sourceLang: sourceLang, targetLang: targetLang)
        let data = try JSONEncoder().encode(payload)
        let req = try makeRequest(path: "/translate", method: "POST", body: data)
        return try await send(req, as: TranslateResponsePayload.self)
    }

    func fetchSettings() async throws -> UserSettingsPayload {
        let req = try makeRequest(path: "/settings", method: "GET")
        return try await send(req, as: UserSettingsPayload.self)
    }

    func updateSettings(_ settings: UserSettingsPayload) async throws -> UserSettingsPayload {
        let data = try JSONEncoder().encode(settings)
        let req = try makeRequest(path: "/settings", method: "PUT", body: data)
        return try await send(req, as: UserSettingsPayload.self)
    }

    func fetchWords(limit: Int = 100) async throws -> [SavedWord] {
        let req = try makeRequest(path: "/words?limit=\(limit)", method: "GET")
        return try await send(req, as: [SavedWord].self)
    }

    func saveWord(_ payload: SaveWordPayload) async throws -> SavedWord {
        let data = try JSONEncoder().encode(payload)
        let req = try makeRequest(path: "/words", method: "POST", body: data)
        return try await send(req, as: SavedWord.self)
    }

    func reviewWord(id: String, known: Bool) async throws -> SavedWord {
        let data = try JSONEncoder().encode(ReviewWordPayload(known: known))
        let req = try makeRequest(path: "/words/\(id)/review", method: "PATCH", body: data)
        return try await send(req, as: SavedWord.self)
    }

    func deleteWord(id: String) async throws {
        let req = try makeRequest(path: "/words/\(id)", method: "DELETE")
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw APIError.httpError((response as? HTTPURLResponse)?.statusCode ?? 0, text)
        }
    }
}
