import Foundation

/// Jedna opcja przy programie albo na wierszu listy przypomnień — dane; mechanizm (czynności
/// VoiceOver, menu kontekstowe, przesunięcie) wybiera aplikacja.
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

/// Opcje wiersza programu. Te same opcje w tej samej kolejności we wszystkich drogach; pusta
/// lista — brak opcji (ani na pokrętle, ani w menu kontekstowym).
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

/// Sekcja „Przypomnienie” w szczegółach programu: te same przyciski co na wierszu.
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
