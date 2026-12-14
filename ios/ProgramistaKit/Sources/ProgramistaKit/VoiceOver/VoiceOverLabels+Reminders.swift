import Foundation

/// Etykiety VoiceOver przypomnień (`docs/ios/powiadomienia.md`). Stan przypomnienia dopisuje
/// się do etykiet wierszy (`programRow`, `searchResultRow`, `nowTvRow`) przez `withReminderState`.
extension VoiceOverLabels {
    /// Dopisek stanu na końcu etykiety, po udogodnieniach: „19:30, Wiadomości, magazyn
    /// informacyjny, audiodeskrypcja, z przypomnieniem”. Wiersz pozostaje jednym elementem.
    public static func withReminderState(_ label: String, hasReminder: Bool) -> String {
        hasReminder ? "\(label), \(ReminderText.rowState)" : label
    }

    /// Wiersz listy przypomnień: „19:30, Wiadomości, TVP 1, 15 minut przed, potem co 5 minut”,
    /// z adnotacjami na końcu („godzina zmieniona z 19:25”, „nie ma w aktualnej ramówce”…).
    /// Czas przypomnienia nie trafia do etykiet wierszy programów (zwięzłość w brajlu) — jest
    /// tylko tu i w szczegółach.
    public static func reminderRow(_ reminder: Reminder, timingText: String, annotations: [String]) -> String {
        ([reminder.start.text, reminder.displayTitle, reminder.stationName, timingText] + annotations).joined(separator: ", ")
    }

    /// Nagłówek arkusza „Przypomnienie” (jeden element z cechą nagłówka):
    /// „Wiadomości, TVP 1, dziś 19:30”, „Wiadomości, TVP 1, jutro 19:30”,
    /// dalej „Wiadomości, TVP 1, czwartek, 10 grudnia, 19:30”.
    public static func reminderProgramHeader(
        title: String, stationName: String, day: CalendarDay, start: ClockTime?, today: CalendarDay
    ) -> String {
        var parts = [title, stationName]
        let time = start?.text
        switch today.days(until: day) {
        case 0:
            parts.append(["dziś", time].compactMap { $0 }.joined(separator: " "))
        case 1:
            parts.append(["jutro", time].compactMap { $0 }.joined(separator: " "))
        default:
            parts.append(DayLabels.inlineLabel(for: day, today: today))
            if let time { parts.append(time) }
        }
        return parts.joined(separator: ", ")
    }
}
