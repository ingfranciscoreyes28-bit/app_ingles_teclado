import SwiftUI
import UIKit

enum KeyboardLayer {
    case letters
    case numbers
    case symbols
    case emojis
}

struct KeyboardView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var viewModel: KeyboardViewModel
    @StateObject private var frequentEmojis = FrequentEmojiStore()

    let onInsertText: (String) -> Void
    let onSpaceTap: () -> Void
    let onDeleteCharacter: () -> Void
    let onDeleteWord: () -> Void
    let onMoveCursor: (Int) -> Void
    let onApplySuggestion: (String) -> Void
    let onReplaceWithTranslation: (String, Int) -> Void
    let onNextKeyboard: () -> Void
    let showGlobeKey: Bool

    @State private var layer: KeyboardLayer = .letters
    @State private var isShifted: Bool = true
    @State private var isCapsLock: Bool = false
    @State private var lastShiftTap: Date = .distantPast
    @State private var activeRow: Int? = nil
    @State private var selectedEmojiCategory: String = "frequent"

    private var palette: KeyboardPalette {
        KeyboardPalette(colorScheme: colorScheme)
    }

    private let letterRows: [[String]] = [
        ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
        ["a", "s", "d", "f", "g", "h", "j", "k", "l", "ñ"],
        ["z", "x", "c", "v", "b", "n", "m"],
    ]

    private let numberRows: [[String]] = [
        ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"],
        ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""],
        [".", ",", "?", "!", "'", "¿", "¡"],
    ]

    private let symbolRows: [[String]] = [
        ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="],
        ["_", "\\", "|", "~", "<", ">", "€", "£", "¥", "•"],
        [".", ",", "?", "!", "'", "¿", "¡"],
    ]

    var body: some View {
        VStack(spacing: 0) {
            // 1. Doble barra fija (76pt)
            TranslationBarView(
                viewModel: viewModel,
                palette: palette,
                onReplaceWithTranslation: onReplaceWithTranslation,
                onApplySuggestion: onApplySuggestion
            )

            // 2. Cuerpo del teclado con altura fija exacta (212pt) para cero tiritar
            Group {
                if layer == .emojis {
                    emojiPickerBody
                } else {
                    standardKeyboardBody
                }
            }
            .frame(height: 212)
        }
        .frame(height: 288)
        .background(palette.background)
        .onChange(of: viewModel.shouldAutoCapitalize) { newVal in
            if !isCapsLock {
                isShifted = newVal
            }
        }
    }

    // MARK: - Cuerpo teclado QWERTY nativo iPhone

    private var standardKeyboardBody: some View {
        VStack(spacing: 10) {
            keyRow(currentRows[0], rowIndex: 0)
                .zIndex(activeRow == 0 ? 50 : 1)

            keyRow(currentRows[1], rowIndex: 1)
                .zIndex(activeRow == 1 ? 50 : 1)

            HStack(spacing: 6) {
                leftModifierKey
                HStack(spacing: 5) {
                    let row2 = currentRows[2]
                    ForEach(Array(row2.enumerated()), id: \.offset) { idx, key in
                        let edge: KeyHorizontalEdge = idx == 0 ? .leading : (idx == row2.count - 1 ? .trailing : .center)
                        characterKey(key, rowIndex: 2, edge: edge)
                    }
                }
                SmartBackspaceKey(
                    palette: palette,
                    onDeleteCharacter: onDeleteCharacter,
                    onDeleteWord: onDeleteWord
                )
            }
            .padding(.horizontal, 3)
            .frame(height: 42)
            .zIndex(activeRow == 2 ? 50 : 1)

            bottomRow
        }
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private var currentRows: [[String]] {
        switch layer {
        case .letters: return letterRows
        case .numbers: return numberRows
        case .symbols: return symbolRows
        case .emojis: return letterRows
        }
    }

    private func keyRow(_ keys: [String], rowIndex: Int) -> some View {
        HStack(spacing: 5) {
            ForEach(Array(keys.enumerated()), id: \.offset) { idx, key in
                let edge: KeyHorizontalEdge = idx <= 1 ? .leading : (idx >= keys.count - 2 ? .trailing : .center)
                characterKey(key, rowIndex: rowIndex, edge: edge)
            }
        }
        .padding(.horizontal, 3)
        .frame(height: 42)
    }

    private func characterKey(_ rawKey: String, rowIndex: Int, edge: KeyHorizontalEdge) -> some View {
        let isUpper = (layer == .letters) && (isShifted || isCapsLock)
        let display = isUpper ? rawKey.uppercased() : rawKey
        return NativeCharacterKey(
            rawKey: rawKey,
            displayKey: display,
            uppercased: isUpper,
            edge: edge,
            palette: palette,
            onTap: { output in
                onInsertText(output)
                if layer == .letters && isShifted && !isCapsLock {
                    isShifted = false
                }
            },
            onPressStateChange: { pressing in
                activeRow = pressing ? rowIndex : (activeRow == rowIndex ? nil : activeRow)
            }
        )
    }

    private var leftModifierKey: some View {
        let isActive = (layer == .letters) && (isShifted || isCapsLock)
        return Button {
            KeyboardHaptics.specialTap()
            switch layer {
            case .letters:
                let now = Date()
                if isCapsLock {
                    isCapsLock = false
                    isShifted = false
                } else if isShifted && now.timeIntervalSince(lastShiftTap) < 0.35 {
                    isCapsLock = true
                } else {
                    isShifted.toggle()
                }
                lastShiftTap = now
            case .numbers:
                layer = .symbols
            case .symbols:
                layer = .numbers
            case .emojis:
                layer = .letters
            }
        } label: {
            Group {
                if layer == .letters {
                    Image(systemName: isCapsLock ? "capslock.fill" : (isShifted ? "shift.fill" : "shift"))
                        .font(.system(size: 17, weight: .regular))
                } else {
                    Text(layer == .numbers ? "#+=" : "123")
                        .font(.system(size: 13, weight: .medium))
                }
            }
            .frame(width: 44, height: 42)
            .background(isActive ? palette.activeModifierBackground : palette.specialKeyBackground)
            .foregroundStyle(isActive ? palette.activeModifierForeground : palette.keyText)
            .clipShape(RoundedRectangle(cornerRadius: 4.6, style: .continuous))
            .shadow(color: palette.keyShadow, radius: 0, x: 0, y: 1)
        }
    }

    private var bottomRow: some View {
        HStack(spacing: 6) {
            Button {
                KeyboardHaptics.specialTap()
                layer = (layer == .letters) ? .numbers : .letters
            } label: {
                Text(layer == .letters ? "123" : "ABC")
                    .font(.system(size: 15, weight: .regular))
                    .frame(width: 42, height: 42)
                    .background(palette.specialKeyBackground)
                    .foregroundStyle(palette.keyText)
                    .clipShape(RoundedRectangle(cornerRadius: 4.6, style: .continuous))
                    .shadow(color: palette.keyShadow, radius: 0, x: 0, y: 1)
            }

            // Emojis frecuentes + atajo Stickers dentro
            Button {
                KeyboardHaptics.specialTap()
                layer = .emojis
            } label: {
                Image(systemName: "face.smiling")
                    .font(.system(size: 18, weight: .regular))
                    .frame(width: 38, height: 42)
                    .background(palette.specialKeyBackground)
                    .foregroundStyle(palette.keyText)
                    .clipShape(RoundedRectangle(cornerRadius: 4.6, style: .continuous))
                    .shadow(color: palette.keyShadow, radius: 0, x: 0, y: 1)
            }

            if showGlobeKey {
                Button {
                    KeyboardHaptics.specialTap()
                    onNextKeyboard()
                } label: {
                    Image(systemName: "globe")
                        .font(.system(size: 18, weight: .regular))
                        .frame(width: 36, height: 42)
                        .background(palette.specialKeyBackground)
                        .foregroundStyle(palette.keyText)
                        .clipShape(RoundedRectangle(cornerRadius: 4.6, style: .continuous))
                        .shadow(color: palette.keyShadow, radius: 0, x: 0, y: 1)
                }
            }

            SpacebarTrackpadKey(
                label: viewModel.sourceLang == "en" ? "space" : "espacio",
                palette: palette,
                onSpaceTap: {
                    onSpaceTap()
                    if layer == .numbers || layer == .symbols {
                        layer = .letters
                    }
                },
                onMoveCursor: onMoveCursor
            )

            Button {
                KeyboardHaptics.specialTap()
                onInsertText("\n")
                if !isCapsLock { isShifted = true }
            } label: {
                Text(viewModel.returnKeyLabel)
                    .font(.system(size: 15, weight: viewModel.returnKeyIsAccent ? .semibold : .regular))
                    .frame(width: 74, height: 42)
                    .background(viewModel.returnKeyIsAccent ? Color.blue : palette.specialKeyBackground)
                    .foregroundStyle(viewModel.returnKeyIsAccent ? Color.white : palette.keyText)
                    .clipShape(RoundedRectangle(cornerRadius: 4.6, style: .continuous))
                    .shadow(color: palette.keyShadow, radius: 0, x: 0, y: 1)
            }
        }
        .padding(.horizontal, 3)
        .frame(height: 42)
    }

    // MARK: - Selector de Emojis (Frecuentes dinamicos + atajo 1 toque a Stickers nativos de iOS)

    private var emojiPickerBody: some View {
        let activeEmojis: [String] = {
            if selectedEmojiCategory == "frequent" {
                return frequentEmojis.emojis
            }
            return EmojiCatalog.categories.first(where: { $0.id == selectedEmojiCategory })?.emojis ?? []
        }()
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 8)

        return VStack(spacing: 6) {
            // Cabecera rapida: titulo categoria + atajo directo a Stickers/Teclado Emoji de Apple
            HStack {
                Text(selectedEmojiCategory == "frequent" ? "Frecuentes" : "Emojis")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    KeyboardHaptics.specialTap()
                    onNextKeyboard()
                } label: {
                    Label("Stickers iOS", systemImage: "sparkles.rectangle.stack.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.blue.opacity(0.18))
                        .foregroundStyle(.blue)
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 4)
            .frame(height: 26)

            ScrollView {
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(activeEmojis, id: \.self) { emoji in
                        Button {
                            KeyboardHaptics.keyTap()
                            frequentEmojis.recordUse(emoji)
                            onInsertText(emoji)
                        } label: {
                            Text(emoji)
                                .font(.system(size: 27))
                                .frame(height: 36)
                        }
                    }
                }
                .padding(.horizontal, 8)
            }
            .frame(height: 126)

            // Barra inferior de categorias de emojis
            HStack(spacing: 6) {
                Button {
                    KeyboardHaptics.specialTap()
                    layer = .letters
                } label: {
                    Text("ABC")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 46, height: 36)
                        .background(palette.specialKeyBackground)
                        .foregroundStyle(palette.keyText)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }

                Spacer()

                ForEach(EmojiCatalog.categories) { cat in
                    Button {
                        KeyboardHaptics.specialTap()
                        selectedEmojiCategory = cat.id
                    } label: {
                        Text(cat.icon)
                            .font(.system(size: 18))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(selectedEmojiCategory == cat.id ? Color.blue.opacity(0.24) : Color.clear)
                            .clipShape(Capsule())
                    }
                }

                Spacer()

                Button {
                    KeyboardHaptics.specialTap()
                    onDeleteCharacter()
                } label: {
                    Image(systemName: "delete.left")
                        .font(.system(size: 17))
                        .frame(width: 42, height: 36)
                        .background(palette.specialKeyBackground)
                        .foregroundStyle(palette.keyText)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 4)
            .frame(height: 40)
        }
    }
}
