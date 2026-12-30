import SwiftUI

@MainActor
final class AppState: ObservableObject {
    @Published var words: [SavedWord] = []
    @Published var settings: UserSettingsPayload = .defaultValue
    @Published var isLoadingWords: Bool = false
    @Published var errorMessage: String?

    func loadAll() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.loadWords() }
            group.addTask { await self.loadSettings() }
        }
    }

    func loadWords() async {
        isLoadingWords = true
        defer { isLoadingWords = false }
        do {
            words = try await APIClient.shared.fetchWords(limit: 200)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadSettings() async {
        do {
            settings = try await APIClient.shared.fetchSettings()
        } catch {
            // Mantiene valores por defecto si el servidor aun no responde
        }
    }

    func saveSettings(_ newSettings: UserSettingsPayload) async {
        settings = newSettings
        do {
            settings = try await APIClient.shared.updateSettings(newSettings)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func reviewWord(id: String, known: Bool) async {
        do {
            let updated = try await APIClient.shared.reviewWord(id: id, known: known)
            if let idx = words.firstIndex(where: { $0.id == id }) {
                words[idx] = updated
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteWord(id: String) async {
        words.removeAll { $0.id == id }
        do {
            try await APIClient.shared.deleteWord(id: id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ContentView: View {
    @StateObject private var appState = AppState()

    var body: some View {
        TabView {
            VocabularyView(appState: appState)
                .tabItem {
                    Label("Vocabulario", systemImage: "book.fill")
                }

            ReviewSwipeView(appState: appState)
                .tabItem {
                    Label("Repasar", systemImage: "rectangle.stack.fill")
                }

            SettingsView(appState: appState)
                .tabItem {
                    Label("Ajustes", systemImage: "gearshape.fill")
                }
        }
        .task {
            await appState.loadAll()
        }
    }
}
