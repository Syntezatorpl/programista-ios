import Foundation
import Observation

// Krok 16a: modele ekranów przypomnień (`docs/ios/powiadomienia.md`, sekcje 4, 5 i 8).
// Widoki SwiftUI (krok 16b) tylko je rysują.

/// Jedna opcja przy programie albo na wierszu listy przypomnień — dane, nie mechanizm
/// (sekcja 4.2: mechanizm wybierze krok 16b po kroku 19).
public struct ReminderOption: Hashable, Sendable, Identifiable {
    public enum Kind: String, Hashable, Sendable {
        /// „Przypomnij 15 minut przed” — czas domyślny.
        case quickAdd
        /// „Wybierz czas przypomnienia…” — arkusz dla nowego przypomnienia.
        case chooseTime
        /// „Usuń przypomnienie”.
        case remove
        /// „Edytuj przypomnienie…” — arkusz z wartościami przypomnienia.
        case change
    }

    public let kind: Kind
    public let name: String

    public var id: Kind { kind }
    /// Opcja szybka (najczęstszy przypadek: dwa gesty).
    public var isQuick: Bool { kind == .quickAdd }
    /// Otwiera arkusz „Przypomnienie”.
    public var opensSheet: Bool { kind == .chooseTime || kind == .change }
    /// Rola `destructive` w menu kontekstowym (VoiceOver nie czyta roli — nazwa mówi wszystko).
    public var isDestructive: Bool { kind == .remove }

    public static func quickAdd(leadMinutes: Int) -> ReminderOption {
        ReminderOption(kind: .quickAdd, name: ReminderText.quickAction(leadMinutes: leadMinutes))
    }

    public static let chooseTime = ReminderOption(kind: .chooseTime, name: ReminderText.chooseTime)
    public static let remove = ReminderOption(kind: .remove, name: ReminderText.removeReminder)
    public static let change = ReminderOption(kind: .change, name: ReminderText.changeReminder)
}

/// Opcje wiersza programu (sekcje 4.2, 4.4 i 4.5). Te same opcje w tej samej kolejności
/// we wszystkich drogach; pusta lista — brak opcji (ani na pokrętle, ani w menu kontekstowym).
public struct ReminderRowOptions: Hashable, Sendable {
    /// W kolejności: bez przypomnienia — szybka, arkusz; z przypomnieniem — usuń, zmień.
    public let options: [ReminderOption]
    /// Przypomnienie programu, jeśli jest.
    public let reminderID: UUID?
    /// Powód braku opcji (do szczegółów programu).
    public let unavailability: ReminderUnavailability?

    public var hasReminder: Bool { reminderID != nil }
    /// „z przypomnieniem” — linia na ekranie i dopisek na końcu etykiety wiersza.
    public var stateText: String? { hasReminder ? ReminderText.rowState : nil }
    /// Opcja pod przesunięciem wiersza, jeśli krok 16b wybierze ten mechanizm: pierwsza.
    public var primaryOption: ReminderOption? { options.first }

    /// Program z przypomnieniem, który już się zaczął albo zaczyna za mniej niż minutę, ma tylko
    /// „Usuń przypomnienie” (zatrzymuje serię); bez przypomnienia — żadnych opcji.
    public static func make(candidate: ReminderCandidate, reminder: Reminder?, settings: ReminderSettings, now: Date) -> ReminderRowOptions {
        let unavailability = ReminderUnavailability.evaluate(candidate, now: now)
        if let reminder {
            return ReminderRowOptions(
                options: unavailability == nil ? [.remove, .change] : [.remove],
                reminderID: reminder.id, unavailability: unavailability
            )
        }
        guard unavailability == nil else {
            return ReminderRowOptions(options: [], reminderID: nil, unavailability: unavailability)
        }
        return ReminderRowOptions(
            options: [.quickAdd(leadMinutes: settings.defaultTiming.leadMinutes), .chooseTime],
            reminderID: nil, unavailability: nil
        )
    }
}

/// Sekcja „Przypomnienie” w szczegółach programu (sekcja 4.2): te same przyciski co na wierszu.
public struct ReminderDetailsState: Hashable, Sendable {
    public let heading: String
    /// „Bez przypomnienia.”, „15 minut przed emisją, o 19:15.”, „Przypomnienie niedostępne: …”.
    public let text: String
    public let options: [ReminderOption]
    public let reminderID: UUID?

    public static func make(
        candidate: ReminderCandidate, reminder: Reminder?, settings: ReminderSettings, now: Date, zone: PolishTimeZone
    ) -> ReminderDetailsState? {
        let row = ReminderRowOptions.make(candidate: candidate, reminder: reminder, settings: settings, now: now)
        if row.unavailability == .archive {
            return nil
        }
        let text: String
        if let reminder {
            text = Self.stateText(reminder: reminder, settings: settings, now: now, zone: zone)
        } else if let unavailability = row.unavailability {
            text = ReminderText.unavailable(unavailability) ?? ReminderText.detailsNone
        } else {
            text = ReminderText.detailsNone
        }
        return ReminderDetailsState(heading: ReminderText.detailsHeading, text: text, options: row.options, reminderID: reminder?.id)
    }

    /// „15 minut przed emisją, o 19:15, potem co 5 minut.” — godzina najbliższego powiadomienia.
    static func stateText(reminder: Reminder, settings: ReminderSettings, now: Date, zone: PolishTimeZone) -> String {
        let timing = reminder.timing(settings)
        let first = ReminderSeries.entries(start: reminder.startDate, timing: timing, now: now).first?.fireDate ?? reminder.startDate
        let fire = zone.local(first)
        let startDay = zone.day(of: reminder.startDate)
        return ReminderText.detailsState(timing, firstAt: fire.time, dayOffset: startDay.days(until: fire.day))
    }
}

/// Wybór odstępu: wartość i tekst („5 minut”).
public struct ReminderIntervalChoice: Hashable, Sendable, Identifiable {
    public let minutes: Int
    public let label: String

    public var id: Int { minutes }

    public static let all: [ReminderIntervalChoice] = ReminderScale.intervalMinutes.map {
        ReminderIntervalChoice(minutes: $0, label: ReminderText.intervalValue(minutes: $0))
    }
}

/// Arkusz „Przypomnienie” (sekcja 4.3): nowe przypomnienie albo zmiana istniejącego.
@MainActor
@Observable
public final class ReminderSheetModel {
    public enum Mode: Hashable, Sendable {
        case new(ReminderCandidate)
        case change(reminderID: UUID)
    }

    public let mode: Mode
    /// Indeks suwaka 0…12 (wartość spoza zakresu `leadMinutes` przycina).
    public var leadIndex: Int

    public var repeats: Bool
    public var intervalMinutes: Int

    private let service: RemindersService
    private let program: ReminderProgram
    private let stationName: String
    private let startDate: Date?
    private let broadcastDay: CalendarDay

    /// Nowe przypomnienie: wartości początkowe — czas domyślny.
    public init(candidate: ReminderCandidate, service: RemindersService) {
        self.mode = .new(candidate)
        self.service = service
        self.program = candidate.program
        self.stationName = candidate.stationName
        self.startDate = candidate.startDate
        self.broadcastDay = candidate.broadcastDay
        let settings = service.settings
        self.leadIndex = settings.leadIndex
        self.repeats = settings.repeats
        self.intervalMinutes = settings.intervalMinutes
    }

    /// Zmiana: wartości przypomnienia; `nil`, gdy przypomnienia już nie ma.
    public init?(reminderID: UUID, service: RemindersService) {
        guard let reminder = service.reminder(id: reminderID) else { return nil }
        self.mode = .change(reminderID: reminderID)
        self.service = service
        self.program = reminder.program
        self.stationName = reminder.stationName
        self.startDate = reminder.startDate
        self.broadcastDay = service.zone.day(of: reminder.startDate)
        let timing = reminder.timing(service.settings)
        self.leadIndex = ReminderScale.leadIndex(for: timing.leadMinutes)
        self.repeats = timing.intervalMinutes != nil
        self.intervalMinutes = timing.intervalMinutes ?? service.settings.intervalMinutes
    }

    public var title: String { ReminderText.sheetTitle }

    /// Nagłówek (jeden element z cechą nagłówka): „Wiadomości, TVP 1, dziś 19:30”.
    public var headerLabel: String {
        VoiceOverLabels.reminderProgramHeader(
            title: program.displayTitle, stationName: stationName, day: broadcastDay,
            start: program.start, today: service.zone.day(of: service.now())
        )
    }

    // Suwak (`Slider(value: $leadPosition, in: 0...maximumLeadPosition, step: 1)`).
    public var leadMinutes: Int { ReminderScale.leadMinutes(atIndex: leadIndex) }
    public var leadPosition: Double {
        get { Double(leadIndex) }
        set { leadIndex = min(max(0, Int(newValue.rounded())), ReminderScale.maximumLeadIndex) }
    }

    public var maximumLeadPosition: Double { Double(ReminderScale.maximumLeadIndex) }
    public var leadLabel: String { ReminderText.leadSliderLabel }
    /// Wartość czytana przez VoiceOver i pokazana pod suwakiem.
    public var leadValueText: String { ReminderText.leadValue(minutes: leadMinutes) }

    // Odstępy.
    public var repeatToggleTitle: String { ReminderText.repeatToggle }
    public var canRepeat: Bool { leadMinutes > 0 }
    /// Podpowiedź przy wyłączonym przełączniku (czas „w chwili rozpoczęcia”).
    public var repeatDisabledHint: String? { canRepeat ? nil : ReminderText.repeatDisabledHint }
    public var showsIntervalPicker: Bool { canRepeat && repeats }
    public var intervalTitle: String { ReminderText.intervalPicker }
    public var intervalChoices: [ReminderIntervalChoice] { ReminderIntervalChoice.all }
    public var intervalValueText: String { ReminderText.intervalValue(minutes: intervalMinutes) }

    public var timing: ReminderTiming {
        ReminderTiming(leadMinutes: leadMinutes, intervalMinutes: canRepeat && repeats ? intervalMinutes : nil)
    }

    /// Podsumowanie z godzinami, liczone na bieżąco: „Przypomnienia o 19:15, 19:20, 19:25 i 19:30.”.
    public var summaryText: String {
        guard let startDate else { return "" }
        let now = service.now()
        let zone = service.zone
        let entries = ReminderSeries.entries(start: startDate, timing: timing, now: now)
        let startDay = zone.day(of: startDate)
        let times = entries.map { entry -> (time: ClockTime, dayOffset: Int) in
            let local = zone.local(entry.fireDate)
            return (local.time, startDay.days(until: local.day))
        }
        guard !times.isEmpty else { return "" }
        return ReminderText.scheduleSummary(
            times: times,
            leadPassed: ReminderSeries.leadHasPassed(start: startDate, timing: timing, now: now),
            minutesToStart: RemindersService.minutes(from: now, to: startDate)
        )
    }

    /// „Ustaw przypomnienie” albo „Zapisz”.
    public var confirmTitle: String {
        if case .new = mode { return ReminderText.setReminder }
        return ReminderText.save
    }

    public var cancelTitle: String { ReminderText.cancel }
    /// Przy zmianie także „Usuń przypomnienie”.
    public var showsRemove: Bool {
        if case .change = mode { return true }
        return false
    }

    public var removeTitle: String { ReminderText.removeReminder }

    /// Zapis (arkusz zamyka się po wyniku `.done`; fokus wraca na wiersz programu).
    public func confirm() async -> ReminderActionResult {
        switch mode {
        case .new(let candidate):
            return await service.add(candidate, timing: timing)
        case .change(let id):
            return await service.change(id, timing: timing)
        }
    }

    public func remove() async -> ReminderActionResult {
        guard case .change(let id) = mode else { return ReminderActionResult(status: .notFound) }
        return await service.remove(id)
    }
}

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

/// Ekran „Przypomnienia” (sekcja 8): wiersz „Ustawienia powiadomień”, sekcje po dniach,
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
    /// Przycisk widoczny, gdy lista nie jest pusta.
    public var showsRemoveAll: Bool { !isEmpty }
    public var removeAllTitle: String { ReminderText.removeAll }
    public var removeAllQuestion: String { ReminderText.removeAllQuestion(count: service.reminders.count) }
    public var removeAllConfirmTitle: String { ReminderText.removeAllConfirm }
    public var cancelTitle: String { ReminderText.cancel }
    public var isChecking: Bool { service.isChecking }

    /// Identyfikatory wierszy w kolejności (do `FocusPlanner` w widoku).
    public var rowIDs: [UUID] { service.reminders.map(\.id) }

    /// Fokus po usunięciu wiersza: następny, a gdy usunięto ostatni — poprzedni; `nil` — wiersz
    /// „Ustawienia powiadomień” (sekcja 8).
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

    public func makeSheet(for id: UUID) -> ReminderSheetModel? {
        ReminderSheetModel(reminderID: id, service: service)
    }

    public func makeSettings() -> NotificationSettingsModel {
        NotificationSettingsModel(service: service)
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

/// Ekran „Ustawienia powiadomień” (sekcje 5 i 6.1).
@MainActor
@Observable
public final class NotificationSettingsModel {
    public enum StatusAction: Hashable, Sendable {
        /// „Zezwól na powiadomienia” (stan `notDetermined`).
        case requestAuthorization
        /// „Otwórz Ustawienia” (`UIApplication.openNotificationSettingsURLString`).
        case openSettings
    }

    private let service: RemindersService
    /// Pozycja suwaka w trakcie przesuwania; zapis (i przeliczenie) po puszczeniu — `commitLead()`.
    public var draftLeadIndex: Int

    public init(service: RemindersService) {
        self.service = service
        self.draftLeadIndex = service.settings.leadIndex
    }

    public var title: String { ReminderText.notificationSettings }
    public var consentHeading: String { ReminderText.consentHeading }
    public var timeHeading: String { ReminderText.timeHeading }
    public var repeatHeading: String { ReminderText.repeatHeading }

    public var statusText: String {
        switch service.authorization {
        case .authorized: return ReminderText.statusAuthorized
        case .notDetermined: return ReminderText.statusNotDetermined
        case .denied: return ReminderText.statusDenied
        }
    }

    public var statusAction: StatusAction? {
        switch service.authorization {
        case .authorized: return nil
        case .notDetermined: return .requestAuthorization
        case .denied: return .openSettings
        }
    }

    public var statusActionTitle: String? {
        switch statusAction {
        case .requestAuthorization?: return ReminderText.allowNotifications
        case .openSettings?: return ReminderText.openSettings
        case nil: return nil
        }
    }

    // Suwak.
    public var leadLabel: String { ReminderText.leadSliderLabel }
    public var leadPosition: Double {
        get { Double(draftLeadIndex) }
        set { draftLeadIndex = min(max(0, Int(newValue.rounded())), ReminderScale.maximumLeadIndex) }
    }

    public var maximumLeadPosition: Double { Double(ReminderScale.maximumLeadIndex) }
    public var draftLeadMinutes: Int { ReminderScale.leadMinutes(atIndex: draftLeadIndex) }
    public var leadValueText: String { ReminderText.leadValue(minutes: draftLeadMinutes) }
    public var leadFootnote: String { ReminderText.leadFootnote }

    // Odstępy.
    public var repeatToggleTitle: String { ReminderText.repeatToggle }
    public var repeats: Bool { service.settings.repeats }
    public var canRepeat: Bool { draftLeadMinutes > 0 }
    public var repeatDisabledHint: String? { canRepeat ? nil : ReminderText.repeatDisabledHint }
    public var showsIntervalPicker: Bool { canRepeat && repeats }
    public var intervalTitle: String { ReminderText.intervalPicker }
    public var intervalMinutes: Int { service.settings.intervalMinutes }
    public var intervalValueText: String { ReminderText.intervalValue(minutes: intervalMinutes) }
    public var intervalChoices: [ReminderIntervalChoice] { ReminderIntervalChoice.all }

    /// Podsumowanie słowne (sekcja 5.3) dla pozycji suwaka i odstępów.
    public var summaryText: String {
        ReminderText.timingSummary(ReminderTiming(leadMinutes: draftLeadMinutes, intervalMinutes: repeats ? intervalMinutes : nil))
    }

    /// Przy wejściu na ekran i powrocie aplikacji na pierwszy plan.
    public func refresh() async {
        draftLeadIndex = service.settings.leadIndex
        await service.refreshAuthorization()
    }

    public func requestAuthorization() async {
        await service.requestAuthorization()
    }

    /// Po puszczeniu suwaka: zapis i przeliczenie przypomnień z czasem domyślnym (bez ogłoszeń).
    public func commitLead() async {
        var settings = service.settings
        settings.leadMinutes = draftLeadMinutes
        await service.updateSettings(settings)
    }

    public func setRepeats(_ enabled: Bool) async {
        var settings = service.settings
        settings.repeats = enabled
        await service.updateSettings(settings)
    }

    public func setInterval(_ minutes: Int) async {
        var settings = service.settings
        settings.intervalMinutes = ReminderScale.normalizedInterval(minutes)
        await service.updateSettings(settings)
    }
}
