import Foundation
import Observation

// MARK: - Teraz w TV

/// Krok 8: ekran „Teraz w TV” — wczytanie przy pierwszym wejściu i fokus VoiceOver.
extension NowTvModel {
    /// Identyfikator nagłówka sekcji „Teraz” albo „Za chwilę” (fokus, testy interfejsu).
    public nonisolated static func headerFocusID(current: Bool) -> String {
        current ? "teraz:naglowek-teraz" : "teraz:naglowek-za-chwile"
    }

    /// Identyfikator wiersza: „teraz:teleman/TVP-1|19:30|Wiadomości|0”.
    public nonisolated static func focusID(_ row: NowTvRow) -> String {
        "teraz:\(row.id)"
    }

    /// Pierwsze wczytanie przy pojawieniu się ekranu bez wymuszenia (desktop: `start_loading`);
    /// powrót ze szczegółów nie wczytuje ponownie.
    public func loadIfNeeded() async {
        guard state.phase == .idle else { return }
        await load()
    }

    /// Kolejność fokusu: nagłówek „Teraz”, jego wiersze, nagłówek „Za chwilę”, jego wiersze.
    public var focusIDs: [String] {
        var ids: [String] = []
        let current = currentRows
        if !current.isEmpty {
            ids.append(NowTvModel.headerFocusID(current: true))
            ids += current.map { NowTvModel.focusID($0) }
        }
        let upcoming = upcomingRows
        if !upcoming.isEmpty {
            ids.append(NowTvModel.headerFocusID(current: false))
            ids += upcoming.map { NowTvModel.focusID($0) }
        }
        return ids
    }

    /// Fokus po wejściu i po odświeżeniu: odwiedzony program, a bez niego nagłówek pierwszej
    /// sekcji — wiersz nie powtarza statusu („Teraz”), więc słuchacz zaczyna od
    /// „Teraz, 2 programy” (desktop czyta kolumnę „Status” z każdym wierszem).
    public var preferredFocusID: String? {
        if let selectedRowID, let row = rows.first(where: { $0.id == selectedRowID }) {
            return NowTvModel.focusID(row)
        }
        if !currentRows.isEmpty {
            return NowTvModel.headerFocusID(current: true)
        }
        if !upcomingRows.isEmpty {
            return NowTvModel.headerFocusID(current: false)
        }
        return nil
    }

    /// Zmienia się przy każdej zmianie listy (dla `FocusPlanner`).
    public var focusSettleToken: String {
        "\(state.phase)|" + rows.map(\.id).joined(separator: ",")
    }
}

/// Krok 8: kolumny wiersza „Teraz w TV” na ekranie (VoiceOver czyta `accessibilityLabel`).
extension NowTvRow {
    /// Kolumny „Od” i „Do”: „19:30–20:05”.
    public var timeColumnText: String {
        NowTvText.timeColumn(start: item.start, end: item.end)
    }

    /// Kolumna „Stacja”.
    public var stationText: String { item.source.name }

    /// Kolumna „Tytuł” (bez tytułu: „bez tytułu”).
    public var titleText: String { VoiceOverLabels.displayTitle(item.title) }

    /// Kolumna „Rodzaj lub opis”, jeśli różni się od tytułu.
    public var subtitleText: String? {
        guard let subtitle = VoiceOverLabels.cleaned(item.subtitle),
              subtitle.lowercased() != titleText.lowercased()
        else {
            return nil
        }
        return subtitle
    }
}

// MARK: - wg kategorii

/// Krok 8: widok „wg kategorii” Telewizji (desktop: `TvTab`, „Widok: wg kategorii”):
/// kategorie na ekranie głównym zakładki → stacje kategorii (w kategorii Sport z
/// przełącznikiem „Pokaż tylko programy na żywo”) → dni → programy → szczegóły.
///
/// Listy liczy `CategoryBrowserModel` (krok 5). Ten model dokłada to, czego potrzebują
/// ekrany: listy dla filtru stacji podanego przez ekran (na liście kategorii — pole „Filtr
/// stacji” zakładki, na ekranie stacji kategorii — jego kopia startowa, jak stacje dnia
/// w widoku „wg dni”), stan ulubionych zgodny z innymi zakładkami (lista kategorii
/// nie jest wczytywana ponownie po każdej zmianie ulubionych), wczytanie przy pierwszym
/// wejściu i ponowne po aktualizacji dostawców albo wyczyszczeniu cache.
@MainActor
@Observable
public final class CategoryScreensModel {
    public let categories: CategoryBrowserModel
    let context: ModelContext
    /// Ulubione zmienione w tym widoku albo w innej zakładce po wczytaniu kategorii.
    private var favoriteOverrides: [StationID: Bool] = [:]
    private var loadedFavoritesRevision: Int
    private var loadedDataRevision: Int

    public init(context: ModelContext) {
        self.context = context
        self.categories = CategoryBrowserModel(context: context)
        self.loadedFavoritesRevision = context.favoritesRevision
        self.loadedDataRevision = context.dataRevision
    }

    /// Identyfikator wiersza kategorii (testy interfejsu): „kategoria:sport”.
    public nonisolated static func focusID(_ row: CategoryRow) -> String {
        "kategoria:\(row.id)"
    }

    /// Identyfikator przełącznika „Pokaż tylko programy na żywo” (fokus, testy).
    public nonisolated static var liveToggleFocusID: String { "kategoria:na-zywo" }

    public func category(id: String) -> TvCategory? {
        categories.categories.first { $0.id == id }
    }

    /// Wiersze kategorii po filtrze stacji zakładki: „Sportowe, 2 stacje”; kategorie bez
    /// pasujących stacji są ukryte (jak desktop).
    public func categoryRows(filter: String) -> [CategoryRow] {
        categories.categories.compactMap { category in
            let count = stations(in: category, filter: filter).count
            if count == 0, !StationFilter.normalized(filter).isEmpty {
                return nil
            }
            return CategoryRow(category: category, stationCount: count)
        }
    }

    /// Stacje kategorii po filtrze; w Sporcie z filtrem na żywo — stacje z transmisjami.
    /// Stan ulubionych według ostatniej zmiany.
    public func stations(in category: TvCategory, filter: String) -> [Station] {
        let base = categories.isLiveActive(in: category)
            ? (categories.liveSport.value?.sources ?? [])
            : category.sources
        return StationFilter.apply(filter, to: base).map { applyingFavorite($0) }
    }

    /// Wiersze stacji z akcją ulubionych („TVP 1, ulubiona”; „Dodaj do ulubionych”).
    public func stationRows(in category: TvCategory, filter: String) -> [StationRow] {
        stations(in: category, filter: filter).map { StationRow(station: $0, supportsFavorites: true) }
    }

    /// Komunikat pustej listy stacji kategorii: brak transmisji na żywo (Sport z filtrem)
    /// albo brak stacji pasujących do filtru.
    public func emptyStationsText(in category: TvCategory) -> String {
        if categories.isLiveActive(in: category) {
            return categories.liveSport.value?.emptyMessage ?? CategoryText.noLiveBroadcasts
        }
        return UIText.noStations
    }

    /// Wczytanie przy pierwszym pojawieniu się listy kategorii; potem tylko po zmianach
    /// danych albo ulubionych (`refreshIfNeeded()`).
    public func loadIfNeeded() async {
        if categories.state.phase == .idle {
            await load()
        } else {
            await refreshIfNeeded()
        }
    }

    /// Kategorie (i transmisje na żywo, gdy filtr jest włączony a odświeżenie wymuszone)
    /// od nowa. Ogłoszenia daje `CategoryBrowserModel`.
    public func load(forceRefresh: Bool = false) async {
        loadedDataRevision = context.dataRevision
        let revision = context.favoritesRevision
        await categories.load(forceRefresh: forceRefresh)
        let phase = categories.state.phase
        if phase == .loaded || phase == .empty {
            // Świeża lista ma `is_favorite` z mostu.
            favoriteOverrides = [:]
            loadedFavoritesRevision = revision
        }
    }

    /// Po aktualizacji dostawców albo wyczyszczeniu cache — kategorie od nowa; po zmianie
    /// ulubionych w innej zakładce — stan ulubionych z mostu.
    public func refreshIfNeeded() async {
        guard categories.state.phase != .idle else { return }
        if loadedDataRevision != context.dataRevision {
            await load()
            return
        }
        if loadedFavoritesRevision != context.favoritesRevision {
            await syncFavorites()
        }
    }

    /// Przeglądarka Telewizji zaczęła wczytywać listy, gdy na ekranie jest widok „wg kategorii”
    /// („Odśwież”, pociągnięcie, polecenie menu albo ciche wczytanie po zmianie danych):
    /// kategorie też od nowa. Po zmianie danych — zwykłe wczytanie (po wyczyszczeniu cache
    /// i tak z pominięciem cache), inaczej — wymuszone, jak `TvTab.refresh` desktopu.
    public func browserReloadStarted() async {
        guard categories.state.phase != .idle else { return }
        await load(forceRefresh: loadedDataRevision == context.dataRevision)
    }

    /// Dodaje stację do ulubionych albo ją z nich usuwa (rodzaj `tv`, jak desktop).
    public func toggleFavorite(_ station: Station) async {
        guard let change = await FavoriteActions.toggle(station, kind: .tv, context: context) else { return }
        favoriteOverrides[station.id] = change.isFavorite
        loadedFavoritesRevision = context.favoritesRevision
    }

    /// Uzgadnia stan ulubionych z mostem (`favorites_list`).
    public func syncFavorites() async {
        let revision = context.favoritesRevision
        do {
            let list = try await context.backend.favoritesList()
            let ids = Set(list.favorites.filter { $0.kind == .tv }.map(\.stationID))
            var overrides: [StationID: Bool] = [:]
            for category in categories.categories {
                for station in category.sources {
                    overrides[station.id] = ids.contains(station.id)
                }
            }
            for station in categories.liveSport.value?.sources ?? [] {
                overrides[station.id] = ids.contains(station.id)
            }
            favoriteOverrides = overrides
            loadedFavoritesRevision = revision
        } catch {
            // Stan ulubionych zostaje; kolejne wejście na ekran spróbuje ponownie.
        }
    }

    /// Ekran stacji kategorii.
    public func makeStations(category: TvCategory) -> CategoryStationsModel {
        CategoryStationsModel(category: category, screens: self)
    }

    private func applyingFavorite(_ station: Station) -> Station {
        guard let flag = favoriteOverrides[station.id] else { return station }
        var copy = station
        copy.isFavorite = flag
        return copy
    }
}

/// Model widoku „wg kategorii” Telewizji: jeden na przeglądarkę zakładki, żeby kategorie
/// i stan przełącznika „na żywo” przetrwały zmianę widoku (desktop pamięta wczytane
/// kategorie i stan pola wyboru). Treść trybu jest częścią listy ekranu głównego, więc
/// znika z niej przy przełączeniu widoku — model trzymany jest tutaj, nie w widoku.
@MainActor
public enum CategoryScreensRegistry {
    private struct Entry {
        weak var browser: ScheduleBrowserModel?
        let model: CategoryScreensModel
    }

    private static var entries: [ObjectIdentifier: Entry] = [:]

    public static func model(for browser: ScheduleBrowserModel, context: ModelContext) -> CategoryScreensModel {
        let key = ObjectIdentifier(browser)
        if let entry = entries[key], entry.browser === browser {
            return entry.model
        }
        entries = entries.filter { $0.value.browser != nil }
        let model = CategoryScreensModel(context: context)
        entries[key] = Entry(browser: browser, model: model)
        return model
    }
}

/// Stacje jednej kategorii (drugi poziom widoku „wg kategorii”). W kategorii Sport —
/// przełącznik „Pokaż tylko programy na żywo” (desktop: pole wyboru widoczne tylko
/// w kategorii Sport); jego zmianę ogłasza `CategoryBrowserModel`.
@MainActor
@Observable
public final class CategoryStationsModel {
    public let categoryID: String
    public let screens: CategoryScreensModel
    public var selectedStationID: StationID?
    private let initialName: String

    init(category: TvCategory, screens: CategoryScreensModel) {
        self.categoryID = category.id
        self.initialName = category.name
        self.screens = screens
    }

    public var category: TvCategory? { screens.category(id: categoryID) }

    /// Tytuł ekranu: nazwa kategorii („Sportowe”).
    public var title: String { category?.name ?? initialName }

    /// Przełącznik tylko w kategorii z filtrem na żywo (Sport).
    public var showsLiveToggle: Bool {
        guard let category else { return false }
        return screens.categories.showsLiveToggle(for: category)
    }

    public var liveOnly: Bool { screens.categories.liveOnly }

    /// Trwa pobieranie transmisji na żywo.
    public var isLoadingLive: Bool { showsLiveToggle && screens.categories.liveSport.isLoading }

    public func setLiveOnly(_ enabled: Bool) async {
        await screens.categories.setLiveOnly(enabled)
    }

    public func stationRows(filter: String) -> [StationRow] {
        guard let category else { return [] }
        return screens.stationRows(in: category, filter: filter)
    }

    public func emptyText() -> String {
        guard let category else { return UIText.noStations }
        return screens.emptyStationsText(in: category)
    }

    /// Identyfikatory do `FocusPlanner`: przełącznik (gdy jest) i wiersze stacji. Przełącznik
    /// jest na liście, żeby zmiana listy po jego przełączeniu nie przenosiła z niego fokusu.
    public func focusIDs(filter: String) -> [String] {
        let stations = stationRows(filter: filter).map { ScheduleBrowserModel.focusID($0.id) }
        return showsLiveToggle ? [CategoryScreensModel.liveToggleFocusID] + stations : stations
    }

    /// Fokus po wejściu i po zmianie listy: otwierana stacja, pierwsza stacja albo przełącznik.
    public func preferredFocusID(filter: String) -> String? {
        let rows = stationRows(filter: filter)
        if let selectedStationID, rows.contains(where: { $0.id == selectedStationID }) {
            return ScheduleBrowserModel.focusID(selectedStationID)
        }
        if let first = rows.first {
            return ScheduleBrowserModel.focusID(first.id)
        }
        return showsLiveToggle ? CategoryScreensModel.liveToggleFocusID : nil
    }

    public func focusSettleToken(filter: String) -> String {
        "\(screens.categories.state.phase)|\(screens.categories.liveSport.phase)|"
            + focusIDs(filter: filter).joined(separator: ",")
    }

    public func toggleFavorite(_ station: Station) async {
        await screens.toggleFavorite(station)
    }

    public func makeDays(station: Station) -> CategoryDaysModel {
        CategoryDaysModel(categoryID: categoryID, station: station, screens: screens)
    }
}

/// Dni stacji w kategorii (trzeci poziom): dni Teleman, a w Sporcie z filtrem na żywo —
/// dni transmisji stacji. Dane przychodzą z listą kategorii, więc ekran niczego nie wczytuje.
@MainActor
@Observable
public final class CategoryDaysModel {
    public let categoryID: String
    public let station: Station
    public let screens: CategoryScreensModel
    public var selectedDay: CalendarDay?
    /// Krok 28: lista zawiera minione dni (do opuszczenia ekranu, także po „Odśwież”).
    public private(set) var showsPastDays = false

    init(categoryID: String, station: Station, screens: CategoryScreensModel) {
        self.categoryID = categoryID
        self.station = station
        self.screens = screens
    }

    /// Tytuł ekranu: nazwa stacji.
    public var title: String { station.name }

    public var dayRows: [DayRow] {
        guard let category = screens.category(id: categoryID) else { return [] }
        let categories = screens.categories
        guard showsPastDays else { return categories.dayRows(for: station, in: category) }
        let days = EarlierDays.merged(
            categories.days(for: station, in: category), earlier: categories.earlierDays(for: station, in: category)
        )
        return days.map { DayRow(day: $0, today: categories.today) }
    }

    /// Krok 28: minione dni Teleman.pl, których lista jeszcze nie ma.
    private var earlierDays: [CalendarDay] {
        guard let category = screens.category(id: categoryID) else { return [] }
        return screens.categories.earlierDays(for: station, in: category)
    }

    /// Krok 28: przycisk „Pokaż wcześniejsze dni” na początku listy dni (jest co dołożyć, bez
    /// filtra na żywo). Dni przychodzą z listą kategorii, więc przycisk niczego nie wczytuje.
    public var showsEarlierDaysButton: Bool {
        !showsPastDays && !earlierDays.isEmpty
    }

    /// „Pokaż wcześniejsze dni” (`EarlierDays`): minione dni Teleman.pl nad dotychczasowymi,
    /// ogłoszenie z ich liczbą, fokus na najbliższym minionym dniu.
    public func loadEarlierDays() {
        guard showsEarlierDaysButton else { return }
        let previousFirst = dayRows.first?.day
        let count = earlierDays.count
        showsPastDays = true
        selectedDay = EarlierDays.focusDay(previousFirst: previousFirst, days: dayRows.map(\.day))
        screens.context.announce(.finished(EarlierDays.resultText(count)))
    }

    public var rowFocusIDs: [String] {
        let rows = dayRows.map { ScheduleBrowserModel.focusID($0.day) }
        return showsEarlierDaysButton ? [EarlierDays.buttonFocusID] + rows : rows
    }

    /// Fokus: otwierany dzień, a bez niego pierwszy.
    public var preferredFocusRowID: String? {
        let rows = dayRows
        if let selectedDay, rows.contains(where: { $0.day == selectedDay }) {
            return ScheduleBrowserModel.focusID(selectedDay)
        }
        return rows.first.map { ScheduleBrowserModel.focusID($0.day) }
    }

    public var focusSettleToken: String {
        "\(screens.categories.state.phase)|\(showsPastDays)|" + rowFocusIDs.joined(separator: ",")
    }

    /// Programy stacji w dniu (`category_schedule`; w Sporcie z filtrem — tylko na żywo).
    public func makeProgramList(day: CalendarDay) -> ProgramListModel {
        if let category = screens.category(id: categoryID) {
            return screens.categories.makeProgramList(category: category, station: station, day: day)
        }
        return ProgramListModel(
            source: .category(categoryId: categoryID, station: station, day: day, liveOnly: false),
            context: screens.context
        )
    }
}
