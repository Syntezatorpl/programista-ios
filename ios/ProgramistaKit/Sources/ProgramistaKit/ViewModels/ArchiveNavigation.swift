import Foundation

/// Dodatki kroku 10 do `ArchiveModel` dla ekranów nawigacji w głąb: wczytanie lat przy
/// pierwszym pojawieniu się ekranu, identyfikatory wierszy (fokus VoiceOver i testy
/// interfejsu) i wiersz, na który ma trafić fokus po wejściu albo powrocie na ekran.
extension ArchiveModel {
    /// Wczytanie lat przy pierwszym pojawieniu się ekranu; powrót na ekran nie wczytuje
    /// ponownie (jak `loadIfNeeded()` w przeglądarce ramówek). Po błędzie listę wczytuje
    /// przycisk „Spróbuj ponownie”.
    public func loadYearsIfNeeded() async {
        guard years.phase == .idle else { return }
        await loadYears()
    }

    /// Dni miesiąca przy pojawieniu się ekranu: tylko gdy jeszcze ich nie wczytano
    /// (po błędzie — także, jak rozwinięcie miesiąca na desktopie).
    public func loadDaysIfNeeded(in key: MonthKey) async {
        switch days(in: key).phase {
        case .loaded, .empty, .loading:
            return
        case .idle, .failed:
            await loadDays(in: key)
        }
    }

    /// Stacje dnia przy pojawieniu się ekranu: tylko gdy jeszcze ich nie wczytano.
    public func loadStationsIfNeeded(on day: CalendarDay) async {
        switch stations(on: day).phase {
        case .loaded, .empty, .loading:
            return
        case .idle, .failed:
            await loadStations(on: day)
        }
    }

    // MARK: - Identyfikatory wierszy

    /// „rok:1995”.
    public nonisolated static func focusID(year: Int) -> String {
        "rok:\(year)"
    }

    /// „miesiac:1995-03”.
    public nonisolated static func focusID(month key: MonthKey) -> String {
        let month = key.month < 10 ? "0\(key.month)" : "\(key.month)"
        return "miesiac:\(key.year)-\(month)"
    }

    /// „dzien:1995-03-01” — jak w przeglądarce ramówek.
    public nonisolated static func focusID(day: CalendarDay) -> String {
        ScheduleBrowserModel.focusID(day)
    }

    /// „stacja:fandom-archive/TVP 1” — jak w przeglądarce ramówek.
    public nonisolated static func focusID(station: StationID) -> String {
        ScheduleBrowserModel.focusID(station)
    }

    public var yearFocusIDs: [String] {
        yearRows.map { Self.focusID(year: $0.year) }
    }

    public func monthFocusIDs(in year: Int) -> [String] {
        monthRows(in: year).map { Self.focusID(month: $0.key) }
    }

    public func dayFocusIDs(in key: MonthKey) -> [String] {
        dayRows(in: key).map { Self.focusID(day: $0.day) }
    }

    public func stationFocusIDs(on day: CalendarDay) -> [String] {
        stationRows(on: day).map { Self.focusID(station: $0.id) }
    }
}

/// Wiersz, na który ma trafić fokus VoiceOver po wejściu na ekran listy albo po powrocie
/// na niego (PLAN.md, 6.1, punkt 6): ostatnio otwarty, jeśli nadal jest na liście,
/// a bez niego pierwszy; pusta lista — brak (fokus zostaje na tytule ekranu).
public enum ListFocusChoice {
    public static func preferred(selected: String?, rows: [String]) -> String? {
        if let selected, rows.contains(selected) {
            return selected
        }
        return rows.first
    }
}
