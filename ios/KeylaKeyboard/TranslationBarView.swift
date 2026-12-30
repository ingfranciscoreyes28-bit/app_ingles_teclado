import SwiftUI
import UIKit

/// Doble barra superior estilo Keyla Pro + barra predictiva nativa de iPhone (altura fija sin saltos):
/// - Fila 1 (36pt): Traduccion en vivo palabra por palabra + portapapeles + boton Reemplazar en 1 toque
/// - Fila 2 (30pt): Sugerencias de autocorreccion nativas (UITextChecker) O tarjeta de significado+audio al tocar una palabra
struct TranslationBarView: View {
    @ObservedObject var viewModel: KeyboardViewModel
    let palette: KeyboardPalette
    let onReplaceWithTranslation: (String, Int) -> Void
    let onApplySuggestion: (String) -> Void

    var body: some View {
        VStack(spacing: 4) {
            // Fila 1: Barra de traduccion en vivo (Keyla Pro)
            HStack(spacing: 6) {
                // Selector rapido ES -> EN
                Button {
                    UIDevice.current.playInputClick()
                    viewModel.toggleDirection()
                } label: {
                    Text("\(viewModel.sourceLang.uppercased())→\(viewModel.targetLang.uppercased())")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 5)
                        .background(Color.blue.opacity(0.18))
                        .foregroundStyle(.blue)
                        .clipShape(Capsule())
                }

                // Chips interactivos palabra por palabra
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
                                    UIDevice.current.playInputClick()
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    viewModel.selectWord(pair)
                                } label: {
                                    Text(pair.target)
                                        .font(.system(size: 14, weight: .medium))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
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
                    .padding(.vertical, 2)
                }
                .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32)

                // Boton traducir portapapeles
                Button {
                    UIDevice.current.playInputClick()
                    viewModel.translateClipboard()
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 14, weight: .medium))
                        .frame(width: 30, height: 30)
                        .background(palette.chipBackground)
                        .foregroundStyle(palette.keyText)
                        .clipShape(Circle())
                }

                // Boton Reemplazar texto en 1 toque
                if !viewModel.translatedText.isEmpty && !viewModel.isClipboardMode {
                    Button {
                        UIDevice.current.playInputClick()
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        let textToInsert = viewModel.translatedText
                        let charsToDelete = viewModel.currentSourceText.count
                        onReplaceWithTranslation(textToInsert, charsToDelete)
                        viewModel.clearAfterReplace(insertedText: textToInsert)
                    } label: {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(.green)
                    }
                }
            }
            .padding(.horizontal, 6)
            .frame(height: 36)

            // Fila 2 (altura fija 30pt): Tarjeta de palabra seleccionada O barra predictiva nativa de Apple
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
                viewModel.speakSelectedWord()
            } label: {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.blue)
            }

            if let saved = viewModel.savedFeedback {
                Label(saved, systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.green)
            }

            Button {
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
                Text(viewModel.currentSourceText.isEmpty ? "KeylaClone · Toca cualquier palabra traducida para guardarla" : "Toca una palabra arriba para ver su significado")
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
                        UIDevice.current.playInputClick()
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
