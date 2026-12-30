import AVFoundation
import SwiftUI

struct VocabularyView: View {
    @ObservedObject var appState: AppState
    @State private var searchText: String = ""
    @State private var testInput: String = ""
    private let synthesizer = AVSpeechSynthesizer()

    private var filteredWords: [SavedWord] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if query.isEmpty { return appState.words }
        return appState.words.filter {
            $0.sourceWord.lowercased().contains(query)
                || $0.targetWord.lowercased().contains(query)
                || $0.contextSource.lowercased().contains(query)
                || $0.contextTarget.lowercased().contains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                // Caja rapida para probar el teclado sin salir de la app
                Section("Probar teclado aqui") {
                    TextField("Escribe aqui con KeylaClone...", text: $testInput)
                        .textInputAutocapitalization(.sentences)
                }

                if let error = appState.errorMessage {
                    Section {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                Section("Palabras guardadas (\(filteredWords.count))") {
                    if appState.isLoadingWords && appState.words.isEmpty {
                        ProgressView("Cargando vocabulario...")
                    } else if filteredWords.isEmpty {
                        Text("Toca cualquier palabra en la barra de traduccion del teclado para guardarla aqui automaticamente.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(filteredWords) { word in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(word.targetWord)
                                            .font(.headline)
                                        Text(word.sourceWord)
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    MasteryBadge(level: word.masteryLevel)
                                    Button {
                                        speak(word.targetWord, lang: word.targetLang)
                                    } label: {
                                        Image(systemName: "speaker.wave.2.fill")
                                            .foregroundStyle(.blue)
                                    }
                                    .buttonStyle(.borderless)
                                }
                                if !word.contextTarget.isEmpty {
                                    Text("\"\(word.contextTarget)\"")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .italic()
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                let word = filteredWords[index]
                                Task { await appState.deleteWord(id: word.id) }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Vocabulario")
            .searchable(text: $searchText, prompt: "Buscar palabra o frase")
            .refreshable {
                await appState.loadWords()
            }
        }
    }

    private func speak(_ text: String, lang: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: lang == "en" ? "en-US" : "es-ES")
        utterance.rate = 0.48
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer.speak(utterance)
    }
}

private struct MasteryBadge: View {
    let level: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<5, id: \.self) { idx in
                Circle()
                    .fill(idx < level ? Color.green : Color.gray.opacity(0.25))
                    .frame(width: 6, height: 6)
            }
        }
        .padding(.trailing, 6)
    }
}
