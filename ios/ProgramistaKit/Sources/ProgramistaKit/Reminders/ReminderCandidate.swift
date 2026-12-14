import Foundation

/// Krok 16a: program z listy, dla którego można ustawić przypomnienie — pozycja z mostu
/// z wyznaczonym kluczem stacji, dniem emisji i bezwzględną chwilą rozpoczęcia.
/// Kandydatów buduje się raz na listę (`ReminderCandidates.forList`), bo dzień emisji po
/// północy zależy od kolejności pozycji (`BroadcastDayResolver`).
public struct ReminderCandidate: Hashable, Sendable {
    public var program: ReminderProgram
    public var source: ReminderSource
    /// `nil` — program nie kwalifikuje się do przypomnienia (archiwum, wynik typu „Archiwum”).
    public var stationKey: ReminderStationKey?
    /// Nazwa stacji do pokazania (bez prefiksu Ulubionych i dopisku typu).
    public var stationName: String
    /// Dzień ramówki z mostu (dzień listy).
    public var day: CalendarDay
    /// Dzień kalendarzowy emisji czasu polskiego (po regule dnia emisji).
    public var broadcastDay: CalendarDay
    public var startDate: Date?
    public var endDate: Date?
    /// `false` — dzień emisji nie został sprawdzony w ramówce (wyniki wyszukiwania przed
    /// sprawdzeniem, sekcja 6.4).
    public var isVerified: Bool

    public var title: String { program.title }
    public var displayTitle: String { program.displayTitle }
    public var start: ClockTime? { program.start }

    public var programKey: ReminderProgramKey? {
        guard let stationKey, let startDate else { return nil }
        return ReminderProgramKey(station: stationKey, start: startDate, title: title)
    }

    public var looseKey: String? {
        guard let startDate else { return nil }
        return ReminderProgramKey.looseKey(stationName: stationName, start: startDate, title: title)
    }
}

/// Dlaczego przy programie nie ma opcji przypomnienia (sekcja 4.5).
public enum ReminderUnavailability: Hashable, Sendable {
    /// `start: null`.
    case noStartTime
    /// Program już trwa (sekcja „Teraz” w „Teraz w TV”, wyniki z dziś).
    case onAir
    /// Emisja minęła.
    case ended
    /// Program rozpocznie się za mniej niż minutę.
    case startingSoon
    /// Programy archiwalne i wyniki typu „Archiwum” — bez opcji i bez sekcji w szczegółach.
    case archive

    /// Najmniejszy odstęp od „teraz” do rozpoczęcia, przy którym są opcje.
    public static let minimumLead: TimeInterval = 60
    /// Bez godziny końca program uznaje się za trwający przez godzinę od rozpoczęcia.
    public static let assumedDuration: TimeInterval = 3600

    /// Kwalifikacja programu w chwili `now`; `nil` — można ustawić przypomnienie.
    public static func evaluate(_ candidate: ReminderCandidate, now: Date) -> ReminderUnavailability? {
        guard candidate.stationKey != nil else { return .archive }
        guard let startDate = candidate.startDate else { return .noStartTime }
        if startDate > now {
            return startDate.timeIntervalSince(now) < minimumLead ? .startingSoon : nil
        }
        let end = candidate.endDate ?? startDate.addingTimeInterval(assumedDuration)
        return now < end ? .onAir : .ended
    }
}

/// Budowanie kandydatów z list i pozycji mostu.
public enum ReminderCandidates {
    /// Kandydaci dla pozycji listy programów w kolejności dostawcy (indeks w indeks).
    /// `showsLiveOnly` — lista jest wycinkiem transmisji na żywo kanału sportowego (krok 18,
    /// `ProgramListModel.showsLiveOnly`): szczegóły przez `category_details`, więc źródło jak
    /// z kategorii Sport.
    public static func forList(
        _ items: [ScheduleItem], source listSource: ProgramListModel.Source, showsLiveOnly: Bool = false,
        zone: PolishTimeZone = .standard
    ) -> [ReminderCandidate] {
        let days = BroadcastDayResolver.calendarDays(for: items)
        return zip(items, days).map { item, broadcastDay in
            let (source, key, name, verified) = describe(item, listSource: listSource, showsLiveOnly: showsLiveOnly)
            return make(.schedule(item), source: source, key: key, name: name, day: item.day, broadcastDay: broadcastDay, verified: verified, zone: zone)
        }
    }

    /// Kandydat dla jednej pozycji wyniku wyszukiwania bez listy (dzień z pozycji, niesprawdzony).
    public static func forSearchResult(_ item: ScheduleItem, zone: PolishTimeZone = .standard) -> ReminderCandidate {
        let (source, key, name, verified) = describeSearch(item)
        return make(.schedule(item), source: source, key: key, name: name, day: item.day, broadcastDay: item.day, verified: verified, zone: zone)
    }

    /// Kandydat z „Teraz w TV” (sekcja „Za chwilę”): chwila to najbliższe wystąpienie godziny
    /// od „teraz − 5 minut”. Pozycje sekcji „Teraz” (`is_current`) nie kwalifikują się.
    public static func forNowTv(_ item: NowTvItem, now: Date, zone: PolishTimeZone = .standard) -> ReminderCandidate {
        let key = ReminderStationKey(kind: .tv, providerId: item.source.providerId, sourceId: item.source.sourceId)
        let name = ReminderNormalization.displayStationName(item.source.name)
        guard let start = item.start else {
            let today = zone.day(of: now)
            return ReminderCandidate(
                program: .nowTv(item), source: .nowTv, stationKey: key, stationName: name,
                day: today, broadcastDay: today, startDate: nil, endDate: nil, isVerified: true
            )
        }
        if item.isCurrent {
            // Emitowany teraz: ostatnie wystąpienie godziny przed „teraz” (najbliższe od
            // „teraz − 5 minut” dałoby jutro), a koniec nie wcześniej niż „teraz” — status
            // z mostu jest ważniejszy niż przybliżony czas trwania.
            var day = zone.day(of: now)
            if zone.date(day: day, time: start) > now {
                day = day.adding(days: -1)
            }
            let startDate = zone.date(day: day, time: start)
            let end = endDate(start: startDate, day: day, startTime: start, end: item.end, zone: zone)
            return ReminderCandidate(
                program: .nowTv(item), source: .nowTv, stationKey: key, stationName: name,
                day: day, broadcastDay: day, startDate: startDate,
                endDate: max(end ?? now, now.addingTimeInterval(1)), isVerified: true
            )
        }
        let (day, startDate) = NowTvBroadcast.start(of: start, now: now, zone: zone)
        return ReminderCandidate(
            program: .nowTv(item), source: .nowTv, stationKey: key, stationName: name,
            day: day, broadcastDay: day, startDate: startDate,
            endDate: endDate(start: startDate, day: day, startTime: start, end: item.end, zone: zone), isVerified: true
        )
    }

    // MARK: wewnętrzne

    static func make(
        _ program: ReminderProgram, source: ReminderSource, key: ReminderStationKey?, name: String,
        day: CalendarDay, broadcastDay: CalendarDay, verified: Bool, zone: PolishTimeZone
    ) -> ReminderCandidate {
        let startDate = program.start.map { zone.date(day: broadcastDay, time: $0) }
        let endDate = startDate.flatMap { start in
            program.start.flatMap { startTime in
                Self.endDate(start: start, day: broadcastDay, startTime: startTime, end: program.end, zone: zone)
            }
        }
        return ReminderCandidate(
            program: program, source: source, stationKey: key, stationName: name,
            day: day, broadcastDay: broadcastDay, startDate: startDate, endDate: endDate, isVerified: verified
        )
    }

    /// Koniec po rozpoczęciu; godzina końca mniejsza niż rozpoczęcia — następnego dnia.
    static func endDate(start: Date, day: CalendarDay, startTime: ClockTime, end: ClockTime?, zone: PolishTimeZone) -> Date? {
        guard let end else { return nil }
        let endDay = end < startTime ? day.adding(days: 1) : day
        let date = zone.date(day: endDay, time: end)
        return date > start ? date : nil
    }

    static func describe(
        _ item: ScheduleItem, listSource: ProgramListModel.Source, showsLiveOnly: Bool
    ) -> (ReminderSource, ReminderStationKey?, String, Bool) {
        switch listSource {
        case .archive:
            return (.schedule(kind: .tv), nil, item.source.name, true)
        case .search:
            return describeSearch(item)
        case .category(let categoryId, _, _, _):
            return (.category(categoryId: categoryId), telemanKey(item), ReminderNormalization.displayStationName(item.source.name), true)
        case .schedule(let kind, let station, _):
            if showsLiveOnly {
                // Krok 18: wycinek listy transmisji Teleman.pl (pozycje ze stacją Teleman).
                return (.category(categoryId: ReminderSource.liveSportCategoryId), telemanKey(item), ReminderNormalization.displayStationName(item.source.name), true)
            }
            if kind == .favorites {
                let (key, name) = favoriteKey(item: item, listStation: station)
                return (.schedule(kind: .favorites), key, name, true)
            }
            let key = ReminderStationKey(kind: kind, providerId: item.source.providerId, sourceId: item.source.sourceId)
            return (.schedule(kind: kind), key, ReminderNormalization.displayStationName(item.source.name), true)
        }
    }

    static func describeSearch(_ item: ScheduleItem) -> (ReminderSource, ReminderStationKey?, String, Bool) {
        let name = ReminderNormalization.displayStationName(item.source.name)
        guard let kind = item.kind, kind != .archive else {
            return (.search, nil, name, false)
        }
        let key = ReminderStationKey(kind: ScheduleKind(rawValue: kind.rawValue), providerId: item.source.providerId, sourceId: item.source.sourceId)
        return (.search, key, name, false)
    }

    static func telemanKey(_ item: ScheduleItem) -> ReminderStationKey {
        ReminderStationKey(kind: .tv, providerId: item.source.providerId, sourceId: item.source.sourceId)
    }

    /// Ulubione: stacja z pola `favorite` stacji listy (kontrakt), a gdy go brak — z identyfikatora
    /// wpisu `{"k":"tv","p":"teleman","s":"TVP-1"}`.
    static func favoriteKey(item: ScheduleItem, listStation: Station) -> (ReminderStationKey, String) {
        if let favorite = listStation.favorite {
            let key = ReminderStationKey(kind: ScheduleKind(rawValue: favorite.kind.rawValue), providerId: favorite.providerId, sourceId: favorite.sourceId)
            let name = VoiceOverLabels.cleaned(favorite.name) ?? ReminderNormalization.displayStationName(listStation.name)
            return (key, name)
        }
        let name = ReminderNormalization.displayStationName(item.source.name)
        if let data = item.source.sourceId.data(using: .utf8),
           let object = try? JSONValue(data: data),
           let kind = object["k"]?.stringValue, let provider = object["p"]?.stringValue, let source = object["s"]?.stringValue {
            return (ReminderStationKey(kind: ScheduleKind(rawValue: kind), providerId: provider, sourceId: source), name)
        }
        return (ReminderStationKey(kind: .favorites, providerId: item.source.providerId, sourceId: item.source.sourceId), name)
    }
}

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
