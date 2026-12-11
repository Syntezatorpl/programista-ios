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
    public private(set) var state: LoadState<[ProgramRow]> = .idle
    /// Udogodnienia: liczba programów przed filtrami.
    public private(set) var allCount: Int?
    /// Wybrany wiersz; zostaje po przeładowaniu, jeśli wiersz nadal istnieje.
    public var selectedRowID: String?
    public private(set) var today: CalendarDay
    /// Wczytana lista to transmisje na żywo (wycinek listy transmisji albo wyniki na żywo).
    public private(set) var showsLiveOnly = false
    /// Krok 20: most może dołożyć wcześniejsze programy dzisiejszej ramówki (Teleman.pl ucina
    /// dzisiejszy dzień do trwającego programu) — przycisk „Pokaż wcześniejsze programy”.
    public private(set) var canLoadEarlier = false
    /// Krok 20: wcześniejsze programy są na liście; zostają po „Odśwież” (każde kolejne
    /// wczytanie prosi o całą dobę) do opuszczenia ekranu (model żyje tyle co ekran).
    public private(set) var showsEarlier = false
    /// Krok 20: trwa wczytywanie wcześniejszych programów.
    public private(set) var isLoadingEarlier = false

    private let context: ModelContext
    private let requests = RequestSequence()
    private var loadedFiltersRevision: Int?
    @ObservationIgnored private var loadedLiveRevision: Int?
    @ObservationIgnored private let liveLatch = LiveChannelLatch()

    public init(source: Source, context: ModelContext) {
        self.source = source
        self.context = context
        self.today = context.today()
    }

    /// Krok 18: kanał sportowy z przełącznikiem „Pokaż tylko programy na żywo” (ramówka
    /// Telewizji i Ulubionych, wyniki wyszukiwania typu „Telewizja”); `nil` — bez przełącznika.
    /// Krok 19: według kategorii Sport (`LiveSportChannels`); przełącznik może się pojawić,
    /// gdy lista stacji kategorii dotrze po wejściu na ekran, i potem nie znika (`LiveChannelLatch`).
    public var liveChannel: LiveSportChannel? {
        liveLatch.resolve(Self.liveFilterChannel(for: source, filter: context.liveSportFilter))
    }

    /// Źródło, przy którym może być przełącznik (ramówka Telewizji i Ulubionych, wyniki typu
    /// „Telewizja”) — przy wejściu ponowna próba pobrania listy stacji kategorii Sport po błędzie.
    private static func mayBeLiveChannel(_ source: Source) -> Bool {
        switch source {
        case .schedule(let kind, _, _): return kind == .tv || kind == .favorites
        case .search(_, let source, _): return source.kind == .tv
        case .category, .archive: return false
        }
    }

    /// Kanał z przełącznikiem dla źródła listy (reguła w `LiveSportChannels`). Widok
    /// „wg kategorii” ma własny przełącznik w kategorii Sport, archiwum — żadnego.
    static func liveFilterChannel(for source: Source, filter: LiveSportFilter) -> LiveSportChannel? {
        switch source {
        case .schedule(let kind, let station, _):
            return filter.channel(for: station, kind: kind)
        case .search(_, let source, _):
            return filter.channel(for: source)
        case .category, .archive:
            return nil
        }
    }

    // MARK: filtr na żywo (krok 18)

    /// Przełącznik „Pokaż tylko programy na żywo” na ekranie.
    public var showsLiveToggle: Bool { liveChannel != nil }

    /// Stan przełącznika (wspólny filtr aplikacji).
    public var liveOnly: Bool { showsLiveToggle && context.liveSportFilter.isOn }

    /// Trwa pobieranie listy transmisji.
    public var isLoadingLive: Bool { showsLiveToggle && context.liveSportFilter.isLoading }

    /// Przełącznik: włączenie pobiera listę transmisji, a lista pokazuje tylko pozycje na żywo
    /// z ogłoszeniem „Pobrano transmisje na żywo: N.” albo komunikatem pustej listy;
    /// wyłączenie — „Wyłączono filtr programów sportowych na żywo.” i zwykła lista.
    /// Przy błędzie pobierania przełącznik wraca, a lista zostaje bez zmian.
    public func setLiveOnly(_ enabled: Bool) async {
        guard showsLiveToggle else { return }
        let filter = context.liveSportFilter
        if enabled {
            guard await filter.setOn(true, announcesResult: false) else { return }
            await load(liveToggled: true)
        } else {
            await filter.setOn(false, announcesResult: false)
            await load()
        }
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
        let request = requests.begin()
        state = state.startingLoad()
        let backend = context.backend
        let source = self.source
        let force = context.consumeForceRefresh(forceRefresh)
        let filtersRevision = context.accessibilityFiltersRevision
        let live: LiveSlice? = liveChannel.flatMap { channel in
            context.liveSportFilter.activeList.map { LiveSlice(channel: channel, list: $0) }
        }
        let liveRevision = context.liveSportFilter.revision
        // Krok 20: po „Pokaż wcześniejsze programy” każde kolejne wczytanie (także „Odśwież”)
        // prosi o całą dobę.
        let fullDay = showsEarlier
        let outcome = await context.run(requests, request, startAnnouncement: AnnouncementTexts.loadingPrograms) {
            try await Self.fetch(source, backend: backend, forceRefresh: force, live: live, fullDay: fullDay)
        }
        switch outcome {
        case .superseded(let cancelled):
            if cancelled { state = state.cancellingLoad() }
            return
        case .failure(let error, _):
            state = state.failing(with: error)
            context.announce(.failed(AnnouncementTexts.error(error.message)))
        case .success(let listing, _):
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
    }

    /// Lista na ekranie nie odpowiada filtrowi na żywo (zmienionemu na innym ekranie albo
    /// w innej zakładce, albo lista transmisji jest nowsza).
    var isLiveStale: Bool {
        guard showsLiveToggle else { return false }
        let filter = context.liveSportFilter
        if filter.isActive != showsLiveOnly {
            return true
        }
        return showsLiveOnly && loadedLiveRevision != filter.revision
    }

    /// Identyfikatory wierszy (do `FocusPlanner`).
    /// Krok 18: z przełącznikiem na żywo na początku — zmiana listy po jego przełączeniu
    /// nie przenosi z niego fokusu.
    /// Krok 20: z przyciskiem „Pokaż wcześniejsze programy” przed wierszami — gdy znika po
    /// użyciu, fokus idzie na wiersz z modelu (najbliższy wcześniejszy program).
    public var rowFocusIDs: [String] {
        var ids = rows.map(\.id)
        if showsEarlierButton {
            ids.insert(Self.earlierButtonFocusID, at: 0)
        }
        return showsLiveToggle ? [LiveSportChannels.toggleFocusID] + ids : ids
    }

    // MARK: wcześniejsze programy (krok 20)

    /// Identyfikator fokusu przycisku „Pokaż wcześniejsze programy”.
    public static let earlierButtonFocusID = "wczesniejsze-programy"

    /// Przycisk „Pokaż wcześniejsze programy” na górze listy: dzisiejsza ramówka, którą
    /// dostawca ucina (most: `can_load_earlier`), wczytana, bez filtra na żywo (wycinek listy
    /// transmisji ma już całą dobę) i jeszcze bez wcześniejszych programów.
    public var showsEarlierButton: Bool {
        canLoadEarlier && !showsEarlier && !showsLiveOnly && !rows.isEmpty
    }

    /// „Pokaż wcześniejsze programy”: cała doba od mostu; wcześniejsze programy nad
    /// dotychczasowymi, ogłoszenie z ich liczbą („Wczytano wcześniejsze programy: 12.”) albo
    /// „Brak wcześniejszych programów.”, fokus na najbliższym wcześniejszym programie (wiersz
    /// tuż nad dotychczas pierwszym — przesuwanie w lewo cofa w czasie), przycisk znika.
    /// Przy błędzie przycisk zostaje, a błąd jest ogłaszany (lista bez zmian).
    public func loadEarlier() async {
        guard showsEarlierButton, !isLoadingEarlier else { return }
        let previousFirst = rows.first?.id
        isLoadingEarlier = true
        defer { isLoadingEarlier = false }
        let request = requests.begin()
        let backend = context.backend
        let source = self.source
        let outcome = await context.run(requests, request, startAnnouncement: UIText.loadingEarlierPrograms) {
            try await Self.fetch(source, backend: backend, forceRefresh: false, fullDay: true)
        }
        switch outcome {
        case .superseded:
            return
        case .failure(let error, _):
            context.announce(.failed(AnnouncementTexts.error(error.message)))
        case .success(let listing, _):
            showsEarlier = true
            canLoadEarlier = listing.canLoadEarlier
            let rows = ProgramRow.makeRows(listing.items, style: rowStyle)
            let earlier = min(listing.earlierCount, rows.count)
            guard !rows.isEmpty else {
                state = .empty(message: emptyText)
                context.announce(.finished(emptyText))
                return
            }
            // Fokus: wiersz tuż nad dotychczas pierwszym (bez wcześniejszych — dotychczas pierwszy).
            if earlier > 0 {
                selectedRowID = rows[earlier - 1].id
            } else if let previousFirst, rows.contains(where: { $0.id == previousFirst }) {
                selectedRowID = previousFirst
            }
            // `focusSettleToken` zawiera `showsEarlier`, a przycisk znika spod fokusu, więc
            // `FocusPlanner` przenosi fokus na wiersz z modelu (`selectedRowID`).
            state = .loaded(rows)
            context.announce(.finished(
                earlier > 0 ? UIText.earlierProgramsLoaded(earlier) : UIText.noEarlierPrograms
            ))
        }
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
            // Krok 18: filtr na żywo zmieniony gdzie indziej (wspólny dla aplikacji).
            await load()
        } else {
            await reloadIfFiltersChanged()
        }
    }

    /// Wczytuje listę ponownie, jeśli od ostatniego wczytania zmieniły się filtry
    /// udogodnień (dotyczy tylko rodzaju `tv_accessibility`).
    public func reloadIfFiltersChanged() async {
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
            // Krok 18: pozycja z listy transmisji Teleman.pl — opis jak w kategorii Sport
            // z filtrem na żywo (`category_details`).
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

    private var emptyText: String {
        if case .archive = source {
            return UIText.noData
        }
        return UIText.noPrograms
    }

    struct Listing: Sendable {
        var items: [ScheduleItem]
        var emptyMessage: String?
        var allCount: Int?
        /// Krok 20.
        var canLoadEarlier = false
        var earlierCount = 0
    }

    /// Kanał sportowy i lista transmisji w chwili wczytania (krok 18).
    struct LiveSlice: Sendable {
        let channel: LiveSportChannel
        let list: LiveSport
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
                let items = result.items.filter { live.list.isLive($0, on: live.channel) }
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

/// Szczegóły programu: najpierw skrót, potem pełny opis z sieci (PLAN.md, sekcja 5).
@MainActor
@Observable
public final class ProgramDetailsModel {
    public enum Source: Hashable, Sendable {
        case schedule(kind: ScheduleKind, item: ScheduleItem)
        case category(item: ScheduleItem)
        case search(item: ScheduleItem)
        /// Archiwum nie ma metody szczegółów: opis jest w pozycji (`details_text`).
        case archive(item: ScheduleItem)
        case nowTv(item: NowTvItem)
    }

    public let source: Source
    /// Tekst panelu szczegółów.
    public private(set) var text: String
    public private(set) var state: LoadState<String>
    /// Tytuł programu.
    public let titleText: String
    public let stationName: String
    /// „od 19:30 do 20:05” albo pusty tekst.
    public let timeRangeText: String
    /// Etykieta dnia (brak w „Teraz w TV”).
    public let dayText: String?
    /// „audiodeskrypcja, napisy” albo brak.
    public let featuresText: String?
    /// Rodzaj programu albo brak.
    public let subtitleText: String?

    private let context: ModelContext
    private let requests = RequestSequence()

    public init(source: Source, context: ModelContext) {
        self.source = source
        self.context = context
        let today = context.today()
        switch source {
        case .schedule(_, let item), .category(let item), .search(let item), .archive(let item):
            let isArchive: Bool
            if case .archive = source { isArchive = true } else { isArchive = false }
            titleText = VoiceOverLabels.displayTitle(isArchive ? (VoiceOverLabels.cleaned(item.displayTitle) ?? item.title) : item.title)
            stationName = item.source.name
            timeRangeText = VoiceOverLabels.timeRange(start: item.start, end: item.end)
            dayText = DayLabels.label(for: item.day, today: today)
            featuresText = item.accessibility.isEmpty ? nil : VoiceOverLabels.featureList(item.accessibility)
            subtitleText = isArchive ? nil : VoiceOverLabels.cleaned(item.subtitle)
            if isArchive {
                let details = VoiceOverLabels.cleaned(item.detailsText) == nil ? UIText.noDetails : (item.detailsText ?? "")
                text = details
                state = .loaded(details)
            } else {
                text = VoiceOverLabels.cleaned(item.detailsSummary) == nil ? UIText.loadingDetails : (item.detailsSummary ?? "")
                state = .idle
            }
        case .nowTv(let item):
            titleText = VoiceOverLabels.displayTitle(item.title)
            stationName = item.source.name
            timeRangeText = VoiceOverLabels.timeRange(start: item.start, end: item.end)
            dayText = nil
            featuresText = nil
            subtitleText = VoiceOverLabels.cleaned(item.subtitle)
            if item.detailsRef == nil {
                text = item.summary
                state = .loaded(item.summary)
            } else {
                text = UIText.nowTvDetailsLoading(summary: item.summary)
                state = .idle
            }
        }
    }

    /// Nagłówek ekranu szczegółów jako jeden element: tytuł, stacja, dzień, czas, rodzaj, udogodnienia.
    public var headerAccessibilityLabel: String {
        var parts = [titleText, stationName]
        if let dayText { parts.append(dayText) }
        if !timeRangeText.isEmpty { parts.append(timeRangeText) }
        if let subtitleText, subtitleText.lowercased() != titleText.lowercased() { parts.append(subtitleText) }
        if let featuresText { parts.append(featuresText) }
        return parts.joined(separator: ", ")
    }

    /// Czy ekran pobiera pełny opis (archiwum i „Teraz w TV” bez odnośnika — nie).
    public var needsLoading: Bool {
        switch source {
        case .archive: return false
        case .nowTv(let item): return item.detailsRef != nil
        default: return true
        }
    }

    /// Pobranie pełnego opisu przy pierwszym pojawieniu się ekranu.
    public func loadIfNeeded() async {
        guard needsLoading, state.phase == .idle else { return }
        await load()
    }

    public func load(forceRefresh: Bool = false) async {
        guard needsLoading else { return }
        let request = requests.begin()
        state = state.startingLoad()
        let backend = context.backend
        let source = self.source
        let outcome = await context.run(requests, request, startAnnouncement: AnnouncementTexts.loadingDetails) {
            try await Self.fetch(source, backend: backend, forceRefresh: forceRefresh)
        }
        switch outcome {
        case .superseded(let cancelled):
            if cancelled { state = state.cancellingLoad() }
            return
        case .success(let fetched, let startAnnounced):
            text = resolvedText(fetched)
            state = .loaded(text)
            if startAnnounced {
                context.announce(.finished(AnnouncementTexts.detailsLoaded))
            }
        case .failure(let error, _):
            text = failureText(error.message)
            state = .failed(error, previous: nil)
            context.announce(.failed(AnnouncementTexts.error(error.message)))
        }
    }

    private var summary: String? {
        switch source {
        case .schedule(_, let item), .category(let item), .search(let item), .archive(let item):
            return VoiceOverLabels.cleaned(item.detailsSummary) == nil ? nil : item.detailsSummary
        case .nowTv(let item):
            return item.summary
        }
    }

    private func resolvedText(_ fetched: String) -> String {
        if VoiceOverLabels.cleaned(fetched) != nil {
            return fetched
        }
        // Pusty opis: zostaje skrót albo tytuł (kontrakt, `get_details`).
        switch source {
        case .search:
            return summary ?? UIText.noDetails
        default:
            return summary ?? titleText
        }
    }

    private func failureText(_ message: String) -> String {
        if case .nowTv(let item) = source {
            return UIText.nowTvDetailsError(summary: item.summary, message: message)
        }
        if let summary {
            return "\(summary)\n\n\(UIText.errorDetails(message))"
        }
        return UIText.errorDetails(message)
    }

    nonisolated static func fetch(_ source: Source, backend: any Backend, forceRefresh: Bool) async throws -> String {
        switch source {
        case .schedule(let kind, let item):
            return try await backend.details(kind: kind, item: item, forceRefresh: forceRefresh).text
        case .category(let item):
            return try await backend.categoryDetails(item: item, forceRefresh: forceRefresh).text
        case .search(let item):
            return try await backend.searchDetails(item: item).text
        case .archive(let item):
            return item.detailsText ?? ""
        case .nowTv(let item):
            return try await backend.nowTvDetails(item: item, forceRefresh: forceRefresh).text
        }
    }
}
