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
