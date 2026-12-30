import SwiftUI
import UIKit

enum KeyHorizontalEdge {
    case leading
    case center
    case trailing
}

/// Tecla nativa de iPhone SIN deformacion ni tiritar:
/// - Tamaño fijo estricto (42pt): las burbujas van en `.overlay(...)` para NUNCA alterar el layout ni empujar teclas vecinas.
/// - Vibracion haptica instantanea en cada toque.
/// - Menu de acentos al mantener presionado con alineacion inteligente segun borde izquierdo/derecho.
struct NativeCharacterKey: View {
    let rawKey: String
    let displayKey: String
    let uppercased: Bool
    let edge: KeyHorizontalEdge
    let palette: KeyboardPalette
    let onTap: (String) -> Void
    let onPressStateChange: (Bool) -> Void

    @State private var isPressed: Bool = false
    @State private var showAccents: Bool = false
    @State private var selectedAccentIndex: Int = 0
    @State private var longPressTask: Task<Void, Never>?

    private var accentVariants: [String] {
        KeyAccents.variants(for: rawKey, uppercased: uppercased)
    }

    private var popupAlignment: Alignment {
        switch edge {
        case .leading: return .bottomLeading
        case .center: return .bottom
        case .trailing: return .bottomTrailing
        }
    }

    var body: some View {
        RoundedRectangle(cornerRadius: 4.6, style: .continuous)
            .fill(isPressed ? palette.letterKeyPressed : palette.letterKeyBackground)
            .shadow(color: palette.keyShadow, radius: 0, x: 0, y: 1)
            .overlay(
                Text(displayKey)
                    .font(.system(size: displayKey.count > 1 ? 16 : 22, weight: .regular))
                    .foregroundStyle(palette.keyText)
                    .minimumScaleFactor(0.7)
            )
            .frame(maxWidth: .infinity)
            .frame(height: 42)
            // CRITICO: .overlay nunca modifica el tamaño de la tecla ni hace tiritar el teclado
            .overlay(alignment: popupAlignment) {
                if isPressed {
                    if showAccents && !accentVariants.isEmpty {
                        accentPopupView
                            .offset(y: -50)
                    } else {
                        calloutBubbleView
                            .offset(y: -48)
                    }
                }
            }
            .zIndex(isPressed ? 100 : 1)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !isPressed {
                            isPressed = true
                            onPressStateChange(true)
                            KeyboardHaptics.keyTap()
                            startLongPressTimer()
                        }
                        if showAccents && !accentVariants.isEmpty {
                            updateSelectedAccent(dragX: value.translation.width)
                        }
                    }
                    .onEnded { _ in
                        longPressTask?.cancel()
                        longPressTask = nil

                        let output: String
                        if showAccents && accentVariants.indices.contains(selectedAccentIndex) {
                            output = accentVariants[selectedAccentIndex]
                        } else {
                            output = displayKey
                        }

                        isPressed = false
                        showAccents = false
                        selectedAccentIndex = 0
                        onPressStateChange(false)

                        onTap(output)
                    }
            )
    }

    private var calloutBubbleView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(palette.calloutBackground)
                .shadow(color: .black.opacity(0.28), radius: 4, x: 0, y: 2)
                .frame(width: 44, height: 50)
            Text(displayKey)
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(palette.keyText)
        }
        .fixedSize()
        .allowsHitTesting(false)
    }

    private var accentPopupView: some View {
        HStack(spacing: 2) {
            ForEach(Array(accentVariants.enumerated()), id: \.offset) { idx, variant in
                Text(variant)
                    .font(.system(size: 20, weight: idx == selectedAccentIndex ? .semibold : .regular))
                    .foregroundStyle(idx == selectedAccentIndex ? Color.white : palette.keyText)
                    .frame(width: 30, height: 38)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(idx == selectedAccentIndex ? Color.blue : Color.clear)
                    )
            }
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(palette.calloutBackground)
                .shadow(color: .black.opacity(0.32), radius: 6, x: 0, y: 3)
        )
        .fixedSize()
        .allowsHitTesting(false)
    }

    private func startLongPressTimer() {
        longPressTask?.cancel()
        guard !accentVariants.isEmpty else { return }
        longPressTask = Task {
            try? await Task.sleep(nanoseconds: 340_000_000)
            if !Task.isCancelled && isPressed {
                await MainActor.run {
                    showAccents = true
                    selectedAccentIndex = min(1, accentVariants.count - 1)
                    KeyboardHaptics.strongTap()
                }
            }
        }
    }

    private func updateSelectedAccent(dragX: CGFloat) {
        let step: CGFloat = 28
        let baseIdx = min(1, accentVariants.count - 1)
        let delta = Int((dragX / step).rounded())
        let clamped = max(0, min(accentVariants.count - 1, baseIdx + delta))
        if clamped != selectedAccentIndex {
            selectedAccentIndex = clamped
            KeyboardHaptics.keyTap()
        }
    }
}

/// Barra espaciadora nativa con Trackpad y vibracion haptica.
struct SpacebarTrackpadKey: View {
    let label: String
    let palette: KeyboardPalette
    let onSpaceTap: () -> Void
    let onMoveCursor: (Int) -> Void

    @State private var isPressed: Bool = false
    @State private var isTrackpadActive: Bool = false
    @State private var accumulatedDragX: CGFloat = 0
    @State private var trackpadTimer: Task<Void, Never>?

    var body: some View {
        RoundedRectangle(cornerRadius: 4.6, style: .continuous)
            .fill(isTrackpadActive ? Color.blue.opacity(0.22) : (isPressed ? palette.letterKeyPressed : palette.letterKeyBackground))
            .shadow(color: palette.keyShadow, radius: 0, x: 0, y: 1)
            .overlay(
                Text(isTrackpadActive ? "◀  cursor  ▶" : label)
                    .font(.system(size: isTrackpadActive ? 13 : 15, weight: isTrackpadActive ? .semibold : .regular))
                    .foregroundStyle(isTrackpadActive ? Color.blue : palette.keyText)
            )
            .frame(maxWidth: .infinity)
            .frame(height: 42)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !isPressed {
                            isPressed = true
                            accumulatedDragX = 0
                            KeyboardHaptics.keyTap()
                            trackpadTimer?.cancel()
                            trackpadTimer = Task {
                                try? await Task.sleep(nanoseconds: 360_000_000)
                                if !Task.isCancelled && isPressed {
                                    await MainActor.run {
                                        isTrackpadActive = true
                                        KeyboardHaptics.strongTap()
                                    }
                                }
                            }
                        }

                        if isTrackpadActive {
                            let step: CGFloat = 12
                            let delta = value.translation.width - accumulatedDragX
                            if abs(delta) >= step {
                                let steps = Int(delta / step)
                                accumulatedDragX += CGFloat(steps) * step
                                onMoveCursor(steps)
                                KeyboardHaptics.keyTap()
                            }
                        }
                    }
                    .onEnded { _ in
                        trackpadTimer?.cancel()
                        trackpadTimer = nil
                        let wasTrackpad = isTrackpadActive
                        isPressed = false
                        isTrackpadActive = false
                        accumulatedDragX = 0
                        if !wasTrackpad {
                            onSpaceTap()
                        }
                    }
            )
    }
}

/// Tecla de borrado inteligente estilo iPhone con vibracion haptica y borrado acelerado por palabra.
struct SmartBackspaceKey: View {
    let palette: KeyboardPalette
    let onDeleteCharacter: () -> Void
    let onDeleteWord: () -> Void

    @State private var isPressed: Bool = false
    @State private var repeatTask: Task<Void, Never>?

    var body: some View {
        RoundedRectangle(cornerRadius: 4.6, style: .continuous)
            .fill(isPressed ? palette.letterKeyBackground : palette.specialKeyBackground)
            .shadow(color: palette.keyShadow, radius: 0, x: 0, y: 1)
            .overlay(
                Image(systemName: isPressed ? "delete.left.fill" : "delete.left")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(palette.keyText)
            )
            .frame(width: 44, height: 42)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !isPressed else { return }
                        isPressed = true
                        KeyboardHaptics.specialTap()
                        onDeleteCharacter()
                        startRepeatDelete()
                    }
                    .onEnded { _ in
                        isPressed = false
                        repeatTask?.cancel()
                        repeatTask = nil
                    }
            )
    }

    private func startRepeatDelete() {
        repeatTask?.cancel()
        repeatTask = Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            var elapsedMs = 0
            while !Task.isCancelled && isPressed {
                await MainActor.run {
                    KeyboardHaptics.specialTap()
                    if elapsedMs >= 1200 {
                        onDeleteWord()
                    } else {
                        onDeleteCharacter()
                    }
                }
                let delayMs = elapsedMs >= 1200 ? 110 : 75
                try? await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000)
                elapsedMs += delayMs
            }
        }
    }
}
