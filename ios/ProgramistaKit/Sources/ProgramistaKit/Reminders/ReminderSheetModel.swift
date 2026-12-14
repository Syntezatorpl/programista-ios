import Foundation
import Observation

/// Suwak czasu przypomnienia i odstępy — człony wspólne dla arkusza „Przypomnienie”
/// i ekranu „Ustawienia powiadomień”. Podsumowania (`summaryText`) różnią się celowo: arkusz
/// podaje godziny powiadomień, ustawienia — sam opis czasu.
@MainActor
public protocol ReminderTimingForm: AnyObject {
    /// Pozycja suwaka 0…12 w trakcie ustawiania (`ReminderScale`).
    var draftLeadIndex: Int { get set }
    var repeats: Bool { get }
    var intervalMinutes: Int { get }
}

extension ReminderTimingForm {
    /// Suwak: `Slider(value: $leadPosition, in: 0...maximumLeadPosition, step: 1)`; wartość
    /// spoza zakresu jest przycinana.
    public var leadPosition: Double {
        get { Double(draftLeadIndex) }
        set { draftLeadIndex = min(max(0, Int(newValue.rounded())), ReminderScale.maximumLeadIndex) }
    }

    public var maximumLeadPosition: Double { Double(ReminderScale.maximumLeadIndex) }
    public var draftLeadMinutes: Int { ReminderScale.leadMinutes(atIndex: draftLeadIndex) }
    public var leadLabel: String { ReminderText.leadSliderLabel }
    /// Wartość czytana przez VoiceOver i pokazana pod suwakiem.
    public var leadValueText: String { ReminderText.leadValue(minutes: draftLeadMinutes) }

    public var repeatToggleTitle: String { ReminderText.repeatToggle }
    public var canRepeat: Bool { draftLeadMinutes > 0 }
    /// Podpowiedź przy wyłączonym przełączniku (czas „w chwili rozpoczęcia”).
    public var repeatDisabledHint: String? { canRepeat ? nil : ReminderText.repeatDisabledHint }
    public var showsIntervalPicker: Bool { canRepeat && repeats }
    public var intervalTitle: String { ReminderText.intervalPicker }
    public var intervalChoices: [ReminderIntervalChoice] { ReminderIntervalChoice.all }
    public var intervalValueText: String { ReminderText.intervalValue(minutes: intervalMinutes) }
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

/// Arkusz „Przypomnienie”: nowe przypomnienie albo zmiana istniejącego.
@MainActor
@Observable
public final class ReminderSheetModel: ReminderTimingForm {
    public enum Mode: Hashable, Sendable {
        case new(ReminderCandidate)
        case change(reminderID: UUID)
    }

    public let mode: Mode
    public var draftLeadIndex: Int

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
        self.draftLeadIndex = settings.leadIndex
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
        self.draftLeadIndex = ReminderScale.leadIndex(for: timing.leadMinutes)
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

    public var timing: ReminderTiming {
        ReminderTiming(leadMinutes: draftLeadMinutes, intervalMinutes: canRepeat && repeats ? intervalMinutes : nil)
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
