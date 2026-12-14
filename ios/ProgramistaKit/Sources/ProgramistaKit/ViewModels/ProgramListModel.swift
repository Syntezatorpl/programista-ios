import Foundation
import Observation

/// Lista programów stacji w danym dniu — wspólna dla zakładek ramówek, widoku
/// „wg kategorii”, wyników wyszukiwania i archiwum. Odpowiednik listy „Programy:”
/// desktopu (`_load_schedule`, `_show_schedule`).
@MainActor
@Observable
public final class ProgramListModel {
    public enum Source: Hashable, Sendable {
        /// `get_schedule` zakładki (`tv`, `tv_accessibility`, `radio`, `favorites`).
        case schedule(kind: ScheduleKind, station: Station, day: CalendarDay)
        /// `category_schedule` widoku „wg kategorii”.
        case category(categoryId: String, station: Station, day: CalendarDay, liveOnly: Bool)
        /// `search_schedule` — wyniki wyszukiwania dla stacji i dnia.
        case search(searchId: String, source: SearchSource, day: CalendarDay)
        /// `archive_schedule`.
        case archive(station: Station, day: CalendarDay)
    }

    public let source: Source
    public internal(set) var state: LoadState<[ProgramRow]> = .idle
    /// Udogodnienia: liczba programów przed filtrami.
    public private(set) var allCount: Int?
    /// Wybrany wiersz; zostaje po przeładowaniu, jeśli wiersz nadal istnieje.
    public var selectedRowID: String?
    public private(set) var today: CalendarDay
    /// Wczytana lista to transmisje na żywo (wycinek listy transmisji albo wyniki na żywo).
    public private(set) var showsLiveOnly = false
    /// Most może dołożyć wcześniejsze programy dzisiejszej ramówki (Teleman.pl ucina dzisiejszy
    /// dzień do trwającego programu) — przycisk „Pokaż wcześniejsze programy”.
    public internal(set) var canLoadEarlier = false
    /// Wcześniejsze programy są na liście; zostają po „Odśwież” (każde kolejne wczytanie prosi
    /// o całą dobę) do opuszczenia ekranu (model żyje tyle co ekran).
    public internal(set) var showsEarlier = false
    /// Trwa wczytywanie wcześniejszych programów.
    public internal(set) var isLoadingEarlier = false

    let context: ModelContext
    let requests = RequestSequence()
    private var loadedFiltersRevision: Int?
    @ObservationIgnored var loadedLiveRevision: Int?
    @ObservationIgnored let liveLatch = LiveChannelLatch()

    public init(source: Source, context: ModelContext) {
        self.source = source
        self.context = context
        self.today = context.today()
    }

    public var rows: [ProgramRow] { state.value ?? [] }

    public var stationName: String {
        switch source {
        case .schedule(_, let station, _), .category(_, let station, _, _), .archive(let station, _):
            return station.name
        case .search(_, let source, _):
            return source.name
        }
    }

    public var day: CalendarDay {
        switch source {
        case .schedule(_, _, let day), .category(_, _, let day, _), .search(_, _, let day), .archive(_, let day):
            return day
        }
    }

    /// Tytuł ekranu: „TVP 1, Dziś, wtorek, 8 grudnia”.
    public var title: String {
        VoiceOverLabels.scheduleTitle(stationName: stationName, day: day, today: today)
    }

    public var rowStyle: ProgramRow.Style {
        switch source {
        case .schedule, .category: return .schedule
        case .search: return .search
        case .archive: return .archive
        }
    }

    /// Fokus po wejściu i po przeładowaniu (PLAN.md, 6.1, punkt 6): wybrany wiersz,
    /// a bez niego pierwszy; `nil` — tytuł ekranu.
    public var preferredFocusRowID: String? {
        if let selectedRowID, rows.contains(where: { $0.id == selectedRowID }) {
            return selectedRowID
        }
        if let first = rows.first {
            return first.id
        }
        // Krok 18: pusta lista po wczytaniu (np. brak transmisji na żywo) — przełącznik.
        return showsLiveToggle && state.phase == .empty ? LiveSportChannels.toggleFocusID : nil
    }

    /// Zmienia się przy każdej zmianie stanu listy (do `FocusPlanner`).
    public var focusSettleToken: String {
        "\(state.phase)|\(showsLiveOnly)|\(showsEarlier)"
    }

    /// Wczytuje listę. Krok 18: przy działającym filtrze na żywo i kanale sportowym — tylko
    /// pozycje na żywo; „Odśwież” (`forceRefresh`) pobiera wtedy także listę transmisji od nowa.
    /// `liveToggled` — wczytanie po włączeniu przełącznika: ogłoszenie „Pobrano transmisje na
    /// żywo: N.” zamiast „Wczytano N programów.”.
    public func load(forceRefresh: Bool = false, liveToggled: Bool = false) async {
        if forceRefresh, liveOnly, context.liveSportFilter.broadcasts.value != nil {
            await context.liveSportFilter.reload(forceRefresh: true, announcesResult: false)
        }
        let backend = context.backend
        let source = self.source
        let force = context.consumeForceRefresh(forceRefresh)
        let filtersRevision = context.accessibilityFiltersRevision
        let live: LiveSlice? = liveChannel.flatMap { channel in
            context.liveSportFilter.activeList.map { LiveSlice(channel: channel, list: $0) }
        }
        let liveRevision = context.liveSportFilter.revision
        // Po „Pokaż wcześniejsze programy” każde kolejne wczytanie (także „Odśwież”) prosi
        // o całą dobę.
        let fullDay = showsEarlier
        guard let listing = await context.load(
            \.state, of: self, requests: requests, startAnnouncement: AnnouncementTexts.loadingPrograms, {
                try await Self.fetch(source, backend: backend, forceRefresh: force, live: live, fullDay: fullDay)
            }
        ) else {
            return
        }
        loadedFiltersRevision = filtersRevision
        showsLiveOnly = live != nil
        loadedLiveRevision = live != nil ? liveRevision : nil
        allCount = listing.allCount
        canLoadEarlier = listing.canLoadEarlier
        let rows = ProgramRow.makeRows(listing.items, style: rowStyle)
        if rows.isEmpty {
            let message = listing.emptyMessage ?? emptyText
            state = .empty(message: message)
            selectedRowID = nil
            context.announce(.finished(message))
        } else {
            state = .loaded(rows)
            if let selectedRowID, !rows.contains(where: { $0.id == selectedRowID }) {
                self.selectedRowID = nil
            }
            if liveToggled, live != nil {
                context.announce(.finished(UIText.liveBroadcastsFetched(rows.count)))
            } else {
                context.announce(.finished(AnnouncementTexts.loaded(rows.count, .program, emptyText: emptyText)))
            }
        }
    }

    /// Identyfikatory wierszy (do `FocusPlanner`): przełącznik na żywo na początku — zmiana
    /// listy po jego przełączeniu nie przenosi z niego fokusu — i przycisk „Pokaż wcześniejsze
    /// programy” przed wierszami — gdy znika po użyciu, fokus idzie na wiersz z modelu
    /// (najbliższy wcześniejszy program).
    public var rowFocusIDs: [String] {
        var ids = rows.map(\.id)
        if showsEarlierButton {
            ids.insert(Self.earlierButtonFocusID, at: 0)
        }
        return showsLiveToggle ? [LiveSportChannels.toggleFocusID] + ids : ids
    }

    /// Wczytanie przy pojawieniu się ekranu: pierwsze wczytanie, a przy powrocie na ekran
    /// tylko po zmianie filtrów udogodnień.
    public func loadIfNeeded() async {
        if Self.mayBeLiveChannel(source) {
            context.liveSportFilter.retrySportStationsIfFailed()
        }
        if state.phase == .idle {
            await load()
        } else if isLiveStale, !state.isLoading, !context.liveSportFilter.isLoading {
            // Filtr na żywo zmieniony gdzie indziej (wspólny dla aplikacji).
            await load()
        } else {
            await reloadIfFiltersChanged()
        }
    }

    /// Wczytuje listę ponownie, jeśli od ostatniego wczytania zmieniły się filtry
    /// udogodnień (dotyczy tylko rodzaju `tv_accessibility`).
    func reloadIfFiltersChanged() async {
        guard case .schedule(let kind, _, _) = source, kind == .tvAccessibility,
              let loadedFiltersRevision, loadedFiltersRevision != context.accessibilityFiltersRevision
        else {
            return
        }
        await load()
    }

    public func makeDetails(for row: ProgramRow) -> ProgramDetailsModel {
        let detailsSource: ProgramDetailsModel.Source
        switch source {
        case .schedule where showsLiveOnly:
            // Pozycja z listy transmisji Teleman.pl — opis jak w kategorii Sport z filtrem
            // na żywo (`category_details`).
            detailsSource = .category(item: row.item)
        case .schedule(let kind, _, _):
            detailsSource = .schedule(kind: kind, item: row.item)
        case .category:
            detailsSource = .category(item: row.item)
        case .search:
            detailsSource = .search(item: row.item)
        case .archive:
            detailsSource = .archive(item: row.item)
        }
        return ProgramDetailsModel(source: detailsSource, context: context)
    }

    var emptyText: String {
        if case .archive = source {
            return UIText.noData
        }
        return UIText.noPrograms
    }

    struct Listing: Sendable {
        var items: [ScheduleItem]
        var emptyMessage: String?
        var allCount: Int?
        /// Wcześniejsze programy dzisiejszej ramówki.
        var canLoadEarlier = false
        var earlierCount = 0
    }

    nonisolated static func fetch(
        _ source: Source, backend: any Backend, forceRefresh: Bool, live: LiveSlice? = nil, fullDay: Bool = false
    ) async throws -> Listing {
        if let live {
            switch source {
            case .schedule(_, _, let day):
                // Wycinek listy transmisji, jak `category_schedule` z `live_only` (desktop:
                // `TvTab._load_schedule` z filtrem na żywo) — bez wywołania mostu.
                return Listing(items: live.list.items(for: live.channel, day: day), emptyMessage: UIText.noLiveForChannelAndDay)
            case .search(let searchId, let searchSource, let day):
                // Znalezione pozycje kanału, które są na liście transmisji.
                let result = try await backend.searchSchedule(searchId: searchId, source: searchSource, day: day)
                let starts = LiveStarts(live.list, channel: live.channel)
                let items = result.items.filter(starts.contains)
                return Listing(items: items, emptyMessage: UIText.noLiveSearchResultsForDay)
            case .category, .archive:
                break
            }
        }
        switch source {
        case .schedule(let kind, let station, let day):
            let result = try await backend.schedule(kind: kind, source: station, day: day, forceRefresh: forceRefresh, fullDay: fullDay)
            return Listing(
                items: result.items, emptyMessage: result.message, allCount: result.allCount,
                canLoadEarlier: result.canLoadEarlier ?? false, earlierCount: result.earlierCount ?? 0
            )
        case .category(let categoryId, let station, let day, let liveOnly):
            let result = try await backend.categorySchedule(
                categoryId: categoryId, source: station, day: day, liveOnly: liveOnly, forceRefresh: forceRefresh, fullDay: fullDay
            )
            return Listing(
                items: result.items, emptyMessage: result.emptyMessage,
                canLoadEarlier: result.canLoadEarlier ?? false, earlierCount: result.earlierCount ?? 0
            )
        case .search(let searchId, let source, let day):
            let result = try await backend.searchSchedule(searchId: searchId, source: source, day: day)
            return Listing(items: result.items)
        case .archive(let station, let day):
            let result = try await backend.archiveSchedule(source: station, day: day, forceRefresh: forceRefresh)
            return Listing(items: result.items)
        }
    }
}
