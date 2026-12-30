import SwiftUI

struct SettingsView: View {
    @ObservedObject var appState: AppState
    @StateObject private var notifications = NotificationManager.shared
    @State private var statusBanner: String?

    private let languages = [
        ("es", "Español"),
        ("en", "Inglés"),
        ("pt", "Portugués"),
        ("fr", "Francés"),
        ("de", "Alemán"),
        ("it", "Italiano"),
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("Idiomas (sincronizados en Supabase)") {
                    Picker("Escribo en", selection: Binding(
                        get: { appState.settings.sourceLang },
                        set: { newVal in
                            var updated = appState.settings
                            updated.sourceLang = newVal
                            Task { await appState.saveSettings(updated) }
                        }
                    )) {
                        ForEach(languages, id: \.0) { code, name in
                            Text(name).tag(code)
                        }
                    }

                    Picker("Traducir a", selection: Binding(
                        get: { appState.settings.targetLang },
                        set: { newVal in
                            var updated = appState.settings
                            updated.targetLang = newVal
                            Task { await appState.saveSettings(updated) }
                        }
                    )) {
                        ForEach(languages, id: \.0) { code, name in
                            Text(name).tag(code)
                        }
                    }

                    Toggle("Guardar palabra al tocarla", isOn: Binding(
                        get: { appState.settings.autoSaveOnTap },
                        set: { newVal in
                            var updated = appState.settings
                            updated.autoSaveOnTap = newVal
                            Task { await appState.saveSettings(updated) }
                        }
                    ))
                }

                Section("Mini-Quizzes diarios (Notificaciones locales)") {
                    Button("Activar recordatorios diarios") {
                        Task {
                            await notifications.requestPermission()
                            if notifications.isAuthorized {
                                await notifications.scheduleDailyQuizNotifications(words: appState.words)
                                statusBanner = "Recordatorios programados (11:00, 16:00 y 20:00)."
                            } else {
                                statusBanner = "Activa las notificaciones en Ajustes del iPhone."
                            }
                        }
                    }
                    if let statusBanner {
                        Text(statusBanner)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Servidor conectado") {
                    LabeledContent("URL", value: AppConfig.serverBaseURL)
                        .font(.footnote)
                }

                Section("Configuracion obligatoria en iPhone") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("1. Activa el teclado: Ajustes → General → Teclado → Teclados → Agregar nuevo teclado → KeylaClone.")
                        Text("2. Activa acceso a internet: entra al teclado KeylaClone y activa 'Permitir acceso completo'.")
                        Text("3. Evita el banner al traducir portapapeles: Ajustes → Apps → KeylaClone → Pegar desde otras apps → Permitir.")
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Ajustes")
        }
    }
}
