import SwiftUI
import UIKit

/// Generador haptico persistente y pre-preparado para vibracion instantanea al escribir (como iPhone nativo).
@MainActor
enum KeyboardHaptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let soft = UIImpactFeedbackGenerator(style: .soft)

    static func prepare() {
        light.prepare()
        medium.prepare()
        soft.prepare()
    }

    static func keyTap() {
        UIDevice.current.playInputClick()
        light.impactOccurred(intensity: 0.75)
        light.prepare()
    }

    static func specialTap() {
        UIDevice.current.playInputClick()
        soft.impactOccurred(intensity: 0.85)
        soft.prepare()
    }

    static func strongTap() {
        medium.impactOccurred(intensity: 0.9)
        medium.prepare()
    }
}

/// Paleta exacta del teclado nativo de iPhone (Modo Claro y Modo Oscuro).
struct KeyboardPalette {
    let colorScheme: ColorScheme

    var background: Color {
        colorScheme == .dark
            ? Color(red: 0.11, green: 0.11, blue: 0.12)
            : Color(red: 0.82, green: 0.835, blue: 0.855)
    }

    var barBackground: Color {
        colorScheme == .dark
            ? Color(red: 0.15, green: 0.15, blue: 0.165)
            : Color(red: 0.87, green: 0.88, blue: 0.90)
    }

    var letterKeyBackground: Color {
        colorScheme == .dark
            ? Color(red: 0.39, green: 0.39, blue: 0.41)
            : Color.white
    }

    var letterKeyPressed: Color {
        colorScheme == .dark
            ? Color(red: 0.50, green: 0.50, blue: 0.52)
            : Color(red: 0.90, green: 0.91, blue: 0.93)
    }

    var specialKeyBackground: Color {
        colorScheme == .dark
            ? Color(red: 0.26, green: 0.26, blue: 0.28)
            : Color(red: 0.675, green: 0.695, blue: 0.73)
    }

    var activeModifierBackground: Color { Color.white }
    var activeModifierForeground: Color { Color.black }

    var keyShadow: Color {
        colorScheme == .dark
            ? Color.black.opacity(0.65)
            : Color(red: 0.53, green: 0.54, blue: 0.56)
    }

    var calloutBackground: Color {
        colorScheme == .dark
            ? Color(red: 0.43, green: 0.43, blue: 0.45)
            : Color.white
    }

    var keyText: Color {
        colorScheme == .dark ? Color.white : Color.black
    }

    var chipBackground: Color {
        colorScheme == .dark
            ? Color(red: 0.24, green: 0.24, blue: 0.26)
            : Color.white
    }

    var cardBackground: Color {
        colorScheme == .dark
            ? Color(red: 0.20, green: 0.20, blue: 0.22)
            : Color.white
    }
}

/// Variantes acentuadas nativas de iPhone al mantener pulsada una tecla.
enum KeyAccents {
    static let map: [String: [String]] = [
        "a": ["a", "á", "à", "ä", "â", "ã", "ª"],
        "e": ["e", "é", "è", "ë", "ê"],
        "i": ["i", "í", "ì", "ï", "î"],
        "o": ["o", "ó", "ò", "ö", "ô", "õ", "º"],
        "u": ["u", "ú", "ü", "ù", "û"],
        "n": ["n", "ñ"],
        "c": ["c", "ç"],
        "?": ["?", "¿"],
        "!": ["!", "¡"],
        "-": ["-", "–", "—", "•"],
        ".": [".", "…"],
        "$": ["$", "€", "£", "¥", "₩"],
        "\"": ["\"", "«", "»", "“", "”"],
        "'": ["'", "‘", "’", "`"],
    ]

    static func variants(for key: String, uppercased: Bool) -> [String] {
        guard let base = map[key.lowercased()] else { return [] }
        return uppercased ? base.map { $0.uppercased() } : base
    }
}

struct EmojiCategory: Identifiable {
    let id: String
    let icon: String
    let emojis: [String]
}

enum EmojiCatalog {
    static let defaultFrequent: [String] = [
        "😂","❤️","😍","🔥","😭","🙏","👍","🥰",
        "😘","🥺","✨","💀","🤣","🙌","👀","💯",
        "🫶","🥳","😊","😅","😎","🤔","👏","💪",
        "🤗","🤭","😌","😜","❤️‍🔥","💕","🎉","☕",
    ]

    static let categories: [EmojiCategory] = [
        EmojiCategory(
            id: "frequent",
            icon: "🕒",
            emojis: defaultFrequent
        ),
        EmojiCategory(
            id: "faces",
            icon: "😀",
            emojis: [
                "😀","😃","😄","😁","😆","😅","🤣","😂",
                "🙂","🙃","😉","😊","😇","🥰","😍","🤩",
                "😘","😋","😛","😜","🤪","😝","🤑","🤗",
                "🤭","🤫","🤔","🫡","🤐","🤨","😐","😑",
                "😶","😏","😒","🙄","😬","😌","😔","😪",
                "😴","😷","🤒","🥵","🥶","🤯","🥳","😎",
                "🤓","😕","😟","😮","😲","😳","🥺","😭",
                "😤","😠","😡","🤬","😈","💀","💩","🤡",
            ]
        ),
        EmojiCategory(
            id: "hands",
            icon: "👍",
            emojis: [
                "👍","👎","👏","🙌","🫶","🙏","🤝","👌",
                "🤌","✌️","🤞","🤟","🤘","🤙","👋","🤚",
                "🖐️","✋","🖖","💪","🦾","✍️","🤳","💅",
                "👀","👁️","🧠","🫀","🔥","✨","💯","⚡",
            ]
        ),
        EmojiCategory(
            id: "hearts",
            icon: "❤️",
            emojis: [
                "❤️","🩷","🧡","💛","💚","💙","🩵","💜",
                "🖤","🤍","🤎","💔","❤️‍🔥","❤️‍🩹","💕","💞",
                "💓","💗","💖","💘","💝","💋","🌹","💐",
                "🌸","🌻","☀️","🌙","⭐","🌈","🦋","🍀",
            ]
        ),
        EmojiCategory(
            id: "life",
            icon: "🎉",
            emojis: [
                "🎉","🎊","🎈","🎁","🎂","🥂","🍻","☕",
                "🍕","🍔","🌮","🍣","🍟","🍦","🍰","🍫",
                "🚀","✈️","🚗","🏠","📱","💻","🎧","🎵",
                "📸","⚽","🏀","🎮","📌","✅","❌","⚠️",
            ]
        ),
    ]
}

/// Guarda localmente los emojis mas usados por el usuario dentro del teclado (sin necesitar App Groups).
@MainActor
final class FrequentEmojiStore: ObservableObject {
    private static let storageKey = "keyla_frequent_emojis_v1"
    @Published private(set) var emojis: [String]

    init() {
        if let saved = UserDefaults.standard.stringArray(forKey: Self.storageKey), !saved.isEmpty {
            self.emojis = saved
        } else {
            self.emojis = EmojiCatalog.defaultFrequent
        }
    }

    func recordUse(_ emoji: String) {
        var list = emojis.filter { $0 != emoji }
        list.insert(emoji, at: 0)
        if list.count > 32 {
            list = Array(list.prefix(32))
        }
        emojis = list
        UserDefaults.standard.set(list, forKey: Self.storageKey)
    }
}
