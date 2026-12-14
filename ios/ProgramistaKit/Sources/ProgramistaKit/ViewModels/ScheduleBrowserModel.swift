import Foundation
import Observation

/// Przeglądarka ramówek wspólna dla zakładek Telewizja, Programy TV z udogodnieniami,
/// Radio i Ulubione: stacje → dni → programy → szczegóły (widok „wg kanałów”) albo
/// dni → stacje → programy → szczegóły („wg dni”), filtr stacji, odświeżanie zwykłe
/// i wymuszone, ulubione. Odpowiednik `BaseScheduleTab` i pochodnych desktopu.
@MainActor
@Observable
public final class ScheduleBrowserModel {
    public enum ViewMode: String, CaseIterable, Hashable, Sendable {
        case byChannel
        case byDay
        /// Tylko Telewizja (desktop: `TvTab`, trzecia pozycja „Widok:”). Listę kategorii
        /// pokazuje `CategoryBrowserModel` (krok 8); w tym trybie przeglądarka nie ogłasza
        /// swoich list.
        case byCategory

        /// „wg kanałów”, „wg dni”, „wg kategorii”.
        public var title: String {
            switch self {
            case .byChannel: return UIText.byChannel
            case .byDay: return UIText.byDay
            case .byCategory: return UIText.byCategory
            }
        }
    }

    /// Stan ogłoszenia zakończenia listy, które jest jeszcze w drodze: żądanie zastępujące
    /// (np. ponowne wczytanie po sprawdzeniu dostawców przy starcie) przejmuje je, żeby
    /// użytkownik usłyszał wynik dokładnie raz, a start — najwyżej raz.
    struct PendingAnnouncement: Equatable {
        var pending = false
        var startAnnounced = false
    }

    public let kind: ScheduleKind
    public var viewMode: ViewMode = .byChannel
    /// Pole „Filtr stacji” (Telewizja i Radio).
    public var stationFilter = ""
    public private(set) var stations: LoadState<[Station]> = .idle
    public private(set) var days: LoadState<[CalendarDay]> = .idle
    public private(set) var today: CalendarDay
    /// Udogodnienia: indeks, z którego pochodzą listy.
    public private(set) var accessibilityIndex: A11yIndexSummary?
    public var selectedStationID: StationID?
    public var selectedDay: CalendarDay?
    /// Krok 28: most ma minione dni do dołożenia (`can_load_earlier` z `list_days`).
    public private(set) var canLoadEarlierDays = false
    /// Krok 28: lista dni zawiera minione dni (po „Pokaż wcześniejsze dni”; zostaje po
    /// „Odśwież” i po zmianie danych).
    public private(set) var showsPastDays = false
    /// Krok 28: trwa wczytywanie minionych dni.
    public private(set) var isLoadingEarlierDays = false

    private let context: ModelContext
    private let stationRequests = RequestSequence()
    private let dayRequests = RequestSequence()
    private var loadedFavoritesRevision = 0
    private var loadedDataRevision = 0
    @ObservationIgnored private var stationsAnnouncement = PendingAnnouncement()
    @ObservationIgnored private var daysAnnouncement = PendingAnnouncement()

    public init(kind: ScheduleKind, context: ModelContext) {
        self.kind = kind
        self.context = context
        self.today = context.today()
        self.loadedFavoritesRevision = context.favoritesRevision
        self.loadedDataRevision = context.dataRevision
    }

    public var title: String { UIText.tabTitle(kind) }

    /// Ulubione można zmieniać w zakładkach Telewizja i Radio.
    public var supportsFavorites: Bool { kind.favoriteKind != nil }

    /// Desktop ma filtr stacji w zakładkach Telewizja i Radio (`_supports_source_filter`).
    public var supportsStationFilter: Bool { kind.favoriteKind != nil }

    /// Pozycje wyboru „Widok:” — jak desktop: „wg kategorii” tylko w Telewizji.
    public var availableViewModes: [ViewMode] {
        kind == .tv ? [.byChannel, .byDay, .byCategory] : [.byChannel, .byDay]
    }

    /// Wczytanie przy pojawieniu się ekranu: pierwsze wczytanie list albo — gdy już były —
    /// `refreshIfNeeded()`. Po błędzie listy nie są wczytywane same (służy do tego
    /// „Spróbuj ponownie”).
    public func loadIfNeeded() async {
        if stations.phase == .idle && days.phase == .idle {
            await load()
        } else {
            await refreshIfNeeded()
        }
    }

    /// Fokus VoiceOver po przeładowaniu listy bieżącego widoku: wybrana stacja albo dzień,
    /// a bez nich pierwszy wiersz (identyfikatory jak w `stationRowFocusID`/`dayRowFocusID`).
    public var preferredFocusRowID: String? {
        switch viewMode {
        case .byChannel:
            let rows = stationRows
            if let selectedStationID, rows.contains(where: { $0.id == selectedStationID }) {
                return Self.focusID(selectedStationID)
            }
            return rows.first.map { Self.focusID($0.id) }
        case .byDay:
            let list = days.value ?? []
            if let selectedDay, list.contains(selectedDay) {
                return Self.focusID(selectedDay)
            }
            if let first = list.first {
                return Self.focusID(first)
            }
            // Pusta lista dni z przyciskiem „Pokaż wcześniejsze dni” — przycisk.
            return showsEarlierDaysButton ? EarlierDays.buttonFocusID : nil
        case .byCategory:
            return nil
        }
    }

    /// Identyfikatory wierszy bieżącego widoku (do `FocusPlanner`); w widoku „wg dni”
    /// z przyciskiem „Pokaż wcześniejsze dni” przed dniami.
    public var visibleRowFocusIDs: [String] {
        switch viewMode {
        case .byChannel: return stationRows.map { Self.focusID($0.id) }
        case .byDay: return EarlierDays.focusIDs((days.value ?? []).map(Self.focusID), showsButton: showsEarlierDaysButton)
        case .byCategory: return []
        }
    }

    /// Zmienia się przy każdej zmianie list, po której trzeba sprawdzić fokus (także po
    /// wczytaniu minionych dni).
    public var focusSettleToken: String {
        "\(viewMode.rawValue)|\(stations.phase)|\(days.phase)|\(showsPastDays)"
    }

    // MARK: wcześniejsze dni

    /// Przycisk „Pokaż wcześniejsze dni” na początku listy dni (widok „wg dni”): most ma minione
    /// dni, lista jest wczytana (także pusta) i jeszcze ich nie pokazuje.
    public var showsEarlierDaysButton: Bool {
        viewMode == .byDay && canLoadEarlierDays && !showsPastDays && (days.phase == .loaded || days.phase == .empty)
    }

    /// „Pokaż wcześniejsze dni” (`EarlierDays`): lista dni z minionymi dniami od mostu.
    public func loadEarlierDays() async {
        guard showsEarlierDaysButton, !isLoadingEarlierDays else { return }
        isLoadingEarlierDays = true
        defer { isLoadingEarlierDays = false }
        daysAnnouncement = PendingAnnouncement()
        let backend = context.backend
        let kind = self.kind
        await EarlierDays.load(
            previous: days.value ?? [], context: context, requests: dayRequests, days: \DayList.days,
            fetch: { try await backend.listDays(kind: kind, forceRefresh: false, pastDays: true) }
        ) { list, focusDay in
            showsPastDays = true
            canLoadEarlierDays = false
            today = list.today
            accessibilityIndex = list.a11yIndex ?? accessibilityIndex
            selectedDay = focusDay
            days = list.days.isEmpty ? .empty(message: UIText.noDays) : .loaded(list.days)
        }
    }

    /// Tekstowy identyfikator wiersza stacji (fokus, testy interfejsu).
    public nonisolated static func focusID(_ station: StationID) -> String {
        "stacja:\(station.providerId)/\(station.sourceId)"
    }

    /// Tekstowy identyfikator wiersza dnia (fokus, testy interfejsu).
    public nonisolated static func focusID(_ day: CalendarDay) -> String {
        "dzien:\(day.iso)"
    }

    /// Listy udogodnień wymagają analizy (błąd `a11y_index_not_ready`).
    public var needsAccessibilityAnalysis: Bool {
        stations.error?.code == .a11yIndexNotReady || days.error?.code == .a11yIndexNotReady
    }

    public var filteredStations: [Station] {
        let all = stations.value ?? []
        return supportsStationFilter ? StationFilter.apply(stationFilter, to: all) : all
    }

    public var stationRows: [StationRow] {
        filteredStations.map { StationRow(station: $0, supportsFavorites: supportsFavorites) }
    }

    public var dayRows: [DayRow] {
        (days.value ?? []).map { DayRow(day: $0, today: today) }
    }

    /// Zakładka Ulubione: sekcje Radio i Telewizja w kolejności mostu (najpierw radio),
    /// wiersze bez prefiksu rodzaju (`FavoriteRows.sections`, krok 17).
    public var favoriteSections: [FavoriteSection] {
        FavoriteRows.sections(stations.value ?? [])
    }

    /// Wczytuje stacje i dni (desktop: `refresh_all`). Ogłasza wynik listy bieżącego widoku.
    public func load(forceRefresh: Bool = false, announce: Bool = true) async {
        let force = context.consumeForceRefresh(forceRefresh)
        loadedDataRevision = context.dataRevision
        let announceStations = announce && viewMode == .byChannel
        let announceDays = announce && viewMode == .byDay
        async let stationsLoaded: Void = loadStations(forceRefresh: force, announce: announceStations)
        async let daysLoaded: Void = loadDays(forceRefresh: force, announce: announceDays)
        _ = await (stationsLoaded, daysLoaded)
    }

    /// Po aktualizacji dostawców albo wyczyszczeniu cache — wczytuje listy od nowa;
    /// po zmianie ulubionych — odświeża stan ulubionych. Wołane przy pojawieniu się ekranu.
    public func refreshIfNeeded() async {
        if loadedDataRevision != context.dataRevision {
            await load(announce: false)
            return
        }
        if loadedFavoritesRevision != context.favoritesRevision {
            await syncFavorites()
        }
    }

    func loadStations(forceRefresh: Bool, announce: Bool) async {
        let backend = context.backend
        let kind = self.kind
        let favoritesRevision = context.favoritesRevision
        guard let loaded = await loadList(
            \.stations, announcement: .stations, requests: stationRequests,
            announce: announce, startText: AnnouncementTexts.loadingStations, {
                try await backend.listSources(kind: kind, forceRefresh: forceRefresh)
            }
        ) else {
            return
        }
        let list = loaded.value
        loadedFavoritesRevision = favoritesRevision
        accessibilityIndex = list.a11yIndex ?? accessibilityIndex
        applyStations(list.sources)
        if loaded.announcing {
            context.announce(.finished(AnnouncementTexts.loaded(list.sources.count, .station, emptyText: emptyStationsText)))
        }
    }

    func loadDays(forceRefresh: Bool, announce: Bool) async {
        let backend = context.backend
        let kind = self.kind
        let pastDays = showsPastDays
        guard let loaded = await loadList(
            \.days, announcement: .days, requests: dayRequests,
            announce: announce, startText: AnnouncementTexts.loadingDays, {
                try await backend.listDays(kind: kind, forceRefresh: forceRefresh, pastDays: pastDays)
            }
        ) else {
            return
        }
        let list = loaded.value
        today = list.today
        accessibilityIndex = list.a11yIndex ?? accessibilityIndex
        canLoadEarlierDays = list.canLoadEarlier ?? false
        days = list.days.isEmpty ? .empty(message: UIText.noDays) : .loaded(list.days)
        if let selectedDay, !list.days.contains(selectedDay) {
            self.selectedDay = nil
        }
        if loaded.announcing {
            context.announce(.finished(AnnouncementTexts.loaded(list.days.count, .day, emptyText: UIText.noDays)))
        }
    }

    /// Wczytanie listy stacji albo dni. Żądanie zastępujące (np. ponowne wczytanie po
    /// sprawdzeniu dostawców przy starcie) przejmuje ogłoszenie tego, które zastępuje, żeby
    /// użytkownik usłyszał wynik dokładnie raz, a start — najwyżej raz. Zwraca odpowiedź
    /// i to, czy ogłosić wynik; `nil` — odpowiedź nieaktualna albo błąd (stan już ustawiony).
    private func loadList<Shown: Sendable, Value: Sendable>(
        _ state: ReferenceWritableKeyPath<ScheduleBrowserModel, LoadState<Shown>>,
        announcement: ListAnnouncement,
        requests: RequestSequence,
        announce: Bool,
        startText: String,
        _ fetch: @escaping @Sendable () async throws -> Value
    ) async -> (value: Value, announcing: Bool)? {
        let request = requests.begin()
        self[keyPath: state] = self[keyPath: state].startingLoad()
        let inherited = self[announcement]
        let announcing = announce || inherited.pending
        self[announcement] = PendingAnnouncement(pending: announcing, startAnnounced: inherited.startAnnounced)
        let outcome = await context.run(
            requests, request, startAnnouncement: announcing && !inherited.startAnnounced ? startText : nil,
            onStartAnnounced: { [weak self] in self?[announcement].startAnnounced = true },
            fetch
        )
        switch outcome {
        case .superseded(let cancelled):
            if cancelled {
                self[keyPath: state] = self[keyPath: state].cancellingLoad()
                self[announcement] = PendingAnnouncement()
            }
            return nil
        case .failure(let error, _):
            self[announcement] = PendingAnnouncement()
            self[keyPath: state] = self[keyPath: state].failing(with: error)
            if announcing {
                context.announce(.failed(AnnouncementTexts.error(error.message)))
            }
            return nil
        case .success(let value, _):
            self[announcement] = PendingAnnouncement()
            return (value, announcing)
        }
    }

    private enum ListAnnouncement: Sendable {
        case stations, days
    }

    private subscript(announcement: ListAnnouncement) -> PendingAnnouncement {
        get { announcement == .stations ? stationsAnnouncement : daysAnnouncement }
        set {
            switch announcement {
            case .stations: stationsAnnouncement = newValue
            case .days: daysAnnouncement = newValue
            }
        }
    }

    /// Dodaje stację do ulubionych albo ją z nich usuwa (Telewizja, Radio).
    public func toggleFavorite(_ station: Station) async {
        guard supportsFavorites else { return }
        guard let change = await FavoriteActions.toggle(station, kind: kind, context: context) else { return }
        setFavoriteFlag(station.id, change.isFavorite)
        loadedFavoritesRevision = context.favoritesRevision
    }

    /// Usuwa stację z zakładki Ulubione (przesunięcie i akcja VoiceOver, menu kontekstowe,
    /// tryb edycji).
    public func removeFavorite(_ station: Station) async {
        guard kind == .favorites else { return }
        guard await FavoriteActions.remove(station, kind: .favorites, context: context) != nil else { return }
        let remaining = (stations.value ?? []).filter { $0.id != station.id }
        applyStations(remaining)
        loadedFavoritesRevision = context.favoritesRevision
        // Dni ulubionych to suma dni stacji (reguła 4) — po usunięciu mogą się zmienić.
        await loadDays(forceRefresh: false, announce: false)
    }

    /// Uzgadnia stan ulubionych z mostem po zmianie w innej zakładce.
    public func syncFavorites() async {
        let revision = context.favoritesRevision
        if kind == .favorites {
            await load(announce: false)
            return
        }
        guard let favoriteKind = kind.favoriteKind, let current = stations.value else {
            loadedFavoritesRevision = revision
            return
        }
        do {
            let list = try await context.backend.favoritesList()
            let ids = Set(list.favorites.filter { $0.kind == favoriteKind }.map(\.stationID))
            applyStations(current.map { $0.markedFavorite(ids.contains($0.id)) })
            loadedFavoritesRevision = revision
        } catch {
            // Stan ulubionych zostaje; kolejne wejście na ekran spróbuje ponownie.
        }
    }

    public func makeStationDays(for station: Station) -> StationDaysModel {
        StationDaysModel(kind: kind, station: station, context: context)
    }

    public func makeDayStations(for day: CalendarDay) -> DayStationsModel {
        DayStationsModel(kind: kind, day: day, context: context)
    }

    public func makeProgramList(station: Station, day: CalendarDay) -> ProgramListModel {
        ProgramListModel(source: .schedule(kind: kind, station: station, day: day), context: context)
    }

    private var emptyStationsText: String {
        kind == .favorites ? UIText.noFavorites : UIText.noStations
    }

    private func applyStations(_ list: [Station]) {
        stations = list.isEmpty ? .empty(message: emptyStationsText) : .loaded(list)
        if let selectedStationID, !list.contains(where: { $0.id == selectedStationID }) {
            self.selectedStationID = nil
        }
    }

    private func setFavoriteFlag(_ id: StationID, _ isFavorite: Bool) {
        guard let current = stations.value else { return }
        applyStations(current.markingFavorite(id, isFavorite))
    }
}
