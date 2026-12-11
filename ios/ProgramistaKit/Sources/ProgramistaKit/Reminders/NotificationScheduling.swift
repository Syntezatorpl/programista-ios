import Foundation

/// Krok 16a: systemowe centrum powiadomień widziane przez pakiet (`docs/ios/powiadomienia.md`,
/// sekcje 6.1, 6.2 i 9.1). Pakiet nie importuje `UserNotifications` (Linux); adapter nad
/// `UNUserNotificationCenter` powstaje w aplikacji w kroku 16b i tłumaczy te typy na
/// `UNNotificationRequest`, `UNCalendarNotificationTrigger` (strefa `Europe/Warsaw`) i kategorie.

/// Stan zgody na powiadomienia (`UNAuthorizationStatus` sprowadzony do trzech przypadków:
/// `provisional` i `ephemeral` adapter traktuje jak `authorized`).
public enum NotificationAuthorization: String, Hashable, Sendable {
    case notDetermined
    case authorized
    case denied
}

/// Poziom przerwania (`UNNotificationInterruptionLevel`): „Pilne” tylko w wariancie
/// z uprawnieniem „Time Sensitive Notifications” (TestFlight, sekcja 6.12).
public enum NotificationInterruptionLevel: String, Hashable, Sendable {
    case active
    case timeSensitive
}

/// Jedno zaplanowane powiadomienie — wszystko, czego adapter potrzebuje do żądania.
public struct PlannedNotification: Hashable, Sendable {
    /// `przyp.<uuid>.<numer>` albo `przyp.straznik`.
    public var identifier: String
    /// Bezwzględna chwila (adapter buduje wyzwalacz kalendarzowy w strefie `Europe/Warsaw`).
    public var fireDate: Date
    public var title: String
    public var body: String
    /// Wątek: powiadomienia jednej serii układają się w jeden stos (`threadIdentifier`).
    public var threadIdentifier: String
    /// `przypomnienie-seria` (z czynnością „Nie przypominaj więcej”) albo `przypomnienie`.
    public var categoryIdentifier: String
    public var interruptionLevel: NotificationInterruptionLevel
    /// 1,0 w chwili rozpoczęcia, 0,5 pozostałe.
    public var relevanceScore: Double
    /// Identyfikator przypomnienia (`targetContentIdentifier`); strażnik — brak.
    public var targetContentIdentifier: String?
    /// `przypomnienie`, `numer`, `skrot` (skrót treści i daty — do porównania z oczekującymi).
    public var userInfo: [String: String]

    public init(
        identifier: String, fireDate: Date, title: String, body: String, threadIdentifier: String,
        categoryIdentifier: String, interruptionLevel: NotificationInterruptionLevel = .active,
        relevanceScore: Double = 0.5, targetContentIdentifier: String? = nil, userInfo: [String: String] = [:]
    ) {
        self.identifier = identifier
        self.fireDate = fireDate
        self.title = title
        self.body = body
        self.threadIdentifier = threadIdentifier
        self.categoryIdentifier = categoryIdentifier
        self.interruptionLevel = interruptionLevel
        self.relevanceScore = relevanceScore
        self.targetContentIdentifier = targetContentIdentifier
        self.userInfo = userInfo
    }

    public var digest: String { userInfo[NotificationIdentifiers.digestKey] ?? "" }
}

/// Oczekujące powiadomienie odczytane z systemu (`pendingNotificationRequests`).
public struct PendingNotification: Hashable, Sendable {
    public var identifier: String
    public var userInfo: [String: String]

    public init(identifier: String, userInfo: [String: String]) {
        self.identifier = identifier
        self.userInfo = userInfo
    }
}

/// Identyfikatory, kategorie i klucze `userInfo` (sekcje 6.2 i 6.9).
public enum NotificationIdentifiers {
    public static let prefix = "przyp."
    public static let guardian = "przyp.straznik"
    /// Kategoria powiadomień, po których są kolejne z serii — z czynnością „Nie przypominaj więcej”.
    public static let seriesCategory = "przypomnienie-seria"
    /// Ostatnie i pojedyncze — bez czynności.
    public static let singleCategory = "przypomnienie"
    /// Czynność „Nie przypominaj więcej” (bez `.foreground`, wykonuje się w tle).
    public static let stopAction = "przyp.stop"

    public static let reminderKey = "przypomnienie"
    public static let numberKey = "numer"
    public static let digestKey = "skrot"
    public static let guardianKey = "straznik"

    /// `przyp.<uuid małymi literami>.<numer>`.
    public static func reminder(_ id: UUID, number: Int) -> String {
        "\(prefix)\(id.uuidString.lowercased()).\(number)"
    }

    /// Przypomnienie i numer z identyfikatora; strażnik i obce — `nil`.
    public static func parse(_ identifier: String) -> (id: UUID, number: Int)? {
        guard identifier.hasPrefix(prefix), identifier != guardian else { return nil }
        let parts = identifier.dropFirst(prefix.count).split(separator: ".")
        guard parts.count == 2, let id = UUID(uuidString: String(parts[0])), let number = Int(parts[1]) else {
            return nil
        }
        return (id, number)
    }

    /// Wszystkie możliwe identyfikatory serii przypomnienia (10 i jedno „w chwili
    /// rozpoczęcia” po pominięciu przeszłości) — do usunięcia oczekujących i dostarczonych.
    public static func all(for id: UUID) -> [String] {
        (1...(ReminderSeries.maximumCount + 1)).map { reminder(id, number: $0) }
    }
}

/// Systemowe centrum powiadomień. Adapter w aplikacji (krok 16b) i `InMemoryNotificationScheduler`
/// (testy, atrapa interfejsu). Wywołania mogą pochodzić z dowolnego wątku.
public protocol NotificationScheduling: Sendable {
    /// Bieżący stan zgody (`notificationSettings()`).
    func authorization() async -> NotificationAuthorization
    /// Prośba o zgodę (`requestAuthorization(options: [.alert, .sound])`); system pyta tylko raz.
    /// Zwraca stan po odpowiedzi.
    func requestAuthorization() async -> NotificationAuthorization
    /// Oczekujące żądania z prefiksem `przyp.`.
    func pending() async -> [PendingNotification]
    /// Dodaje albo zastępuje żądanie o tym samym identyfikatorze.
    func add(_ notification: PlannedNotification) async throws
    func removePending(_ identifiers: [String]) async
    func removeDelivered(_ identifiers: [String]) async
}

/// Centrum powiadomień w pamięci: testy pakietu i atrapa w testach interfejsu (krok 16b,
/// zmienna `PROGRAMISTA_UI_POWIADOMIENIA`). Jak system zachowuje najwyżej `capacity`
/// najwcześniejszych oczekujących (sekcja 6.2: 64).
public actor InMemoryNotificationScheduler: NotificationScheduling {
    public enum Operation: Hashable, Sendable {
        case add(String)
        case removePending([String])
        case removeDelivered([String])
        case requestAuthorization
    }

    public struct Failure: Error, Hashable, Sendable {
        public init() {}
    }

    public let capacity: Int
    public private(set) var authorizationState: NotificationAuthorization
    /// Odpowiedź „użytkownika” na prośbę o zgodę.
    public private(set) var answer: NotificationAuthorization
    public private(set) var pendingByID: [String: PlannedNotification] = [:]
    public private(set) var deliveredByID: [String: PlannedNotification] = [:]
    public private(set) var operations: [Operation] = []
    public private(set) var requestCount = 0
    /// Liczba kolejnych `add`, które mają się nie udać.
    public private(set) var failingAdds = 0

    public init(
        authorization: NotificationAuthorization = .notDetermined,
        answer: NotificationAuthorization = .authorized,
        capacity: Int = 64
    ) {
        self.authorizationState = authorization
        self.answer = answer
        self.capacity = capacity
    }

    public func authorization() async -> NotificationAuthorization {
        authorizationState
    }

    public func requestAuthorization() async -> NotificationAuthorization {
        operations.append(.requestAuthorization)
        if authorizationState == .notDetermined {
            requestCount += 1
            authorizationState = answer
        }
        return authorizationState
    }

    public func pending() async -> [PendingNotification] {
        pendingByID.values
            .sorted { ($0.fireDate, $0.identifier) < ($1.fireDate, $1.identifier) }
            .map { PendingNotification(identifier: $0.identifier, userInfo: $0.userInfo) }
    }

    public func add(_ notification: PlannedNotification) async throws {
        if failingAdds > 0 {
            failingAdds -= 1
            throw Failure()
        }
        operations.append(.add(notification.identifier))
        pendingByID[notification.identifier] = notification
        if pendingByID.count > capacity {
            // System zachowuje najwcześniejsze — odrzuca najpóźniejsze.
            let sorted = pendingByID.values.sorted { ($0.fireDate, $0.identifier) < ($1.fireDate, $1.identifier) }
            for dropped in sorted.dropFirst(capacity) {
                pendingByID[dropped.identifier] = nil
            }
        }
    }

    public func removePending(_ identifiers: [String]) async {
        guard !identifiers.isEmpty else { return }
        operations.append(.removePending(identifiers))
        for identifier in identifiers {
            pendingByID[identifier] = nil
        }
    }

    public func removeDelivered(_ identifiers: [String]) async {
        guard !identifiers.isEmpty else { return }
        operations.append(.removeDelivered(identifiers))
        for identifier in identifiers {
            deliveredByID[identifier] = nil
        }
    }

    // MARK: sterowanie w testach

    public func setAuthorization(_ state: NotificationAuthorization) {
        authorizationState = state
    }

    public func setAnswer(_ answer: NotificationAuthorization) {
        self.answer = answer
    }

    public func failNextAdds(_ count: Int) {
        failingAdds = count
    }

    public func clearOperations() {
        operations.removeAll()
    }

    /// „Dostarcza” powiadomienia o chwili nie późniejszej niż `date`.
    public func deliver(upTo date: Date) {
        for (identifier, notification) in pendingByID where notification.fireDate <= date {
            pendingByID[identifier] = nil
            deliveredByID[identifier] = notification
        }
    }

    /// Oczekujące posortowane po chwili.
    public var pendingSorted: [PlannedNotification] {
        pendingByID.values.sorted { ($0.fireDate, $0.identifier) < ($1.fireDate, $1.identifier) }
    }
}
