import Foundation
import Observation

/// Wiersz stacji z wynikami wyszukiwania. Krok 20: z liczbą wyników („TVP 1, 12 wyników”),
/// także napisem pod nazwą (`countText`).
public struct SearchSourceRow: Identifiable, Hashable, Sendable {
    public let source: SearchSource
    public let accessibilityLabel: String
    /// „12 wyników” albo brak (odpowiedź bez liczby).
    public let countText: String?

    public var id: SearchSourceID { source.id }

    public init(source: SearchSource) {
        self.source = source
        self.accessibilityLabel = VoiceOverLabels.searchSourceRow(source)
        self.countText = source.count.map { PolishPlural.nominative($0, .result) }
    }
}

/// Zakładka Wyszukiwanie (`SearchTab`): fraza, filtry typów z zapisem, wyniki online
/// albo z lokalnego indeksu, „Pokaż więcej”, grupowanie wg stacji i wg dni, szczegóły.
@MainActor
@Observable
public final class SearchModel {
    public enum Grouping: String, CaseIterable, Hashable, Sendable {
        case byStation
        case byDay

        public var title: String {
            switch self {
            case .byStation: return UIText.byChannel
            case .byDay: return UIText.byDay
            }
        }
    }

    public var query = ""
    public private(set) var kindFilters = SearchKindFilters()
    public private(set) var state: LoadState<SearchResults> = .idle
    public var grouping: Grouping = .byStation
    public private(set) var isLoadingMore = false
    /// Błąd ostatniego „Pokaż więcej” (zapamiętane wyniki zostają).
    public private(set) var moreError: BridgeError?
    /// Pasek stanu desktopu.
    public private(set) var statusText = UIText.enterQuery
    public var selectedSourceID: SearchSourceID?
    public var selectedDay: CalendarDay?
    public private(set) var today: CalendarDay

    let context: ModelContext
    private let requests = RequestSequence()
    private let moreRequests = RequestSequence()

    public init(context: ModelContext) {
        self.context = context
        self.today = context.today()
    }

    public var results: SearchResults? { state.value }

    /// „Wyniki: N”.
    public var resultsLabel: String { results?.resultsLabel ?? UIText.resultsLabel(0) }

    /// Przycisk „Pokaż więcej”: tylko online, gdy jest więcej, i nie w trakcie pobierania.
    public var canLoadMore: Bool {
        results?.canLoadMore == true && !isLoadingMore && !state.isLoading
    }

    /// Pola wyboru „Telewizja”, „Radio”, „TV z udogodnieniami”, „Archiwum”.
    public func isKindEnabled(_ kind: ContentKind) -> Bool {
        kindFilters.isEnabled(kind)
    }

    /// Widok „wg kanałów”: stacje z wynikami.
    public var sourceRows: [SearchSourceRow] {
        (results?.sources ?? []).map(SearchSourceRow.init)
    }

    /// Widok „wg dni”: dni z wynikami, z liczbą wyników (krok 20).
    public var dayRows: [DayRow] {
        (results?.days ?? []).map { DayRow(day: $0.day, today: today, resultCount: $0.count) }
    }

    /// Dni z wynikami dla stacji (rozwinięcie stacji).
    public func dayRows(for source: SearchSource) -> [DayRow] {
        let days = source.days ?? results?.sources.first(where: { $0.id == source.id })?.days ?? []
        return days.map { DayRow(day: $0, today: today) }
    }

    /// Stacje z wynikami w danym dniu (rozwinięcie dnia).
    public func sourceRows(for day: CalendarDay) -> [SearchSourceRow] {
        (results?.days.first(where: { $0.day == day })?.sources ?? []).map(SearchSourceRow.init)
    }

    /// Wczytuje zapisane filtry typów.
    public func loadSettings() async {
        if let settings = try? await context.backend.settings() {
            kindFilters = settings.searchKindFilters
        }
    }

    /// Zmiana pola wyboru typu: zapis jak na desktopie, przy każdej zmianie. Przy błędzie
    /// zapisu pole zostaje zmienione (wyszukiwanie i tak dostaje typy jawnie), a ogłoszenie
    /// mówi „Nie udało się zapisać filtrów wyszukiwania.”.
    public func setKind(_ kind: ContentKind, enabled: Bool) async {
        let updated = kindFilters.setting(kind, to: enabled)
        kindFilters = updated
        do {
            _ = try await context.backend.updateSettings(.searchKindFilters(updated))
        } catch {
            context.announce(.failed(UIText.searchFiltersSaveFailed))
        }
    }

    /// Przycisk „Szukaj”.
    public func search() async {
        let request = requests.begin()
        moreRequests.invalidate()
        isLoadingMore = false
        moreError = nil
        let text = query
        let kinds = kindFilters.enabledKinds
        state = state.startingLoad()
        statusText = UIText.searching
        let backend = context.backend
        let outcome = await context.run(requests, request, startAnnouncement: AnnouncementTexts.searching) {
            try await backend.search(query: text, kinds: kinds)
        }
        switch outcome {
        case .superseded(let cancelled):
            if cancelled { state = state.cancellingLoad() }
            return
        case .failure(let error, _):
            state = state.failing(with: error)
            statusText = UIText.searchError(error.message)
            context.announce(.failed(UIText.searchError(error.message)))
        case .success(let results, _):
            today = context.today()
            statusText = results.statusText
            let announcement = AnnouncementTexts.searchFinished(results)
            if results.searchId == nil || results.count == 0 {
                // Krok 9: pusty wynik mówi w treści ekranu także, dlaczego wyniki są lokalne
                // („Brak wyników (w pobranych danych). Nie udało się połączyć…”).
                state = .empty(message: results.searchId == nil ? UIText.enterQuery : announcement)
                selectedSourceID = nil
                selectedDay = nil
            } else {
                state = .loaded(results)
                keepSelection(in: results)
            }
            context.announce(.finished(announcement))
        }
    }

    /// Przycisk „Pokaż więcej”.
    public func loadMore() async {
        guard let current = results, current.canLoadMore, let searchId = current.searchId, !isLoadingMore else {
            return
        }
        let searchRequest = requests.current
        let request = moreRequests.begin()
        isLoadingMore = true
        moreError = nil
        let backend = context.backend
        let outcome = await context.run(moreRequests, request, startAnnouncement: AnnouncementTexts.loadingMoreResults) {
            try await backend.searchMore(searchId: searchId)
        }
        guard requests.isCurrent(searchRequest) else { return }
        switch outcome {
        case .superseded(let cancelled):
            if cancelled { isLoadingMore = false }
            return
        case .failure(let error, _):
            isLoadingMore = false
            moreError = error
            statusText = UIText.searchError(error.message)
            context.announce(.failed(UIText.searchError(error.message)))
        case .success(let results, _):
            isLoadingMore = false
            state = .loaded(results)
            statusText = results.statusText
            keepSelection(in: results)
            // Krok 20 (trzeci test: „VO widzi pierwsze 3 i nie pokazuje więcej”): kolejna strona
            // trafia często do stacji (dni) już na liście, więc ogłoszenie mówi, ile wierszy
            // doszło w bieżącym widoku — albo że wyniki doszły do wierszy z listy.
            let newRows: Int
            switch grouping {
            case .byStation:
                let known = Set(current.sources.map(\.id))
                newRows = results.sources.filter { !known.contains($0.id) }.count
            case .byDay:
                let known = Set(current.days.map(\.day))
                newRows = results.days.filter { !known.contains($0.day) }.count
            }
            context.announce(.finished(
                AnnouncementTexts.moreResultsLoaded(
                    added: results.count - current.count, total: results.count,
                    newRows: newRows, byDay: grouping == .byDay
                )
            ))
        }
    }

    public func makeProgramList(source: SearchSource, day: CalendarDay) -> ProgramListModel? {
        guard let searchId = results?.searchId else { return nil }
        return ProgramListModel(source: .search(searchId: searchId, source: source, day: day), context: context)
    }

    private func keepSelection(in results: SearchResults) {
        if let selectedSourceID, !results.sources.contains(where: { $0.id == selectedSourceID }) {
            self.selectedSourceID = nil
        }
        if let selectedDay, !results.days.contains(where: { $0.day == selectedDay }) {
            self.selectedDay = nil
        }
    }
}

/// Wiersz roku archiwum.
public struct ArchiveYearRow: Identifiable, Hashable, Sendable {
    public let year: Int
    public let accessibilityLabel: String

    public var id: Int { year }
}

/// Wiersz miesiąca archiwum.
public struct ArchiveMonthRow: Identifiable, Hashable, Sendable {
    public let key: ArchiveModel.MonthKey
    /// „Marzec”.
    public let accessibilityLabel: String
    /// Tytuł ekranu dni: „Marzec 1995”.
    public let title: String

    public var id: ArchiveModel.MonthKey { key }
}

/// Programy archiwalne (`ArchiveTab`): rok → miesiąc → dzień → stacja → programy,
/// z doładowywaniem kolejnych poziomów i pamięcią już wczytanych.
@MainActor
@Observable
public final class ArchiveModel {
    public struct MonthKey: Hashable, Sendable {
        public let year: Int
        public let month: Int

        public init(year: Int, month: Int) {
            self.year = year
            self.month = month
        }
    }

    public private(set) var years: LoadState<ArchiveYears> = .idle
    public private(set) var monthDays: [MonthKey: LoadState<[CalendarDay]>] = [:]
    public private(set) var dayStations: [CalendarDay: LoadState<[Station]>] = [:]
    public private(set) var today: CalendarDay

    private let context: ModelContext
    private let yearRequests = RequestSequence()
    @ObservationIgnored private var monthRequests: [MonthKey: RequestSequence] = [:]
    @ObservationIgnored private var dayRequests: [CalendarDay: RequestSequence] = [:]

    public init(context: ModelContext) {
        self.context = context
        self.today = context.today()
    }

    public var yearRows: [ArchiveYearRow] {
        (years.value?.years ?? []).map { ArchiveYearRow(year: $0, accessibilityLabel: VoiceOverLabels.yearRow($0)) }
    }

    public func monthRows(in year: Int) -> [ArchiveMonthRow] {
        let months = years.value?.months ?? (1...12).map { ArchiveMonth(month: $0, name: PolishNames.monthNominative($0)) }
        return months.map { month in
            ArchiveMonthRow(
                key: MonthKey(year: year, month: month.month),
                accessibilityLabel: VoiceOverLabels.monthRow(month: month.month, name: month.name),
                title: VoiceOverLabels.monthTitle(year: year, month: month.month, name: month.name)
            )
        }
    }

    public func days(in key: MonthKey) -> LoadState<[CalendarDay]> {
        monthDays[key] ?? .idle
    }

    public func dayRows(in key: MonthKey) -> [DayRow] {
        (monthDays[key]?.value ?? []).map { DayRow(day: $0, today: today) }
    }

    public func stations(on day: CalendarDay) -> LoadState<[Station]> {
        dayStations[day] ?? .idle
    }

    public func stationRows(on day: CalendarDay) -> [StationRow] {
        (dayStations[day]?.value ?? []).map { StationRow(station: $0, supportsFavorites: false) }
    }

    /// Tytuł ekranu stacji dnia: „środa, 1 marca 1995”.
    public func dayTitle(_ day: CalendarDay) -> String {
        DayLabels.label(for: day, today: today)
    }

    public func loadYears(forceRefresh: Bool = false) async {
        let request = yearRequests.begin()
        years = years.startingLoad()
        let backend = context.backend
        let outcome = await context.run(yearRequests, request, startAnnouncement: AnnouncementTexts.loading) {
            try await backend.archiveYears()
        }
        switch outcome {
        case .superseded(let cancelled):
            if cancelled { years = years.cancellingLoad() }
            return
        case .failure(let error, _):
            years = years.failing(with: error)
            context.announce(.failed(AnnouncementTexts.error(error.message)))
        case .success(let result, _):
            today = context.today()
            years = result.years.isEmpty ? .empty(message: UIText.noData) : .loaded(result)
            context.announce(.finished(AnnouncementTexts.loaded(result.years.count, .year, emptyText: UIText.noData)))
        }
    }

    /// Dni miesiąca; już wczytane nie są pobierane ponownie bez `forceRefresh`.
    public func loadDays(in key: MonthKey, forceRefresh: Bool = false) async {
        if !forceRefresh, let state = monthDays[key], state.phase == .loaded || state.phase == .empty {
            return
        }
        let sequence = monthRequests[key] ?? RequestSequence()
        monthRequests[key] = sequence
        let request = sequence.begin()
        monthDays[key] = (monthDays[key] ?? .idle).startingLoad()
        let backend = context.backend
        let monthName = years.value?.months.first(where: { $0.month == key.month })?.name
        let start = AnnouncementTexts.loadingArchiveDays(year: key.year, month: key.month, monthName: monthName)
        let outcome = await context.run(sequence, request, startAnnouncement: start) {
            try await backend.archiveDaysInMonth(year: key.year, month: key.month, forceRefresh: forceRefresh)
        }
        switch outcome {
        case .superseded(let cancelled):
            if cancelled { monthDays[key] = (monthDays[key] ?? .idle).cancellingLoad() }
            return
        case .failure(let error, _):
            monthDays[key] = (monthDays[key] ?? .idle).failing(with: error)
            context.announce(.failed(AnnouncementTexts.error(error.message)))
        case .success(let result, _):
            monthDays[key] = result.days.isEmpty ? .empty(message: UIText.noData) : .loaded(result.days)
            context.announce(.finished(AnnouncementTexts.loaded(result.days.count, .day, emptyText: UIText.noData)))
        }
    }

    /// Stacje dnia; już wczytane nie są pobierane ponownie bez `forceRefresh`.
    public func loadStations(on day: CalendarDay, forceRefresh: Bool = false) async {
        if !forceRefresh, let state = dayStations[day], state.phase == .loaded || state.phase == .empty {
            return
        }
        let sequence = dayRequests[day] ?? RequestSequence()
        dayRequests[day] = sequence
        let request = sequence.begin()
        dayStations[day] = (dayStations[day] ?? .idle).startingLoad()
        let backend = context.backend
        let start = AnnouncementTexts.loadingArchiveStations(day: day, today: today)
        let outcome = await context.run(sequence, request, startAnnouncement: start) {
            try await backend.archiveSourcesForDay(day: day, forceRefresh: forceRefresh)
        }
        switch outcome {
        case .superseded(let cancelled):
            if cancelled { dayStations[day] = (dayStations[day] ?? .idle).cancellingLoad() }
            return
        case .failure(let error, _):
            dayStations[day] = (dayStations[day] ?? .idle).failing(with: error)
            context.announce(.failed(AnnouncementTexts.error(error.message)))
        case .success(let result, _):
            dayStations[day] = result.sources.isEmpty ? .empty(message: UIText.noData) : .loaded(result.sources)
            context.announce(.finished(AnnouncementTexts.loaded(result.sources.count, .station, emptyText: UIText.noData)))
        }
    }

    public func makeProgramList(station: Station, day: CalendarDay) -> ProgramListModel {
        ProgramListModel(source: .archive(station: station, day: day), context: context)
    }
}
