import Foundation
import Observation

/// Sekcja dnia na liście przypomnień.
public struct ReminderDaySection: Hashable, Sendable, Identifiable {
    public let day: CalendarDay
    /// „Dziś, środa, 9 grudnia” (cecha nagłówka).
    public let header: String
    public let rows: [ReminderListRow]

    public var id: CalendarDay { day }
}

/// Wiersz listy przypomnień: jeden element, łącze do szczegółów programu.
public struct ReminderListRow: Hashable, Sendable, Identifiable {
    public let id: UUID
    /// „19:30, Wiadomości, TVP 1, 15 minut przed, potem co 5 minut, godzina zmieniona z 19:25”.
    public let accessibilityLabel: String
    public let timeText: String
    public let titleText: String
    public let stationText: String
    /// „15 minut przed, potem co 5 minut”.
    public let timingText: String
    /// Adnotacje uzgodnienia (kolejne linie na ekranie).
    public let annotations: [String]
    /// „Usuń przypomnienie”, „Edytuj przypomnienie…”.
    public let options: [ReminderOption]
    public let detailsSource: ProgramDetailsModel.Source
}

/// Ekran „Przypomnienia”: wiersz „Ustawienia powiadomień”, sekcje po dniach,
/// „Usuń wszystkie przypomnienia”.
@MainActor
@Observable
public final class RemindersListModel {
    private let service: RemindersService

    public init(service: RemindersService) {
        self.service = service
    }

    public var title: String { ReminderText.remindersTitle }
    public var settingsRowTitle: String { ReminderText.notificationSettings }
    public var settingsRowValue: String { ReminderText.settingsRowValue(service.settings, authorization: service.authorization) }
    /// Komunikat po nieczytelnym pliku albo brak.
    public var problemText: String? { service.loadProblem }

    public var sections: [ReminderDaySection] {
        let zone = service.zone
        let today = zone.day(of: service.now())
        var order: [CalendarDay] = []
        var rows: [CalendarDay: [ReminderListRow]] = [:]
        for reminder in service.reminders {
            let day = zone.day(of: reminder.startDate)
            if rows[day] == nil { order.append(day) }
            rows[day, default: []].append(row(for: reminder))
        }
        return order.map { ReminderDaySection(day: $0, header: DayLabels.label(for: $0, today: today), rows: rows[$0] ?? []) }
    }

    public var isEmpty: Bool { service.reminders.isEmpty }
    public var emptyText: String { ReminderText.emptyList }
    public var removeAllTitle: String { ReminderText.removeAll }
    public var removeAllQuestion: String { ReminderText.removeAllQuestion(count: service.reminders.count) }
    public var removeAllConfirmTitle: String { ReminderText.removeAllConfirm }
    public var cancelTitle: String { ReminderText.cancel }
    public var isChecking: Bool { service.isChecking }

    /// Identyfikatory wierszy w kolejności (do `FocusPlanner` w widoku).
    public var rowIDs: [UUID] { service.reminders.map(\.id) }

    /// Fokus po usunięciu wiersza: następny, a gdy usunięto ostatni — poprzedni; `nil` — wiersz
    /// „Ustawienia powiadomień”.
    public func focusAfterRemoving(_ id: UUID, from ids: [UUID]) -> UUID? {
        guard let index = ids.firstIndex(of: id) else { return nil }
        if index + 1 < ids.count { return ids[index + 1] }
        return index > 0 ? ids[index - 1] : nil
    }

    /// „Odśwież” i pociągnięcie w dół — sprawdzenie wszystkich; „Wymuś odświeżenie” z pominięciem cache.
    public func refresh(forceRefresh: Bool = false) async {
        await service.checkSchedules(forceRefresh: forceRefresh, userInitiated: true)
    }

    public func remove(_ id: UUID) async -> ReminderActionResult {
        await service.remove(id)
    }

    public func removeAll() async -> ReminderActionResult {
        await service.removeAll()
    }

    func row(for reminder: Reminder) -> ReminderListRow {
        let timing = ReminderText.rowTiming(reminder.timing(service.settings))
        let annotations = [reminder.check?.annotation].compactMap { $0 }
        return ReminderListRow(
            id: reminder.id,
            accessibilityLabel: VoiceOverLabels.reminderRow(reminder, timingText: timing, annotations: annotations),
            timeText: reminder.start.text,
            titleText: reminder.displayTitle,
            stationText: reminder.stationName,
            timingText: timing,
            annotations: annotations,
            options: [.remove, .change],
            detailsSource: reminder.detailsSource
        )
    }
}
