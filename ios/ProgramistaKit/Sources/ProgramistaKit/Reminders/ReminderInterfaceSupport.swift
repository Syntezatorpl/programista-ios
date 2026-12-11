import Foundation

// Krok 16b: dodatki pakietu dla interfejsu przypomnień (`docs/ios/powiadomienia.md`, 9.2).
// Wszystko sprawdzalne na Linuksie: kandydat z zapisanego przypomnienia (szczegóły otwierane
// z listy przypomnień i z powiadomienia), ustawienia testów interfejsu (centrum powiadomień
// atrapy, stała chwila „teraz”) i stan sprawdzania ramówki w tle na ekranie „Ustawienia
// powiadomień” (właściciel ma zobaczyć na telefonie, czy zadanie w tle w ogóle biegło).

extension ReminderCandidates {
    /// Kandydat odpowiadający zapisanemu przypomnieniu: szczegóły programu otwierane z listy
    /// przypomnień albo z powiadomienia mają sekcję „Przypomnienie” z tymi samymi przyciskami
    /// co szczegóły otwierane z ramówki („Usuń przypomnienie”, „Edytuj przypomnienie…”).
    public static func forReminder(_ reminder: Reminder, zone: PolishTimeZone = .standard) -> ReminderCandidate {
        let broadcastDay = zone.day(of: reminder.startDate)
        let end = endDate(
            start: reminder.startDate, day: broadcastDay, startTime: reminder.start, end: reminder.program.end, zone: zone
        )
        return ReminderCandidate(
            program: reminder.program, source: reminder.source, stationKey: reminder.stationKey,
            stationName: reminder.stationName, day: reminder.day, broadcastDay: broadcastDay,
            startDate: reminder.startDate, endDate: end, isVerified: true
        )
    }
}

/// Centrum powiadomień w testach interfejsu (zmienna `PROGRAMISTA_UI_POWIADOMIENIA`, tylko
/// konfiguracja Debug): atrapa w pamięci (`InMemoryNotificationScheduler`) z danym stanem zgody
/// i odpowiedzią na prośbę o nią albo prawdziwe centrum systemu (jeden test z oknem zgody).
public enum UITestNotificationsMode: String, Hashable, Sendable, CaseIterable {
    /// Zgoda już udzielona.
    case authorized = "zgoda"
    /// Powiadomienia wyłączone w Ustawieniach.
    case denied = "odmowa"
    /// Nie zapytano; prośba daje zgodę (domyślnie w atrapie).
    case notDetermined = "brak-decyzji"
    /// Nie zapytano; prośba daje odmowę (okno „Powiadomienia są wyłączone”).
    case notDeterminedThenDenied = "brak-decyzji-odmowa"
    /// Prawdziwe centrum powiadomień systemu (okno zgody SpringBoard).
    case system = "system"

    /// Stan zgody na starcie atrapy; `nil` — centrum systemu.
    public var authorization: NotificationAuthorization? {
        switch self {
        case .authorized: return .authorized
        case .denied: return .denied
        case .notDetermined, .notDeterminedThenDenied: return .notDetermined
        case .system: return nil
        }
    }

    /// Odpowiedź „użytkownika” atrapy na prośbę o zgodę.
    public var answer: NotificationAuthorization {
        self == .notDeterminedThenDenied ? .denied : .authorized
    }
}

/// Ustawienia przypomnień aplikacji uruchomionej przez test interfejsu.
///
/// - `PROGRAMISTA_UI_POWIADOMIENIA` — centrum powiadomień (`UITestNotificationsMode`);
///   domyślnie `brak-decyzji`.
/// - `PROGRAMISTA_UI_TERAZ` — chwila „teraz” usługi przypomnień (ISO 8601 z przesunięciem,
///   np. `2026-12-08T19:00:00+01:00`); domyślnie `defaultNow(today:)`.
public struct UITestReminderOptions: Hashable, Sendable {
    public static let notificationsKey = "PROGRAMISTA_UI_POWIADOMIENIA"
    public static let nowKey = "PROGRAMISTA_UI_TERAZ"

    public var notifications: UITestNotificationsMode
    /// Chwila z zmiennej; `nil` — domyślna dla dnia „dziś” przykładów.
    public var now: Date?

    public init(environment: [String: String]) {
        notifications = environment[Self.notificationsKey].flatMap(UITestNotificationsMode.init(rawValue:)) ?? .notDetermined
        now = environment[Self.nowKey].flatMap(ReminderDateFormat.date(from:))
    }

    /// Domyślna chwila „teraz” atrapy: 19:00 czasu polskiego dnia „dziś” przykładów
    /// (2026-12-08). W przykładach mostu „Kawa czy herbata?” (06:00–19:30) jest wtedy
    /// emitowana, „Wiadomości” (19:30) i „Pogoda” (20:05) są przed emisją, a ramówka radia
    /// (06:00, 09:00) i sekcja „Teraz” w „Teraz w TV” — bez opcji przypomnienia.
    public static func defaultNow(today: CalendarDay, zone: PolishTimeZone = .standard) -> Date {
        zone.date(day: today, time: ClockTime(hour: 19, minute: 0)!)
    }

    /// Chwila „teraz” usługi w atrapie.
    public func resolvedNow(today: CalendarDay, zone: PolishTimeZone = .standard) -> Date {
        now ?? Self.defaultNow(today: today, zone: zone)
    }
}

// MARK: stan sprawdzania ramówki w tle (ekran „Ustawienia powiadomień”)

extension ReminderText {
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

extension RemindersService {
    /// Stan sprawdzania ramówki w tle do pokazania na ekranie „Ustawienia powiadomień”:
    /// ostatnie uruchomienie (z pliku przypomnień) albo „jeszcze nie”, a gdy system nie pozwala
    /// na odświeżanie w tle (`backgroundRefreshStatus` inne niż „dostępne”) — najpierw to.
    public func backgroundStatusText(refreshAvailable: Bool) -> String {
        var parts: [String] = []
        if !refreshAvailable {
            parts.append(ReminderText.backgroundUnavailable)
        }
        if let moment = backgroundState.lastFinished ?? backgroundState.lastStarted {
            let local = zone.local(moment)
            let when = "\(DayLabels.inlineLabel(for: local.day, today: zone.day(of: now()))), \(local.time.text)"
            parts.append(ReminderText.backgroundLastRun(
                when: when, checked: backgroundState.checked, changed: backgroundState.changed,
                failedQueries: backgroundState.failedQueries, interrupted: backgroundState.interrupted
            ))
        } else if refreshAvailable {
            parts.append(ReminderText.backgroundNever)
        }
        return parts.joined(separator: " ")
    }

    /// Kandydaci z listy w strefie usługi (atrapa i testy mogą mieć inną niż systemowa).
    public func candidates(
        for items: [ScheduleItem], source: ProgramListModel.Source, showsLiveOnly: Bool
    ) -> [ReminderCandidate] {
        ReminderCandidates.forList(items, source: source, showsLiveOnly: showsLiveOnly, zone: zone)
    }

    /// Kandydat z „Teraz w TV” w chwili „teraz” usługi (atrapa: stała chwila).
    public func candidate(forNowTv item: NowTvItem) -> ReminderCandidate {
        ReminderCandidates.forNowTv(item, now: now(), zone: zone)
    }

    /// Kandydat zapisanego przypomnienia (szczegóły z listy przypomnień i z powiadomienia).
    public func candidate(for reminder: Reminder) -> ReminderCandidate {
        ReminderCandidates.forReminder(reminder, zone: zone)
    }
}

extension RemindersService {
    /// Centrum powiadomień usługi — kanał testów interfejsu odczytuje plan atrapy
    /// (`InMemoryNotificationScheduler.pendingSorted`) albo oczekujące żądania systemu.
    public var notificationScheduler: any NotificationScheduling { scheduler }
}

// MARK: przykładowe przypomnienia atrapy (testy interfejsu)

extension UITestReminderOptions {
    /// `PROGRAMISTA_UI_PRZYPOMNIENIA=przyklad` — plik przypomnień atrapy z trzema przykładami
    /// (ekran „Przypomnienia”, trasa z powiadomienia, zrzuty przy AX5) zapisany przed startem
    /// usługi, czyli bez ogłoszeń: wzorce transkryptów nie zależą od kolejności ogłoszeń.
    public static let sampleKey = "PROGRAMISTA_UI_PRZYPOMNIENIA"
    public static let sampleValue = "przyklad"

    public static func seedsSample(_ environment: [String: String]) -> Bool {
        environment[sampleKey] == sampleValue
    }

    /// Przykłady z ramówki TVP 1 atrapy (`get_schedule--tv.json`) przy chwili „teraz” 19:00:
    /// - dziś 19:30 „Wiadomości” — czas domyślny, zgodne z ramówką;
    /// - dziś 20:05 „Pogoda” — 30 minut przed, co 10 minut, godzina zmieniona z 20:00;
    /// - jutro 06:00 „Kawa czy herbata?” — czas domyślny, nie ma w aktualnej ramówce.
    /// Wszystkie sprawdzone „teraz”, więc automatyczne sprawdzenie przy starcie ich nie dotyka
    /// (wzorce transkryptów nie zależą od tego, czy zdążyło się skończyć).
    public static func sampleFile(today: CalendarDay, now: Date, zone: PolishTimeZone = .standard) -> ReminderFile {
        let station = Station(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1")
        func item(_ day: CalendarDay, _ start: String, _ end: String?, _ title: String, _ ref: String, _ summary: String?) -> ScheduleItem {
            ScheduleItem(
                providerId: "teleman", source: station, day: day,
                start: ClockTime(text: start), end: end.flatMap(ClockTime.init(text:)), title: title,
                subtitle: "magazyn informacyjny", detailsRef: ref, detailsSummary: summary
            )
        }
        let tomorrow = today.adding(days: 1)
        let todayItems = [
            item(today, "06:00", "19:30", "Kawa czy herbata?", "/tv/Kawa-Czy-Herbata-3001", "Program poranny."),
            item(today, "19:30", "20:05", "Wiadomości", "/tv/Wiadomosci-1001", nil),
            item(today, "20:05", nil, "Pogoda", "/tv/Pogoda-3002", "Prognoza pogody."),
        ]
        let tomorrowItems = [item(tomorrow, "06:00", "19:30", "Kawa czy herbata?", "/tv/Kawa-Czy-Herbata-3001", "Program poranny.")]
        let todayCandidates = ReminderCandidates.forList(todayItems, source: .schedule(kind: .tv, station: station, day: today), zone: zone)
        let tomorrowCandidates = ReminderCandidates.forList(tomorrowItems, source: .schedule(kind: .tv, station: station, day: tomorrow), zone: zone)

        func reminder(_ candidate: ReminderCandidate, number: Int, timing: ReminderTiming?, check: ReminderCheck?) -> Reminder {
            Reminder(
                id: UUID(uuidString: "00000000-0000-4000-8000-00000000000\(number)")!,
                created: now.addingTimeInterval(-3600), stationKey: candidate.stationKey!, stationName: candidate.stationName,
                title: candidate.title, day: candidate.day, start: candidate.start!, startDate: candidate.startDate!,
                source: candidate.source, program: candidate.program, customTiming: timing, check: check
            )
        }
        let reminders = [
            reminder(todayCandidates[1], number: 1, timing: nil, check: ReminderCheck(date: now, result: .matches)),
            reminder(
                todayCandidates[2], number: 2, timing: ReminderTiming(leadMinutes: 30, intervalMinutes: 10),
                check: ReminderCheck(date: now, result: .timeChanged(from: ClockTime(hour: 20, minute: 0)!))
            ),
            reminder(tomorrowCandidates[0], number: 3, timing: nil, check: ReminderCheck(date: now, result: .missing)),
        ]
        return ReminderFile(settings: ReminderSettings(), reminders: reminders)
    }
}
