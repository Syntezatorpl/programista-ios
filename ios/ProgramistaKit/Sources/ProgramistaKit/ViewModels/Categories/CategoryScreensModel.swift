import Foundation
import Observation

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
        favoriteOverrides[station.id].map(station.markedFavorite) ?? station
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
