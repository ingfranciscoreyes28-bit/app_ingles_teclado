import Foundation

struct WordPair: Codable, Identifiable, Hashable, Sendable {
    var id: String { "\(target.lowercased())::\(source.lowercased())" }
    let source: String
    let target: String
}

struct TranslateRequestPayload: Codable, Sendable {
    let text: String
    let sourceLang: String?
    let targetLang: String?

    enum CodingKeys: String, CodingKey {
        case text
        case sourceLang = "source_lang"
        case targetLang = "target_lang"
    }
}

struct TranslateResponsePayload: Codable, Sendable {
    let sourceText: String
    let translatedText: String
    let sourceLang: String
    let targetLang: String
    let words: [WordPair]
    let cached: Bool

    enum CodingKeys: String, CodingKey {
        case sourceText = "source_text"
        case translatedText = "translated_text"
        case sourceLang = "source_lang"
        case targetLang = "target_lang"
        case words
        case cached
    }
}

struct SaveWordPayload: Codable, Sendable {
    let sourceWord: String
    let targetWord: String
    let sourceLang: String
    let targetLang: String
    let contextSource: String
    let contextTarget: String

    enum CodingKeys: String, CodingKey {
        case sourceWord = "source_word"
        case targetWord = "target_word"
        case sourceLang = "source_lang"
        case targetLang = "target_lang"
        case contextSource = "context_source"
        case contextTarget = "context_target"
    }
}

struct SavedWord: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let sourceWord: String
    let targetWord: String
    let sourceLang: String
    let targetLang: String
    let contextSource: String
    let contextTarget: String
    let masteryLevel: Int
    let timesReviewed: Int
    let lastReviewedAt: String?
    let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case sourceWord = "source_word"
        case targetWord = "target_word"
        case sourceLang = "source_lang"
        case targetLang = "target_lang"
        case contextSource = "context_source"
        case contextTarget = "context_target"
        case masteryLevel = "mastery_level"
        case timesReviewed = "times_reviewed"
        case lastReviewedAt = "last_reviewed_at"
        case createdAt = "created_at"
    }
}

struct ReviewWordPayload: Codable, Sendable {
    let known: Bool
}

struct UserSettingsPayload: Codable, Equatable, Sendable {
    var sourceLang: String
    var targetLang: String
    var autoSaveOnTap: Bool

    enum CodingKeys: String, CodingKey {
        case sourceLang = "source_lang"
        case targetLang = "target_lang"
        case autoSaveOnTap = "auto_save_on_tap"
    }

    static let defaultValue = UserSettingsPayload(
        sourceLang: "es",
        targetLang: "en",
        autoSaveOnTap: true
    )
}
