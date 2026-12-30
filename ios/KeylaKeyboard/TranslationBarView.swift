import SwiftUI
import UIKit

/// Doble barra superior fija (72pt exactos, cero saltos):
/// - Fila 1 (36pt): ES->EN | chips traducidos palabra por palabra | 🔊 leer frase completa | 📋 portapapeles | ✓ reemplazar
/// - Fila 2 (30pt): Sugerencias nativas Apple (UITextChecker) O tarjeta de significado + audio al tocar una palabra
struct TranslationBarView: View {
    @ObservedObject var viewModel: KeyboardViewModel
    let palette: KeyboardPalette
    let onReplaceWithTranslation: (String, Int) -> Void
    let onApplySuggestion: (String) -> Void

    private var hasAudioText: Bool {
        let text = viewModel.isClipboardMode ? viewModel.currentSourceText : viewModel.translatedText
        return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 4) {
            // Fila 1: Barra de traduccion en vivo (altura fija 36pt)
            HStack(spacing: 5) {
                Button {
                    KeyboardHaptics.specialTap()
                    viewModel.toggleDirection()
                } label: {
                    Text("\(viewModel.sourceLang.uppercased())→\(viewModel.targetLang.uppercased())")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 7)
                        .frame(height: 28)
                        .background(Color.blue.opacity(0.18))
                        .foregroundStyle(.blue)
                        .clipShape(Capsule())
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        if viewModel.isClipboardMode {
                            Text("📋")
                                .font(.caption)
                        }

                        if viewModel.isTranslating && viewModel.words.isEmpty {
                            ProgressView()
                                .scaleEffect(0.75)
                                .padding(.horizontal, 6)
                        } else if let err = viewModel.errorHint {
                            Text(err)
                                .font(.caption)
                                .foregroundStyle(.red)
                        } else if !viewModel.words.isEmpty {
                            ForEach(viewModel.words) { pair in
                                Button {
                                    KeyboardHaptics.keyTap()
                                    viewModel.selectWord(pair)
                                } label: {
                                    Text(pair.target)
                                        .font(.system(size: 14, weight: .medium))
                                        .padding(.horizontal, 8)
                                        .frame(height: 28)
                                        .background(
                                            viewModel.selectedWord?.id == pair.id
                                                ? Color.blue.opacity(0.26)
                                                : palette.chipBackground
                                        )
                                        .foregroundStyle(palette.keyText)
                                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                }
                            }
                        } else if !viewModel.translatedText.isEmpty {
                            Text(viewModel.translatedText)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(palette.keyText)
                        } else {
                            Text("Escribe para traducir en vivo...")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 32)

                // Boton 🔊: Leer en voz alta el texto traducido completo en ingles (pronunciacion)
                if hasAudioText {
                    Button {
                        KeyboardHaptics.specialTap()
                        viewModel.speakFullTranslation()
                    } label: {
                        Image(systemName: viewModel.isSpeaking ? "stop.circle.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(width: 30, height: 30)
                            .background(viewModel.isSpeaking ? Color.blue : palette.chipBackground)
                            .foregroundStyle(viewModel.isSpeaking ? Color.white : Color.blue)
                            .clipShape(Circle())
                    }
                }

                // Boton 📋: Traducir portapapeles
                Button {
                    KeyboardHaptics.specialTap()
                    viewModel.translateClipboard()
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 14, weight: .medium))
                        .frame(width: 30, height: 30)
                        .background(palette.chipBackground)
                        .foregroundStyle(palette.keyText)
                        .clipShape(Circle())
                }

                // Boton ✓: Reemplazar texto en 1 toque
                if !viewModel.translatedText.isEmpty && !viewModel.isClipboardMode {
                    Button {
                        KeyboardHaptics.strongTap()
                        let textToInsert = viewModel.translatedText
                        let charsToDelete = viewModel.currentSourceText.count
                        onReplaceWithTranslation(textToInsert, charsToDelete)
                        viewModel.clearAfterReplace(insertedText: textToInsert)
                    } label: {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 24))
                            .frame(width: 30, height: 30)
                            .foregroundStyle(.green)
                    }
                }
            }
            .padding(.horizontal, 6)
            .frame(height: 36)

            // Fila 2 (altura fija 30pt): Tarjeta de palabra seleccionada O sugerencias Apple
            Group {
                if let selected = viewModel.selectedWord {
                    selectedWordStrip(selected)
                } else {
                    suggestionsStrip
                }
            }
            .frame(height: 30)
            .padding(.horizontal, 6)
        }
        .padding(.top, 4)
        .padding(.bottom, 2)
        .frame(height: 76)
        .background(palette.barBackground)
    }

    private func selectedWordStrip(_ selected: WordPair) -> some View {
        HStack(spacing: 8) {
            Text(selected.target)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(palette.keyText)
            Image(systemName: "arrow.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(selected.source)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.blue)
                .lineLimit(1)

            Spacer()

            Button {
                KeyboardHaptics.specialTap()
                viewModel.speakSelectedWord()
            } label: {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.blue)
            }

            if let saved = viewModel.savedFeedback {
                Label(saved, systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.green)
            }

            Button {
                KeyboardHaptics.specialTap()
                viewModel.selectedWord = nil
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var suggestionsStrip: some View {
        HStack(spacing: 0) {
            if viewModel.spellSuggestions.isEmpty {
                Text(viewModel.currentSourceText.isEmpty ? "KeylaClone · Toca una palabra traducida o 🔊 para escuchar" : "Toca una palabra arriba para ver cuál es cuál")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            } else {
                ForEach(Array(viewModel.spellSuggestions.enumerated()), id: \.offset) { idx, suggestion in
                    if idx > 0 {
                        Rectangle()
                            .fill(Color.gray.opacity(0.3))
                            .frame(width: 1, height: 16)
                    }
                    Button {
                        KeyboardHaptics.specialTap()
                        onApplySuggestion(suggestion)
                    } label: {
                        Text(idx == 0 ? "\"\(suggestion)\"" : suggestion)
                            .font(.system(size: 14, weight: idx == 0 ? .semibold : .regular))
                            .foregroundStyle(palette.keyText)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
    }
}
