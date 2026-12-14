import Foundation
import ProgramistaKit
import UserNotifications

/// Centrum powiadomień systemu widziane przez pakiet (`NotificationScheduling`,
/// `docs/ios/powiadomienia.md`). Plan, kolejność, budżet 60 miejsc, strażnik i treść
/// liczy pakiet; adapter tylko tłumaczy je na żądania
/// `UNNotificationRequest`:
/// - wyzwalacz kalendarzowy z pełną datą w strefie `Europe/Warsaw` (kalendarz i strefa
///   w składnikach daty), żeby powiadomienie przyszło w tej samej bezwzględnej chwili także
///   po zmianie strefy telefonu (test `RemindersSystemTests` sprawdza `nextTriggerDate()`
///   przy innej strefie procesu);
/// - kategoria serii z jedną czynnością „Nie przypominaj więcej” (bez `.foreground` —
///   wykonuje się w tle), kategoria pojedyncza bez czynności, tekst przy ukrytych podglądach;
/// - dźwięk domyślny, bez plakietki, wątek = przypomnienie, poziom przerwania z planu
///   („Pilne”, czyli „Time Sensitive”, jest wyłączone: wymaga uprawnienia dostępnego tylko
///   z płatnym kontem Apple, więc aplikacja nie włącza `timeSensitiveEnabled`).
/// Stany `provisional` i `ephemeral` liczą się jak zgoda (aplikacja o nie nie prosi).
final class UserNotificationScheduler: NotificationScheduling, @unchecked Sendable {
    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    // MARK: zgoda

    func authorization() async -> NotificationAuthorization {
        let settings = await center.notificationSettings()
        return Self.authorization(settings.authorizationStatus)
    }

    /// Prośba o zgodę `[.alert, .sound]` — bez plakietki i bez „próbnych” powiadomień.
    /// System pyta tylko raz; błąd prośby nie zmienia stanu.
    func requestAuthorization() async -> NotificationAuthorization {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        return await authorization()
    }

    static func authorization(_ status: UNAuthorizationStatus) -> NotificationAuthorization {
        switch status {
        case .authorized, .provisional, .ephemeral:
            return .authorized
        case .denied:
            return .denied
        case .notDetermined:
            return .notDetermined
        @unknown default:
            return .notDetermined
        }
    }

    // MARK: żądania

    func pending() async -> [PendingNotification] {
        let requests = await center.pendingNotificationRequests()
        return requests
            .filter { $0.identifier.hasPrefix(NotificationIdentifiers.prefix) }
            .map { PendingNotification(identifier: $0.identifier, userInfo: Self.strings($0.content.userInfo)) }
    }

    func add(_ notification: PlannedNotification) async throws {
        try await center.add(Self.request(for: notification))
    }

    func removePending(_ identifiers: [String]) async {
        guard !identifiers.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    func removeDelivered(_ identifiers: [String]) async {
        guard !identifiers.isEmpty else { return }
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    // MARK: tłumaczenie planu

    /// Żądanie z planu pakietu.
    static func request(for notification: PlannedNotification) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.sound = .default
        content.threadIdentifier = notification.threadIdentifier
        content.categoryIdentifier = notification.categoryIdentifier
        var info: [AnyHashable: Any] = [:]
        for (key, value) in notification.userInfo {
            info[key] = value
        }
        content.userInfo = info
        content.targetContentIdentifier = notification.targetContentIdentifier
        content.relevanceScore = notification.relevanceScore
        switch notification.interruptionLevel {
        case .active:
            content.interruptionLevel = .active
        case .timeSensitive:
            content.interruptionLevel = .timeSensitive
        }
        return UNNotificationRequest(
            identifier: notification.identifier, content: content, trigger: trigger(for: notification.fireDate)
        )
    }

    /// Kalendarz gregoriański w strefie `Europe/Warsaw`.
    static var warsawCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: PolishTimeZone.identifier) ?? TimeZone(secondsFromGMT: 3600)!
        return calendar
    }

    /// Wyzwalacz bez powtórzeń z pełną datą (rok, miesiąc, dzień, godzina, minuta, sekunda),
    /// z kalendarzem i strefą w składnikach — ta sama bezwzględna chwila w każdej strefie telefonu.
    static func trigger(for date: Date) -> UNCalendarNotificationTrigger {
        let calendar = warsawCalendar
        var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
    }

    /// `userInfo` systemu sprowadzone do tekstów (pakiet porównuje skrót treści i daty).
    static func strings(_ userInfo: [AnyHashable: Any]) -> [String: String] {
        var result: [String: String] = [:]
        for (key, value) in userInfo {
            guard let key = key as? String else { continue }
            if let text = value as? String {
                result[key] = text
            } else if let number = value as? NSNumber {
                result[key] = number.stringValue
            }
        }
        return result
    }

    // MARK: kategorie

    /// Kategorie z czynnością „Nie przypominaj więcej” i tekstem przy ukrytych podglądach.
    /// Rejestrowane przy starcie, przed końcem uruchamiania aplikacji.
    static var categories: Set<UNNotificationCategory> {
        let stop = UNNotificationAction(
            identifier: NotificationIdentifiers.stopAction, title: ReminderText.stopAction, options: []
        )
        let series = UNNotificationCategory(
            identifier: NotificationIdentifiers.seriesCategory, actions: [stop], intentIdentifiers: [],
            hiddenPreviewsBodyPlaceholder: ReminderText.hiddenPreviewPlaceholder, options: []
        )
        let single = UNNotificationCategory(
            identifier: NotificationIdentifiers.singleCategory, actions: [], intentIdentifiers: [],
            hiddenPreviewsBodyPlaceholder: ReminderText.hiddenPreviewPlaceholder, options: []
        )
        return [series, single]
    }

    static func registerCategories(center: UNUserNotificationCenter = .current()) {
        center.setNotificationCategories(categories)
    }
}
