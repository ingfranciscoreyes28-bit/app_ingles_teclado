import SwiftUI
import UIKit

/// Vista raiz que habilita el sonido de clic nativo del teclado de iPhone.
private final class KeyboardRootView: UIView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}

final class KeyboardViewController: UIInputViewController {
    private let viewModel = KeyboardViewModel()
    private var hostingController: UIHostingController<KeyboardView>?
    private var heightConstraint: NSLayoutConstraint?
    private var lastSpaceTap: Date = .distantPast

    override func loadView() {
        self.view = KeyboardRootView()
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        KeyboardHaptics.prepare()
        viewModel.loadRemoteSettings()
        viewModel.updateReturnKey(type: textDocumentProxy.returnKeyType)

        let keyboardView = KeyboardView(
            viewModel: viewModel,
            onInsertText: { [weak self] text in
                self?.insertTextAndSync(text)
            },
            onSpaceTap: { [weak self] in
                self?.handleSpaceTap()
            },
            onDeleteCharacter: { [weak self] in
                self?.deleteCharacterAndSync()
            },
            onDeleteWord: { [weak self] in
                self?.deleteWordAndSync()
            },
            onMoveCursor: { [weak self] offset in
                self?.textDocumentProxy.adjustTextPosition(byCharacterOffset: offset)
            },
            onApplySuggestion: { [weak self] suggestion in
                self?.applySuggestion(suggestion)
            },
            onReplaceWithTranslation: { [weak self] translated, charsToDelete in
                self?.replaceText(with: translated, deleteCount: charsToDelete)
            },
            onNextKeyboard: { [weak self] in
                self?.advanceToNextInputMode()
            },
            showGlobeKey: needsInputModeSwitchKey
        )

        let host = UIHostingController(rootView: keyboardView)
        if #available(iOS 16.0, *) {
            // Evita que SwiftUI recalcule y haga tiritar la altura del teclado en cada pulsacion
            host.sizingOptions = []
        }
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false

        addChild(host)
        view.addSubview(host.view)
        host.didMove(toParent: self)

        // Altura estrictamente bloqueada a 288pt (barra 76pt + cuerpo 212pt)
        let height = view.heightAnchor.constraint(equalToConstant: 288)
        height.priority = UILayoutPriority(999)
        self.heightConstraint = height

        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            height,
        ])
        self.hostingController = host
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        KeyboardHaptics.prepare()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        viewModel.updateReturnKey(type: textDocumentProxy.returnKeyType)
        viewModel.syncTextFromDocument(textDocumentProxy.documentContextBeforeInput)
    }

    // MARK: - Acciones de escritura nativa

    private func insertTextAndSync(_ text: String) {
        viewModel.clearUndoAutoCorrection()
        textDocumentProxy.insertText(text)
        viewModel.syncTextFromDocument(textDocumentProxy.documentContextBeforeInput)
    }

    private func handleSpaceTap() {
        let now = Date()
        let before = textDocumentProxy.documentContextBeforeInput ?? ""

        // Doble toque en espacio inserta ". " igual que iPhone nativo
        if now.timeIntervalSince(lastSpaceTap) < 0.32,
           before.hasSuffix(" "),
           !before.hasSuffix(". "),
           !before.hasSuffix("  ") {
            textDocumentProxy.deleteBackward()
            textDocumentProxy.insertText(". ")
            lastSpaceTap = .distantPast
            viewModel.clearUndoAutoCorrection()
            viewModel.syncTextFromDocument(textDocumentProxy.documentContextBeforeInput)
            return
        }

        // Autocorreccion automatica con UITextChecker al presionar espacio
        if let correction = viewModel.computeAutoCorrectionBeforeSpace(beforeInput: before) {
            for _ in 0..<correction.deleteCount {
                textDocumentProxy.deleteBackward()
            }
            textDocumentProxy.insertText(correction.replacement + " ")
        } else {
            textDocumentProxy.insertText(" ")
        }

        lastSpaceTap = now
        viewModel.syncTextFromDocument(textDocumentProxy.documentContextBeforeInput)
    }

    private func deleteCharacterAndSync() {
        // Si el usuario borra justo despues de una autocorreccion, restaura su palabra original
        if let undo = viewModel.consumeUndoAutoCorrection(beforeInput: textDocumentProxy.documentContextBeforeInput) {
            for _ in 0..<undo.deleteCount {
                textDocumentProxy.deleteBackward()
            }
            textDocumentProxy.insertText(undo.original)
            viewModel.syncTextFromDocument(textDocumentProxy.documentContextBeforeInput)
            return
        }

        textDocumentProxy.deleteBackward()
        viewModel.syncTextFromDocument(textDocumentProxy.documentContextBeforeInput)
    }

    private func deleteWordAndSync() {
        viewModel.clearUndoAutoCorrection()
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        guard !before.isEmpty else { return }

        var count = 0
        var sawNonSpace = false
        for ch in before.reversed() {
            if ch == "\n" {
                if count == 0 { count = 1 }
                break
            }
            if ch.isWhitespace {
                if sawNonSpace { break }
                count += 1
            } else {
                sawNonSpace = true
                count += 1
            }
        }
        for _ in 0..<max(1, count) {
            textDocumentProxy.deleteBackward()
        }
        viewModel.syncTextFromDocument(textDocumentProxy.documentContextBeforeInput)
    }

    private func applySuggestion(_ suggestion: String) {
        viewModel.clearUndoAutoCorrection()
        let current = viewModel.currentWord
        for _ in 0..<current.count {
            textDocumentProxy.deleteBackward()
        }
        textDocumentProxy.insertText(suggestion + " ")
        viewModel.syncTextFromDocument(textDocumentProxy.documentContextBeforeInput)
    }

    private func replaceText(with translated: String, deleteCount: Int) {
        viewModel.clearUndoAutoCorrection()
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let trailingSpaces = before.reversed().prefix(while: { $0 == " " }).count
        let totalDelete = deleteCount + trailingSpaces
        for _ in 0..<totalDelete {
            textDocumentProxy.deleteBackward()
        }
        textDocumentProxy.insertText(translated)
    }
}
