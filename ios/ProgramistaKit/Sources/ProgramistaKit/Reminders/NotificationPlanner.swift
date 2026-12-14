import Foundation

/// Krok 16a: planowanie powiadomień (`docs/ios/powiadomienia.md`, sekcja 6.2) — czysta funkcja.
/// System zachowuje 64 najwcześniejsze oczekujące powiadomienia: 60 miejsc na przypomnienia,
/// 1 na „strażnika”, 3 w rezerwie.
///
/// 1. Dla każdego przypomnienia seria (sekcja 5.3) bez chwil wcześniejszych niż „teraz + 30 s”.
/// 2. Wszystkie chwile rosnąco (przy remisie: wcześniejszy program, potem identyfikator).
/// 3. Pierwsze 60; jeśli zostały inne — strażnik minutę po 60. chwili.
/// 4. Identyfikatory `przyp.<uuid>.<numer>` i `przyp.straznik`; w `userInfo` skrót treści i daty.
/// 5. Różnica z oczekującymi: usuń nieobecne w planie, dodaj brakujące i zmienione.
public struct NotificationPlanOptions: Hashable, Sendable {
    /// Miejsca na powiadomienia przypomnień.
    public var budget: Int
    /// Strażnik tyle po ostatnim zaplanowanym.
    public var guardianDelay: TimeInterval
    /// Powiadomienia „Pilne” w ostatniej godzinie przed emisją. Wymagają uprawnienia „Time
    /// Sensitive Notifications”, a więc płatnego konta Apple, i aplikacja ich nie włącza
    /// (zawsze `false`); kod zostaje na wydanie przez App Store.
    public var timeSensitiveEnabled: Bool

    public init(budget: Int = 60, guardianDelay: TimeInterval = 60, timeSensitiveEnabled: Bool = false) {
        self.budget = budget
        self.guardianDelay = guardianDelay
        self.timeSensitiveEnabled = timeSensitiveEnabled
    }

    /// Apple: „Pilne” tylko dla zdarzeń „teraz albo w ciągu godziny”.
    public static let timeSensitiveWindow: TimeInterval = 3600
}

/// Plan: powiadomienia w kolejności chwil (z ewentualnym strażnikiem na końcu).
public struct NotificationPlan: Hashable, Sendable {
    public var notifications: [PlannedNotification]
    /// Ile powiadomień serii nie zmieściło się w budżecie (wtedy jest strażnik).
    public var omittedCount: Int

    public var hasGuardian: Bool { omittedCount > 0 }
}

/// Operacje uzgodnienia z systemem.
public struct NotificationChanges: Hashable, Sendable {
    /// Nowe i zastępowane (ten sam identyfikator zastępuje oczekujące).
    public var add: [PlannedNotification]
    /// Oczekujące, których nie ma w planie.
    public var remove: [String]

    public var isEmpty: Bool { add.isEmpty && remove.isEmpty }
}

public enum NotificationPlanner {
    /// Plan dla przypomnień w chwili `now`. `deviceOffset` — przesunięcie strefy telefonu
    /// (sekundy od UTC) w danej chwili: gdy różni się od polskiego w chwili emisji, treść ma
    /// dopisek „czasu polskiego”.
    public static func plan(
        reminders: [Reminder], settings: ReminderSettings, now: Date,
        zone: PolishTimeZone = .standard,
        deviceOffset: (Date) -> Int,
        options: NotificationPlanOptions = NotificationPlanOptions()
    ) -> NotificationPlan {
        struct Slot {
            let reminder: Reminder
            let entry: ReminderSeries.Entry
            let hasLater: Bool
        }
        var slots: [Slot] = []
        for reminder in reminders {
            let entries = ReminderSeries.entries(start: reminder.startDate, timing: reminder.timing(settings), now: now)
            for (index, entry) in entries.enumerated() {
                slots.append(Slot(reminder: reminder, entry: entry, hasLater: index < entries.count - 1))
            }
        }
        slots.sort { lhs, rhs in
            if lhs.entry.fireDate != rhs.entry.fireDate { return lhs.entry.fireDate < rhs.entry.fireDate }
            if lhs.reminder.startDate != rhs.reminder.startDate { return lhs.reminder.startDate < rhs.reminder.startDate }
            if lhs.reminder.id != rhs.reminder.id { return lhs.reminder.id.uuidString < rhs.reminder.id.uuidString }
            return lhs.entry.number < rhs.entry.number
        }
        let budget = max(0, options.budget)
        var notifications = slots.prefix(budget).map { slot in
            notification(for: slot.reminder, entry: slot.entry, hasLater: slot.hasLater, zone: zone, deviceOffset: deviceOffset, options: options)
        }
        let omitted = max(0, slots.count - budget)
        if omitted > 0, let last = notifications.last {
            notifications.append(guardian(at: last.fireDate.addingTimeInterval(options.guardianDelay)))
        }
        return NotificationPlan(notifications: notifications, omittedCount: omitted)
    }

    /// Różnica planu z oczekującymi (tylko z prefiksem `przyp.`). Bez zmian — brak operacji.
    public static func changes(plan: NotificationPlan, pending: [PendingNotification]) -> NotificationChanges {
        let ours = pending.filter { $0.identifier.hasPrefix(NotificationIdentifiers.prefix) }
        var pendingDigests: [String: String] = [:]
        for item in ours {
            pendingDigests[item.identifier] = item.userInfo[NotificationIdentifiers.digestKey] ?? ""
        }
        let planned = Set(plan.notifications.map(\.identifier))
        let remove = ours.map(\.identifier).filter { !planned.contains($0) }.sorted()
        let add = plan.notifications.filter { pendingDigests[$0.identifier] != $0.digest }
        return NotificationChanges(add: add, remove: remove)
    }

    /// Powiadomienie jednej chwili serii (sekcja 6.10).
    static func notification(
        for reminder: Reminder, entry: ReminderSeries.Entry, hasLater: Bool,
        zone: PolishTimeZone, deviceOffset: (Date) -> Int, options: NotificationPlanOptions
    ) -> PlannedNotification {
        let foreign = deviceOffset(reminder.startDate) != zone.secondsFromGMT(at: reminder.startDate)
        let body = ReminderText.notificationBody(
            station: reminder.stationName, start: reminder.start,
            minutesBefore: entry.minutesBefore, foreignZone: foreign
        )
        let withinHour = reminder.startDate.timeIntervalSince(entry.fireDate) <= NotificationPlanOptions.timeSensitiveWindow
        let level: NotificationInterruptionLevel = options.timeSensitiveEnabled && withinHour ? .timeSensitive : .active
        let category = hasLater ? NotificationIdentifiers.seriesCategory : NotificationIdentifiers.singleCategory
        let identifier = NotificationIdentifiers.reminder(reminder.id, number: entry.number)
        let relevance = entry.minutesBefore == 0 ? 1.0 : 0.5
        let title = reminder.displayTitle
        let thread = reminder.id.uuidString.lowercased()
        let digest = digestText([
            String(Int(entry.fireDate.timeIntervalSince1970)), title, body, category, level.rawValue, thread, String(relevance),
        ])
        return PlannedNotification(
            identifier: identifier, fireDate: entry.fireDate, title: title, body: body,
            threadIdentifier: thread, categoryIdentifier: category, interruptionLevel: level,
            relevanceScore: relevance, targetContentIdentifier: thread,
            userInfo: [
                NotificationIdentifiers.reminderKey: thread,
                NotificationIdentifiers.numberKey: String(entry.number),
                NotificationIdentifiers.digestKey: digest,
            ]
        )
    }

    /// Strażnik (sekcja 6.2, punkt 3): „Przypomnienia” — „Otwórz Programistę, aby zaplanować kolejne przypomnienia.”
    static func guardian(at date: Date) -> PlannedNotification {
        let digest = digestText([String(Int(date.timeIntervalSince1970)), ReminderText.guardianTitle, ReminderText.guardianBody])
        return PlannedNotification(
            identifier: NotificationIdentifiers.guardian, fireDate: date,
            title: ReminderText.guardianTitle, body: ReminderText.guardianBody,
            threadIdentifier: NotificationIdentifiers.guardian, categoryIdentifier: NotificationIdentifiers.singleCategory,
            interruptionLevel: .active, relevanceScore: 0.5, targetContentIdentifier: nil,
            userInfo: [NotificationIdentifiers.guardianKey: "1", NotificationIdentifiers.digestKey: digest]
        )
    }

    /// Skrót FNV-1a (64 bity) pól oddzielonych znakiem „|” — stały między uruchomieniami
    /// (w przeciwieństwie do `Hasher`).
    static func digestText(_ parts: [String]) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in parts.joined(separator: "|").utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        let hex = String(hash, radix: 16)
        return String(repeating: "0", count: max(0, 16 - hex.count)) + hex
    }
}
