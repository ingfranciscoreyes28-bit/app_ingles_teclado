import AVFoundation
import Foundation
import UIKit

@MainActor
final class KeyboardViewModel: ObservableObject {
    @Published var sourceLang: String = "es"
    @Published var targetLang: String = "en"
    @Published var autoSaveOnTap: Bool = true

    @Published var currentSourceText: String = ""
    @Published var currentWord: String = ""
    @Published var spellSuggestions: [String] = []

    @Published var translatedText: String = ""
    @Published var words: [WordPair] = []
    @Published var isTranslating: Bool = false
    @Published var isClipboardMode: Bool = false

    @Published var selectedWord: WordPair?
    @Published var savedFeedback: String?
    @Published var errorHint: String?

    @Published var shouldAutoCapitalize: Bool = true
    @Published var returnKeyLabel: String = "intro"
    @Published var returnKeyIsAccent: Bool = false
    @Published var isSpeaking: Bool = false

    private let spellEngine = SpellCheckEngine()
    private let synthesizer = AVSpeechSynthesizer()
    private var debounceTask: Task<Void, Never>?
    private var speakResetTask: Task<Void, Never>?
    private var lastTranslatedInput: String = ""

    /// Permite deshacer la ultima autocorreccion si el usuario toca borrar enseguida
    private var lastAutoCorrection: (original: String, corrected: String)?

    func loadRemoteSettings() {
        Task {
            do {
                let remote = try await APIClient.shared.fetchSettings()
                self.sourceLang = remote.sourceLang
                self.targetLang = remote.targetLang
                self.autoSaveOnTap = remote.autoSaveOnTap
            } catch {
                // Mantiene ES -> EN por defecto si falla la red
            }
        }
    }

    func updateReturnKey(type: UIReturnKeyType?) {
        switch type ?? .default {
        case .send:
            returnKeyLabel = "enviar"
            returnKeyIsAccent = true
        case .search:
            returnKeyLabel = "buscar"
            returnKeyIsAccent = true
        case .go:
            returnKeyLabel = "ir"
            returnKeyIsAccent = true
        case .done:
            returnKeyLabel = "listo"
            returnKeyIsAccent = true
        case .next:
            returnKeyLabel = "sig."
            returnKeyIsAccent = false
        case .join:
            returnKeyLabel = "unirse"
            returnKeyIsAccent = true
        default:
            returnKeyLabel = "intro"
            returnKeyIsAccent = false
        }
    }

    func toggleDirection() {
        let oldSource = sourceLang
        sourceLang = targetLang
        targetLang = oldSource
        lastTranslatedInput = ""
        if !currentSourceText.isEmpty {
            scheduleTranslation(for: currentSourceText, immediate: true)
        }
    }

    func syncTextFromDocument(_ beforeInput: String?) {
        let raw = beforeInput ?? ""
        shouldAutoCapitalize = computeAutoCapitalize(raw)

        // Actualizar palabra actual y sugerencias nativas de UITextChecker
        let word = extractCurrentWord(from: raw)
        currentWord = word
        if word.count >= 2 {
            spellSuggestions = spellEngine.suggestions(for: word, language: sourceLang)
        } else {
            spellSuggestions = []
        }

        // Actualizar frase completa para traduccion en vivo
        let text = extractCurrentSegment(from: raw)
        if text == currentSourceText { return }
        currentSourceText = text
        isClipboardMode = false

        if text.isEmpty {
            debounceTask?.cancel()
            translatedText = ""
            words = []
            selectedWord = nil
            errorHint = nil
            lastTranslatedInput = ""
            return
        }

        if text == translatedText || text == lastTranslatedInput {
            return
        }

        scheduleTranslation(for: text, immediate: false)
    }

    /// Evalua si la palabra antes del espacio debe autocorregirse (como iPhone nativo).
    func computeAutoCorrectionBeforeSpace(beforeInput: String?) -> (deleteCount: Int, replacement: String)? {
        let word = extractCurrentWord(from: beforeInput ?? "")
        guard !word.isEmpty,
              let corrected = spellEngine.autoCorrection(for: word, language: sourceLang),
              corrected != word else {
            lastAutoCorrection = nil
            return nil
        }
        lastAutoCorrection = (original: word, corrected: corrected)
        return (deleteCount: word.count, replacement: corrected)
    }

    /// Si el usuario borra justo despues de una autocorreccion, permite restaurar su palabra original.
    func consumeUndoAutoCorrection(beforeInput: String?) -> (deleteCount: Int, original: String)? {
        guard let last = lastAutoCorrection, let raw = beforeInput else { return nil }
        let expectedSuffix = last.corrected + " "
        if raw.hasSuffix(expectedSuffix) {
            lastAutoCorrection = nil
            spellEngine.ignoreWord(last.original)
            return (deleteCount: expectedSuffix.count, original: last.original)
        }
        lastAutoCorrection = nil
        return nil
    }

    func clearUndoAutoCorrection() {
        lastAutoCorrection = nil
    }

    func translateClipboard() {
        guard let copied = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !copied.isEmpty else {
            errorHint = "Portapapeles vacío"
            return
        }

        debounceTask?.cancel()
        isClipboardMode = true
        selectedWord = nil
        errorHint = nil

        let clipSource = targetLang
        let clipTarget = sourceLang

        debounceTask = Task {
            await performTranslation(text: copied, src: clipSource, tgt: clipTarget, isClipboard: true)
        }
    }

    func selectWord(_ pair: WordPair) {
        selectedWord = pair
        savedFeedback = nil

        guard autoSaveOnTap else { return }
        let payload = SaveWordPayload(
            sourceWord: isClipboardMode ? pair.target : pair.source,
            targetWord: isClipboardMode ? pair.source : pair.target,
            sourceLang: sourceLang,
            targetLang: targetLang,
            contextSource: isClipboardMode ? translatedText : currentSourceText,
            contextTarget: isClipboardMode ? currentSourceText : translatedText
        )

        Task {
            do {
                _ = try await APIClient.shared.saveWord(payload)
                self.savedFeedback = "Guardada"
            } catch {
                self.savedFeedback = nil
            }
        }
    }

    /// Lee en voz alta la frase completa traducida (ej. en ingles) para practicar pronunciacion.
    func speakFullTranslation() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
            isSpeaking = false
            speakResetTask?.cancel()
            return
        }

        // En modo normal leemos translatedText (ej. ingles). En modo portapapeles leemos el texto original copiado en ingles.
        let textToSpeak = isClipboardMode ? currentSourceText : translatedText
        let trimmed = textToSpeak.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        speak(text: trimmed, langCode: targetLang)
    }

    func speakSelectedWord() {
        guard let pair = selectedWord else { return }
        let wordToSpeak = isClipboardMode ? pair.source : pair.target
        speak(text: wordToSpeak, langCode: targetLang)
    }

    private func speak(text: String, langCode: String) {
        // Permite escuchar pronunciacion incluso con el interruptor de silencio activado y sin pausar musica
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.mixWithOthers, .duckOthers])
        try? session.setActive(true)

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: voiceIdentifier(for: langCode))
        utterance.rate = 0.48
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer.speak(utterance)
        isSpeaking = true

        // Estima duracion para apagar el icono activo al terminar
        speakResetTask?.cancel()
        let estimatedSeconds = max(1.2, Double(text.count) * 0.085)
        speakResetTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(estimatedSeconds * 1_000_000_000))
            if !Task.isCancelled && !synthesizer.isSpeaking {
                self.isSpeaking = false
            }
        }
    }

    private func voiceIdentifier(for code: String) -> String {
        switch code.lowercased() {
        case "en": return "en-US"
        case "es": return "es-MX"
        case "pt": return "pt-BR"
        case "fr": return "fr-FR"
        case "de": return "de-DE"
        case "it": return "it-IT"
        default: return "en-US"
        }
    }

    func clearAfterReplace(insertedText: String) {
        lastTranslatedInput = insertedText
        currentSourceText = insertedText
        isClipboardMode = false
        selectedWord = nil
        spellSuggestions = []
        lastAutoCorrection = nil
    }

    // MARK: - Helpers privados

    private func scheduleTranslation(for text: String, immediate: Bool) {
        debounceTask?.cancel()
        debounceTask = Task {
            if !immediate {
                try? await Task.sleep(nanoseconds: 420_000_000)
            }
            if Task.isCancelled { return }
            await performTranslation(text: text, src: sourceLang, tgt: targetLang, isClipboard: false)
        }
    }

    private func performTranslation(text: String, src: String, tgt: String, isClipboard: Bool) async {
        isTranslating = true
        errorHint = nil
        defer { isTranslating = false }

        do {
            let result = try await APIClient.shared.translate(text: text, sourceLang: src, targetLang: tgt)
            if Task.isCancelled { return }
            if isClipboard {
                currentSourceText = text
            }
            lastTranslatedInput = text
            translatedText = result.translatedText
            words = result.words
        } catch {
            if !Task.isCancelled {
                errorHint = "Sin conexión con servidor"
            }
        }
    }

    private func extractCurrentSegment(from raw: String) -> String {
        let lastLine = raw.components(separatedBy: "\n").last ?? raw
        return lastLine.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func extractCurrentWord(from raw: String) -> String {
        guard let last = raw.last, last.isLetter else { return "" }
        var chars: [Character] = []
        for ch in raw.reversed() {
            if ch.isLetter || ch == "'" || ch == "’" {
                chars.append(ch)
            } else {
                break
            }
        }
        return String(chars.reversed())
    }

    private func computeAutoCapitalize(_ raw: String) -> Bool {
        if raw.isEmpty { return true }
        if raw.hasSuffix("\n") { return true }
        if raw.hasSuffix(". ") || raw.hasSuffix("? ") || raw.hasSuffix("! ") { return true }
        if raw.hasSuffix("¿") || raw.hasSuffix("¡") { return true }
        return false
    }
}
