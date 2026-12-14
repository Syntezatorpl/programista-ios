#if DEBUG
import Foundation

/// Centrum powiadomień w pamięci: testy pakietu i atrapa w testach interfejsu (zmienna
/// `PROGRAMISTA_UI_POWIADOMIENIA`). Jak system zachowuje najwyżej `capacity`
/// najwcześniejszych oczekujących (w systemie 64).
public actor InMemoryNotificationScheduler: NotificationScheduling {
    public struct Failure: Error, Hashable, Sendable {
        public init() {}
    }

    public let capacity: Int
    public private(set) var authorizationState: NotificationAuthorization
    /// Odpowiedź „użytkownika” na prośbę o zgodę.
    public let answer: NotificationAuthorization
    public private(set) var pendingByID: [String: PlannedNotification] = [:]
    public private(set) var deliveredByID: [String: PlannedNotification] = [:]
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
        for identifier in identifiers {
            pendingByID[identifier] = nil
        }
    }

    public func removeDelivered(_ identifiers: [String]) async {
        guard !identifiers.isEmpty else { return }
        for identifier in identifiers {
            deliveredByID[identifier] = nil
        }
    }

    // MARK: sterowanie w testach

    public func setAuthorization(_ state: NotificationAuthorization) {
        authorizationState = state
    }

    public func failNextAdds(_ count: Int) {
        failingAdds = count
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
#endif
