import Foundation

/// Configuracion fija compartida entre la App y el Teclado (sin necesidad de App Groups).
/// GitHub Actions reemplaza automaticamente los valores desde tus GitHub Secrets al compilar el .ipa.
enum AppConfig {
    static let serverBaseURL: String = "https://YOUR_SERVER_URL"
    static let apiToken: String = "YOUR_API_TOKEN"
}
