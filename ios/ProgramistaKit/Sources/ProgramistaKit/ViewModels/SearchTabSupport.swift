import Foundation

/// Wiersz stanu zakładki Wyszukiwanie (pasek stanu desktopu w treści ekranu): tekst na
/// ekranie i etykieta VoiceOver. Etykieta to zdanie bez symboli — tekst desktopu
/// „Wyniki (online): 100 • następna strona” ma znak „•”, który VoiceOver czyta na głos —
/// i zawsze mówi, skąd są wyniki (online albo z pobranych danych, z powodem).
public struct SearchStatusRow: Hashable, Sendable {
    public let text: String
    public let accessibilityLabel: String
    /// Trwa wyszukiwanie (wskaźnik postępu).
    public let isLoading: Bool
    /// Wyszukiwanie się nie udało: pod tekstem „Spróbuj ponownie”.
    public let offersRetry: Bool

    public init(text: String, accessibilityLabel: String, isLoading: Bool = false, offersRetry: Bool = false) {
        self.text = text
        self.accessibilityLabel = accessibilityLabel
        self.isLoading = isLoading
        self.offersRetry = offersRetry
    }
}

/// Dodatki zakładki Wyszukiwanie dla interfejsu (krok 9): wiersz stanu, widoczność
/// przycisków i identyfikatory wierszy dla fokusu VoiceOver i testów interfejsu.
extension SearchModel {
    /// Identyfikator wiersza stacji z wynikami, np. „wynik:tv/teleman/TVP-1” (ta sama
    /// stacja może wystąpić w kilku typach, więc typ jest w identyfikatorze).
    public nonisolated static func focusID(_ source: SearchSourceID) -> String {
        "wynik:\(source.description)"
    }

    /// Identyfikator wiersza dnia — jak w przeglądarce ramówek („dzien:2026-12-08”).
    public nonisolated static func focusID(_ day: CalendarDay) -> String {
        ScheduleBrowserModel.focusID(day)
    }

    /// Nagłówek sekcji wyników: „Wyniki: 100” (etykieta desktopu obok „Pokaż więcej”).
    public var resultsHeader: String { resultsLabel }

    /// Wiersz stanu pod nagłówkiem wyników.
    public var statusRow: SearchStatusRow {
        switch state {
        case .idle:
            return SearchStatusRow(text: statusText, accessibilityLabel: statusText)
        case .loading:
            return SearchStatusRow(text: SearchTabText.searching, accessibilityLabel: SearchTabText.searching, isLoading: true)
        case .retrying:
            // Krok 17: „Spróbuj ponownie” zostaje na czas wyszukiwania po błędzie — fokus
            // VoiceOver na nim nie ginie, a wynik jest ogłaszany bez przerwania.
            return SearchStatusRow(
                text: SearchTabText.searching, accessibilityLabel: SearchTabText.searching,
                isLoading: true, offersRetry: true
            )
        case .failed:
            return SearchStatusRow(text: statusText, accessibilityLabel: statusText, offersRetry: true)
        case .empty(let message):
            return SearchStatusRow(text: message, accessibilityLabel: message)
        case .loaded(let results):
            if moreError != nil || results.mode == nil {
                return SearchStatusRow(text: statusText, accessibilityLabel: statusText)
            }
            return SearchStatusRow(text: statusText, accessibilityLabel: AnnouncementTexts.searchFinished(results))
        }
    }

    /// Wiersze wyników i wybór widoku: przy gotowych wynikach, a w czasie ponownego
    /// wyszukiwania — poprzednie (lista nie znika spod fokusu VoiceOver przy „Odśwież”).
    /// Po błędzie wyszukiwania ich nie ma: stare wyniki innej frazy byłyby mylące
    /// (desktop czyści drzewo wyników w `_run_search`).
    public var showsResults: Bool {
        switch state.phase {
        case .loaded, .loading:
            return !(results?.sources.isEmpty ?? true)
        case .idle, .empty, .failed:
            return false
        }
    }

    /// „Pokaż więcej”: gdy most ma następną stronę (tylko online). Po błędzie w tym samym
    /// miejscu jest „Spróbuj ponownie” (`offersMoreRetry`), w trakcie pobierania — wiersz
    /// postępu pod nim.
    public var showsMoreButton: Bool {
        state.phase == .loaded && results?.canLoadMore == true && moreError == nil
    }

    /// Błąd „Pokaż więcej”: tekst błędu i „Spróbuj ponownie”, wyniki zostają.
    public var offersMoreRetry: Bool {
        state.phase == .loaded && moreError != nil
    }

    /// Wiersze bieżącego widoku (do `FocusPlanner`).
    public var visibleRowFocusIDs: [String] {
        guard showsResults else { return [] }
        switch grouping {
        case .byStation: return sourceRows.map { Self.focusID($0.id) }
        case .byDay: return dayRows.map { Self.focusID($0.day) }
        }
    }

    /// Fokus po przeładowaniu wyników: wybrana stacja albo dzień, a bez nich pierwszy wiersz.
    public var preferredFocusRowID: String? {
        guard showsResults else { return nil }
        switch grouping {
        case .byStation:
            let rows = sourceRows
            if let selectedSourceID, rows.contains(where: { $0.id == selectedSourceID }) {
                return Self.focusID(selectedSourceID)
            }
            return rows.first.map { Self.focusID($0.id) }
        case .byDay:
            let rows = dayRows
            if let selectedDay, rows.contains(where: { $0.day == selectedDay }) {
                return Self.focusID(selectedDay)
            }
            return rows.first.map { Self.focusID($0.day) }
        }
    }

    /// Zmienia się przy każdej zmianie stanu wyników (`listFocus`).
    public var settleToken: String {
        "\(grouping.rawValue)|\(state.phase)|\(results?.searchId ?? "-")|\(results?.count ?? 0)"
    }

    /// Tytuł ekranu dni stacji: nazwa stacji (z dopiskiem typu, gdy most go dodał).
    public func daysTitle(for source: SearchSource) -> String {
        source.name
    }

    /// Tytuł ekranu stacji dnia: „Dziś, wtorek, 8 grudnia”.
    public func stationsTitle(for day: CalendarDay) -> String {
        DayLabels.label(for: day, today: today)
    }
}
