import Foundation
import UserNotifications

@MainActor
final class NotificationManager: ObservableObject {
    static let shared = NotificationManager()
    @Published var isAuthorized: Bool = false

    private init() {}

    func requestPermission() async {
        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
            isAuthorized = granted
        } catch {
            isAuthorized = false
        }
    }

    func scheduleDailyQuizNotifications(words: [SavedWord]) async {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        guard !words.isEmpty else { return }
        let sample = Array(words.shuffled().prefix(3))
        let hours = [11, 16, 20]

        for (index, word) in sample.enumerated() {
            let content = UNMutableNotificationContent()
            content.title = "Mini-Quiz: ¿Que significa '\(word.targetWord)'?"
            content.body = "Respuesta: \(word.sourceWord)"
            content.sound = .default

            var dateComponents = DateComponents()
            dateComponents.hour = hours[index % hours.count]
            dateComponents.minute = 0

            let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
            let req = UNNotificationRequest(
                identifier: "keyla-quiz-\(index)",
                content: content,
                trigger: trigger
            )
            try? await center.add(req)
        }
    }
}
