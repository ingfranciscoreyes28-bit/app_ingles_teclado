import Foundation
import UIKit

/// Motor nativo de autocorreccion y sugerencias usando UITextChecker (100% Apple, gratis y offline).
@MainActor
final class SpellCheckEngine {
    private let checker = UITextChecker()
    private var ignoredWords: Set<String> = []

    /// Devuelve hasta 3 sugerencias/correcciones para la palabra que se esta escribiendo.
    func suggestions(for word: String, language: String) -> [String] {
        let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return [] }

        let langCode = resolveCheckerLanguage(language)
        let nsWord = trimmed as NSString
        let fullRange = NSRange(location: 0, length: nsWord.length)

        var results: [String] = []

        // 1. Verificar si tiene falta de ortografia y obtener correcciones
        let misspelled = checker.rangeOfMisspelledWord(
            in: trimmed,
            range: fullRange,
            startingAt: 0,
            wrap: false,
            language: langCode
        )

        if misspelled.location != NSNotFound {
            if let guesses = checker.guesses(forWordRange: misspelled, in: trimmed, language: langCode) {
                for guess in guesses where !results.contains(guess) {
                    results.append(guess)
                    if results.count >= 3 { break }
                }
            }
        }

        // 2. Completar con predicciones de autocompletado si hay espacio
        if results.count < 3 {
            if let completions = checker.completions(forPartialWordRange: fullRange, in: trimmed, language: langCode) {
                for comp in completions where comp.lowercased() != trimmed.lowercased() && !results.contains(comp) {
                    results.append(comp)
                    if results.count >= 3 { break }
                }
            }
        }

        return Array(results.prefix(3))
    }

    /// Devuelve la autocorreccion automatica al tocar espacio, solo si la palabra esta mal escrita.
    func autoCorrection(for word: String, language: String) -> String? {
        let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return nil }
        if ignoredWords.contains(trimmed.lowercased()) { return nil }
        // No autocorregir palabras en MAYUSCULAS (siglas) o con numeros
        if trimmed == trimmed.uppercased() && trimmed != trimmed.lowercased() { return nil }
        if trimmed.rangeOfCharacter(from: .decimalDigits) != nil { return nil }

        let langCode = resolveCheckerLanguage(language)
        let nsWord = trimmed as NSString
        let fullRange = NSRange(location: 0, length: nsWord.length)

        let misspelled = checker.rangeOfMisspelledWord(
            in: trimmed,
            range: fullRange,
            startingAt: 0,
            wrap: false,
            language: langCode
        )

        guard misspelled.location != NSNotFound,
              let best = checker.guesses(forWordRange: misspelled, in: trimmed, language: langCode)?.first else {
            return nil
        }

        // Mantener mayuscula inicial si el usuario escribio con mayuscula
        if let first = trimmed.first, first.isUppercase {
            return best.prefix(1).uppercased() + best.dropFirst()
        }
        return best
    }

    func ignoreWord(_ word: String) {
        ignoredWords.insert(word.lowercased())
    }

    private func resolveCheckerLanguage(_ shortCode: String) -> String {
        let available = UITextChecker.availableLanguages
        switch shortCode.lowercased() {
        case "es":
            if available.contains("es_ES") { return "es_ES" }
            if available.contains("es_MX") { return "es_MX" }
            if available.contains("es") { return "es" }
        case "en":
            if available.contains("en_US") { return "en_US" }
            if available.contains("en") { return "en" }
        case "pt":
            if available.contains("pt_BR") { return "pt_BR" }
            if available.contains("pt_PT") { return "pt_PT" }
        case "fr":
            if available.contains("fr_FR") { return "fr_FR" }
        case "de":
            if available.contains("de_DE") { return "de_DE" }
        case "it":
            if available.contains("it_IT") { return "it_IT" }
        default:
            break
        }
        return available.first(where: { $0.hasPrefix(shortCode.lowercased()) }) ?? "en_US"
    }
}
