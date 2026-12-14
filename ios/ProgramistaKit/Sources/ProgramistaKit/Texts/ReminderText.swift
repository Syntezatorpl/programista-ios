import Foundation

/// Krok 16a: teksty przypomnień o emisji (`docs/ios/powiadomienia.md`, sekcja 10).
/// Wszystkie są nowe — wersja desktop nie ma przypomnień ani powiadomień. Wzorce przejęte
/// z oryginału: para „Dodaj…”/„Usuń…” i komunikat „<czynność>: <nazwa>” (ulubione),
/// „rozpocznie się” z okna „Teraz w TV”. Zasady: po polsku, bez emoji, do 160 znaków
/// (brajl), liczebnik „1” słowem („minutę”, „godzinę”, „dzień”), żeby syntezator nie
/// odmieniał cyfry.
public enum ReminderText {
    // MARK: odmiana czasu

    /// Czas w bierniku — po „za”, „co” i przed „przed”: „minutę”, „2 minuty”, „5 minut”,
    /// „22 minuty”, „godzinę”, „godzinę i 5 minut”, „półtorej godziny”, „2 godziny”,
    /// „6 godzin”, „dzień”, „dzień i 2 godziny”. Zero daje pusty tekst.
    public static func duration(minutes: Int) -> String {
        let total = max(0, minutes)
        if total == 90 {
            return "półtorej godziny"
        }
        let days = total / 1440
        let hours = (total % 1440) / 60
        let rest = total % 60
        var parts: [String] = []
        if days > 0 {
            parts.append(days == 1 ? "dzień" : "\(days) dni")
        }
        if hours > 0 {
            parts.append(hours == 1 ? "godzinę" : PolishPlural.accusative(hours, .hour))
        }
        if rest > 0 {
            parts.append(rest == 1 ? "minutę" : PolishPlural.accusative(rest, .minute))
        }
        return listJoined(parts)
    }

    /// „za minutę”, „za 2 minuty”, „za godzinę i 5 minut”, „za półtorej godziny”, „za dzień”.
    public static func inDuration(minutes: Int) -> String {
        "za " + duration(minutes: minutes)
    }

    /// „co minutę”, „co 5 minut”, „co godzinę”.
    public static func everyDuration(minutes: Int) -> String {
        "co " + duration(minutes: minutes)
    }

    /// Miejscownik okresu na końcu serii (podsumowanie 5.3): „w ostatnich 40 minutach”,
    /// „w ostatnich 80 minutach”, „w ostatnich 2 godzinach”. Pełne godziny od dwóch wzwyż
    /// w godzinach, reszta w minutach (prościej dla ucha niż „godzinie i 20 minutach”).
    public static func lastPeriod(minutes: Int) -> String {
        if minutes >= 120, minutes % 60 == 0 {
            return "w ostatnich \(minutes / 60) godzinach"
        }
        if minutes == 1 {
            return "w ostatniej minucie"
        }
        return "w ostatnich \(minutes) minutach"
    }

    /// Lista po polsku: „a”, „a i b”, „a, b i c”.
    public static func listJoined(_ parts: [String]) -> String {
        guard let last = parts.last else { return "" }
        if parts.count == 1 {
            return last
        }
        return parts.dropLast().joined(separator: ", ") + " i " + last
    }

    // MARK: czynności przy programie (sekcje 4.2 i 10.1)

    /// Szybka opcja z bieżącym czasem domyślnym: „Przypomnij 15 minut przed”,
    /// „Przypomnij minutę przed”, „Przypomnij półtorej godziny przed”, „Przypomnij dzień przed”;
    /// przy czasie zero „Przypomnij w chwili rozpoczęcia”.
    public static func quickAction(leadMinutes: Int) -> String {
        leadMinutes <= 0 ? "Przypomnij w chwili rozpoczęcia" : "Przypomnij \(duration(minutes: leadMinutes)) przed"
    }

    public static let chooseTime = "Wybierz czas przypomnienia…"
    public static let removeReminder = "Usuń przypomnienie"
    /// Decyzja właściciela 6 (2026-12-10): „edytuj przypomnienie…” — jako pozycja menu wielką literą.
    public static let changeReminder = "Edytuj przypomnienie…"
    /// Stan w wierszu (na ekranie i na końcu etykiety VoiceOver).
    public static let rowState = "z przypomnieniem"

    // MARK: suwak i odstępy (sekcje 5.2 i 5.3)

    public static let leadSliderLabel = "Przypomnij przed emisją"

    /// Wartość suwaka czytana jako czas: „15 minut przed emisją”, „minutę przed emisją”,
    /// „godzinę przed emisją”, „półtorej godziny przed emisją”, „dzień przed emisją”,
    /// „w chwili rozpoczęcia”.
    public static func leadValue(minutes: Int) -> String {
        minutes <= 0 ? "w chwili rozpoczęcia" : "\(duration(minutes: minutes)) przed emisją"
    }

    public static let leadFootnote = "Zmiana dotyczy też ustawionych przypomnień, którym nie wybrano innego czasu."
    public static let repeatToggle = "Przypominaj w odstępach co"
    public static let intervalPicker = "Odstęp"
    /// Wartość wyboru odstępu: „minutę”, „5 minut”, „godzinę”.
    public static func intervalValue(minutes: Int) -> String {
        duration(minutes: minutes)
    }

    public static let repeatDisabledHint = "Odstępy działają, gdy przypomnienie jest przed emisją."

    /// Podsumowanie słowne ustawień (sekcja 5.3), liczone ze skali i serii:
    /// - „Jedno przypomnienie 15 minut przed emisją.”
    /// - „Pierwsze przypomnienie 15 minut przed emisją, potem co 5 minut, razem 4. Ostatnie w chwili rozpoczęcia.”
    /// - „Pierwsze przypomnienie dzień przed emisją, potem co 5 minut w ostatnich 40 minutach, razem 10. Ostatnie w chwili rozpoczęcia.”
    public static func timingSummary(_ timing: ReminderTiming) -> String {
        let offsets = ReminderSeries.offsets(timing)
        guard offsets.count > 1, let interval = timing.intervalMinutes, let last = offsets.last else {
            if timing.leadMinutes <= 0 {
                return "Jedno przypomnienie w chwili rozpoczęcia."
            }
            return "Jedno przypomnienie \(duration(minutes: timing.leadMinutes)) przed emisją."
        }
        var text = "Pierwsze przypomnienie \(leadValue(minutes: timing.leadMinutes)), potem \(everyDuration(minutes: interval))"
        if offsets[1] != timing.leadMinutes - interval {
            // Limit 10: pierwsze i 9 ostatnich — okres, w którym przychodzą kolejne.
            text += " \(lastPeriod(minutes: offsets[1]))"
        }
        text += ", razem \(offsets.count). "
        text += last == 0 ? "Ostatnie w chwili rozpoczęcia." : "Ostatnie \(duration(minutes: last)) przed emisją."
        return text
    }

    // MARK: szczegóły programu (sekcja 10.1)

    public static let detailsHeading = "Przypomnienie"
    public static let detailsNone = "Bez przypomnienia."

    /// „15 minut przed emisją, o 19:15.”, „15 minut przed emisją, o 19:15, potem co 5 minut.”,
    /// „W chwili rozpoczęcia, o 19:30.”; przy powiadomieniu poprzedniego dnia
    /// „dzień przed emisją, o 19:30 poprzedniego dnia.”.
    public static func detailsState(_ timing: ReminderTiming, firstAt: ClockTime, dayOffset: Int = 0) -> String {
        var text = PolishNames.uppercasingFirst(leadValue(minutes: timing.leadMinutes))
        text += ", o " + clockTime(firstAt, dayOffset: dayOffset)
        if let interval = timing.intervalMinutes, ReminderSeries.offsets(timing).count > 1 {
            text += ", potem " + everyDuration(minutes: interval)
        }
        return text + "."
    }

    /// Powód braku opcji (sekcja 4.5): „Przypomnienie niedostępne: brak godziny emisji.” i podobne.
    public static func unavailable(_ reason: ReminderUnavailability) -> String? {
        switch reason {
        case .noStartTime: return "Przypomnienie niedostępne: brak godziny emisji."
        case .onAir: return "Przypomnienie niedostępne: program jest emitowany teraz."
        case .ended: return "Przypomnienie niedostępne: emisja już minęła."
        case .startingSoon: return "Przypomnienie niedostępne: program rozpocznie się za chwilę."
        case .archive: return nil
        }
    }

    // MARK: arkusz „Przypomnienie” (sekcja 4.3)

    public static let sheetTitle = "Przypomnienie"
    public static let setReminder = "Ustaw przypomnienie"
    public static let save = "Zapisz"
    public static let cancel = "Anuluj"

    /// Godzina z ewentualnym dopiskiem dnia: „19:30”, „19:30 poprzedniego dnia”.
    public static func clockTime(_ time: ClockTime, dayOffset: Int) -> String {
        switch dayOffset {
        case 0: return time.text
        case -1: return "\(time.text) poprzedniego dnia"
        case 1: return "\(time.text) następnego dnia"
        default: return dayOffset < 0 ? "\(time.text), \(-dayOffset) dni wcześniej" : "\(time.text), \(dayOffset) dni później"
        }
    }

    /// Podsumowanie w arkuszu z godzinami zegarowymi: „Przypomnienia o 19:15, 19:20, 19:25 i 19:30.”,
    /// „Przypomnienie o 19:15.”; gdy czas z suwaka już minął — „Program rozpocznie się za 7 minut.
    /// Pierwsze przypomnienie o 19:30.”.
    public static func scheduleSummary(times: [(time: ClockTime, dayOffset: Int)], leadPassed: Bool, minutesToStart: Int) -> String {
        let texts = times.map { clockTime($0.time, dayOffset: $0.dayOffset) }
        let list = listJoined(texts)
        if leadPassed {
            let prefix = "Program rozpocznie się \(inDuration(minutes: max(1, minutesToStart)))."
            if texts.count == 1 {
                return "\(prefix) Pierwsze przypomnienie o \(list)."
            }
            return "\(prefix) Przypomnienia o \(list)."
        }
        return texts.count == 1 ? "Przypomnienie o \(list)." : "Przypomnienia o \(list)."
    }

    // MARK: ekran „Przypomnienia” (sekcja 8)

    public static let remindersTitle = "Przypomnienia"
    public static let notificationSettings = "Ustawienia powiadomień"
    public static let removeAll = "Usuń wszystkie przypomnienia"
    public static func removeAllQuestion(count: Int) -> String {
        "Usunąć wszystkie przypomnienia (\(count))?"
    }

    public static let removeAllConfirm = "Usuń wszystkie"
    public static let emptyList =
        "Nie ustawiono żadnych przypomnień. Przypomnienie ustawisz z czynności programu albo w jego szczegółach."

    /// Wartość wiersza „Ustawienia powiadomień”: „15 minut przed emisją”,
    /// „15 minut przed emisją, co 5 minut”, przy braku zgody „powiadomienia wyłączone”.
    public static func settingsRowValue(_ settings: ReminderSettings, authorization: NotificationAuthorization) -> String {
        if authorization == .denied {
            return "powiadomienia wyłączone"
        }
        let timing = settings.defaultTiming
        var text = leadValue(minutes: timing.leadMinutes)
        if let interval = timing.intervalMinutes {
            text += ", " + everyDuration(minutes: interval)
        }
        return text
    }

    /// Czas przypomnienia w wierszu listy: „15 minut przed”, „15 minut przed, potem co 5 minut”,
    /// „w chwili rozpoczęcia”.
    public static func rowTiming(_ timing: ReminderTiming) -> String {
        var text = timing.leadMinutes <= 0 ? "w chwili rozpoczęcia" : "\(duration(minutes: timing.leadMinutes)) przed"
        if let interval = timing.intervalMinutes, ReminderSeries.offsets(timing).count > 1 {
            text += ", potem " + everyDuration(minutes: interval)
        }
        return text
    }

    // Adnotacje uzgodnienia z ramówką (sekcja 6.6).
    public static func annotationTimeChanged(from time: ClockTime) -> String {
        "godzina zmieniona z \(time.text)"
    }

    public static func annotationOtherTitle(_ title: String) -> String {
        "w ramówce jest teraz: \(title)"
    }

    public static let annotationMissing = "nie ma w aktualnej ramówce"
    public static let annotationUnverified = "nie sprawdzono w ramówce"

    // MARK: ekran „Ustawienia powiadomień” (sekcje 5 i 6.1)

    public static let consentHeading = "Zgoda"
    public static let timeHeading = "Czas przypomnienia"
    public static let repeatHeading = "Powtórzenia"
    public static let statusAuthorized = "Powiadomienia: włączone"
    public static let statusNotDetermined = "Powiadomienia: brak zgody"
    public static let statusDenied = "Powiadomienia: wyłączone w Ustawieniach. Przypomnienia nie będą się pojawiać."
    public static let allowNotifications = "Zezwól na powiadomienia"
    public static let openSettings = "Otwórz Ustawienia"

    // MARK: okno po odmowie (sekcja 6.1)

    public static let deniedAlertTitle = "Powiadomienia są wyłączone"
    public static let deniedAlertMessage =
        "Przypomnienie zapisano, ale pojawi się dopiero po włączeniu powiadomień dla Programisty w Ustawieniach."
    public static let notNow = "Nie teraz"

    // MARK: błędy (sekcja 10.1)

    public static let saveFailed = "Nie udało się zapisać przypomnienia."
    public static let scheduleFailed = "Nie udało się zaplanować powiadomienia."
    public static let fileUnreadable = "Nie udało się odczytać zapisanych przypomnień. Zachowano kopię pliku."
    public static let alreadyRemoved = "To przypomnienie zostało już usunięte."

    // MARK: powiadomienia (sekcja 10.2)

    /// Treść: „TVP 1, 19:30, rozpocznie się za 15 minut.”, „TVP 1, 19:30, rozpoczyna się teraz.”,
    /// w innej strefie „TVP 1, 19:30 czasu polskiego, rozpocznie się za 15 minut.”.
    public static func notificationBody(station: String, start: ClockTime, minutesBefore: Int, foreignZone: Bool) -> String {
        let time = foreignZone ? "\(start.text) czasu polskiego" : start.text
        if minutesBefore <= 0 {
            return "\(station), \(time), rozpoczyna się teraz."
        }
        return "\(station), \(time), rozpocznie się \(inDuration(minutes: minutesBefore))."
    }

    public static let stopAction = "Nie przypominaj więcej"
    public static let hiddenPreviewPlaceholder = "Przypomnienie o programie"
    public static let guardianTitle = "Przypomnienia"
    public static let guardianBody = "Otwórz Programistę, aby zaplanować kolejne przypomnienia."

    // MARK: ogłoszenia VoiceOver (sekcje 4.6, 6.6, 8 i 10.3)

    /// „Ustawiono przypomnienie: Wiadomości, 15 minut przed.”,
    /// „Ustawiono przypomnienie: Wiadomości, 15 minut przed, potem co 5 minut.”.
    public static func added(_ title: String, timing: ReminderTiming) -> String {
        "Ustawiono przypomnienie: \(title), \(rowTiming(timing))."
    }

    /// Czas z suwaka już minął: „Ustawiono przypomnienie: Wiadomości. Program rozpocznie się za 7 minut.”.
    public static func addedLate(_ title: String, minutesToStart: Int) -> String {
        "Ustawiono przypomnienie: \(title). Program rozpocznie się \(inDuration(minutes: max(1, minutesToStart)))."
    }

    /// „Ustawiono przypomnienie: Wiadomości. Powiadomienia są wyłączone w Ustawieniach.”.
    public static func addedNotificationsOff(_ title: String) -> String {
        "Ustawiono przypomnienie: \(title). Powiadomienia są wyłączone w Ustawieniach."
    }

    /// Po „Zapisz” w arkuszu edycji: „Edytowano przypomnienie: Wiadomości, 30 minut przed.”
    /// (to samo słowo co opcja „Edytuj przypomnienie…”).
    public static func changed(_ title: String, timing: ReminderTiming) -> String {
        "Edytowano przypomnienie: \(title), \(rowTiming(timing))."
    }

    /// „Usunięto przypomnienie: Wiadomości.”.
    public static func removed(_ title: String) -> String {
        "Usunięto przypomnienie: \(title)."
    }

    /// „Usunięto przypomnienia: 5.”.
    public static func removedMany(_ count: Int) -> String {
        "Usunięto przypomnienia: \(count)."
    }

    public static let checking = "Sprawdzanie przypomnień…"

    /// „Sprawdzono przypomnienia: 5.”.
    public static func checked(_ count: Int) -> String {
        "Sprawdzono przypomnienia: \(count)."
    }

    /// „Zmieniono godzinę przypomnienia: Wiadomości, teraz 19:35.”.
    public static func timeChanged(_ title: String, now time: ClockTime) -> String {
        "Zmieniono godzinę przypomnienia: \(title), teraz \(time.text)."
    }

    /// „Zmieniono godziny przypomnień: 3.”.
    public static func timesChanged(_ count: Int) -> String {
        "Zmieniono godziny przypomnień: \(count)."
    }

    // MARK: sprawdzanie w tle (ekran „Ustawienia powiadomień”)

    /// Nagłówek sekcji na ekranie „Ustawienia powiadomień”.
    public static let backgroundHeading = "Sprawdzanie w tle"
    public static let backgroundNever = "Ramówka przypomnień nie była jeszcze sprawdzana w tle."
    public static let backgroundUnavailable =
        "Odświeżanie w tle jest wyłączone w Ustawieniach. Ramówka jest sprawdzana tylko przy otwartej aplikacji."

    /// „Ostatnie sprawdzanie w tle: dziś, środa, 9 grudnia, 14:05. Sprawdzone przypomnienia: 3.”
    /// z dopiskami o zmianach godzin, nieudanych zapytaniach i przerwaniu przez system.
    public static func backgroundLastRun(when: String, checked: Int, changed: Int, failedQueries: Int, interrupted: Bool) -> String {
        var text = "Ostatnie sprawdzanie w tle: \(when). Sprawdzone przypomnienia: \(checked)."
        if changed > 0 {
            text += " Zmienione godziny: \(changed)."
        }
        if failedQueries > 0 {
            text += " Nieudane zapytania: \(failedQueries)."
        }
        if interrupted {
            text += " Przerwane przez system."
        }
        return text
    }
}
