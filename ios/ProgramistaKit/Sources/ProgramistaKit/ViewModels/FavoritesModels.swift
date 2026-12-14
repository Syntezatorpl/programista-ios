import Foundation
import Observation

/// Krok 8: wspólna logika list ulubionych (zakładka i stacje dnia w widoku „wg dni”):
/// identyfikatory wierszy, podział na sekcje Radio i Telewizja i wiersz, na który przechodzi
/// fokus VoiceOver po usunięciu stacji.
///
/// Krok 17 (punkty 50 i 52 testu na telefonie): wiersze bez prefiksu „TV: ” / „Radio: ”
/// (rodzaj podaje nagłówek sekcji); bez przycisku „Usuń z ulubionych: …” nad listą i bez
/// klawisza Delete — usuwa się wiersz, na którym jest fokus (akcja, menu kontekstowe,
/// przesunięcie, tryb edycji).
public enum FavoriteRows {
    /// Identyfikator komunikatu pustej listy — fokus po usunięciu ostatniej stacji
    /// (PLAN.md, 6.1, punkt 6: fokus nie ginie po zmianie listy).
    public static let emptyFocusID = "ulubione:pusta-lista"

    /// Identyfikator wiersza (fokus, testy interfejsu): „ulubiona:tv/teleman/TVP-1”.
    /// Identyfikator stacji rodzaju `favorites` to tekst JSON, więc bierzemy wpis ulubionych;
    /// bez wpisu — jak wiersz stacji przeglądarki („stacja:…”).
    public static func focusID(_ station: Station) -> String {
        if let entry = station.favorite {
            return "ulubiona:\(entry.kind.rawValue)/\(entry.providerId)/\(entry.sourceId)"
        }
        return ScheduleBrowserModel.focusID(station.id)
    }

    /// Sekcje w kolejności listy mostu (najpierw radio). Desktop pokazuje nazwy z prefiksem
    /// „Radio: ” albo „TV: ” w jednej liście; tu rodzaj podaje nagłówek sekcji, więc wiersz
    /// ma samą nazwę stacji (krok 17, decyzja właściciela). Stacja zachowuje pełną nazwę
    /// (tytuły dalszych ekranów, ogłoszenie po usunięciu).
    public static func sections(_ stations: [Station]) -> [FavoriteSection] {
        var order: [FavoriteKind] = []
        var grouped: [FavoriteKind: [StationRow]] = [:]
        for station in stations {
            let group = FavoriteRows.favoriteKind(of: station)
            if grouped[group] == nil {
                order.append(group)
            }
            grouped[group, default: []].append(
                StationRow(station: station, supportsFavorites: false, displayName: displayName(station))
            )
        }
        return order.map { group in
            FavoriteSection(kind: group, title: FavoritesText.sectionTitle(group), rows: grouped[group] ?? [])
        }
    }

    /// Nazwa stacji bez prefiksu „TV: ” / „Radio: ” rodzaju `favorites`.
    public static func displayName(_ station: Station) -> String {
        for prefix in FavoriteKind.namePrefixes where station.name.hasPrefix(prefix) {
            return String(station.name.dropFirst(prefix.count))
        }
        return station.name
    }

    /// Stacje w kolejności na ekranie (sekcja po sekcji).
    public static func displayed(_ sections: [FavoriteSection]) -> [Station] {
        sections.flatMap { section in section.rows.map(\.station) }
    }

    /// Fokus po usunięciu stacji: następny wiersz na ekranie, przy ostatnim — poprzedni,
    /// a gdy lista zostanie pusta — komunikat pustej listy.
    public static func focusAfterRemoving(_ station: Station, from displayed: [Station]) -> String {
        let ids = displayed.map { FavoriteRows.focusID($0) }
        guard let index = ids.firstIndex(of: FavoriteRows.focusID(station)) else {
            return ids.first ?? emptyFocusID
        }
        if index + 1 < ids.count {
            return ids[index + 1]
        }
        if index > 0 {
            return ids[index - 1]
        }
        return emptyFocusID
    }

    /// Identyfikatory wierszy listy (do `FocusPlanner`): stacje albo komunikat pustej listy.
    static func rowFocusIDs(_ displayed: [Station], isEmpty: Bool) -> [String] {
        isEmpty ? [emptyFocusID] : displayed.map { focusID($0) }
    }

    /// Fokus po przeładowaniu listy: sąsiad usuniętej stacji, otwierana stacja albo pierwszy
    /// wiersz. Pusta lista bez usuwania (np. przy wejściu) — `nil`: fokus zostaje tam, gdzie jest.
    static func preferredFocusID(
        _ displayed: [Station], isEmpty: Bool, afterRemoval: String?, selected: StationID?
    ) -> String? {
        let ids = rowFocusIDs(displayed, isEmpty: isEmpty)
        if let afterRemoval, ids.contains(afterRemoval) {
            return afterRemoval
        }
        if let selected, let station = displayed.first(where: { $0.id == selected }) {
            return focusID(station)
        }
        return isEmpty ? nil : ids.first
    }

    /// Usuwa stację z fokusem na sąsiednim wierszu. Cel fokusu jest ustawiany przed zmianą
    /// listy (widok czyta go w chwili, gdy wiersz znika); gdy stacja nie zniknęła z listy —
    /// wraca poprzedni. `remove` zwraca, czy stacja zniknęła.
    @MainActor
    static func remove<Model: AnyObject>(
        _ station: Station,
        from displayed: [Station],
        focus: ReferenceWritableKeyPath<Model, String?>,
        of model: Model,
        _ remove: () async -> Bool
    ) async {
        let previous = model[keyPath: focus]
        model[keyPath: focus] = focusAfterRemoving(station, from: displayed)
        if await !remove() {
            model[keyPath: focus] = previous
        }
    }

    /// Stacje wskazane w trybie edycji listy (`onDelete` podaje pozycje w sekcji).
    public static func stations(at offsets: IndexSet, in section: FavoriteSection) -> [Station] {
        offsets.compactMap { index in
            index < section.rows.count ? section.rows[index].station : nil
        }
    }

    static func favoriteKind(of station: Station) -> FavoriteKind {
        station.favorite?.kind ?? (station.name.hasPrefix(FavoriteKind.radio.namePrefix) ? .radio : .tv)
    }
}

/// Krok 8: zakładka Ulubione (desktop: `FavoritesTab`) — przeglądarka ramówek rodzaju
/// `favorites` (`browser`: widoki „wg kanałów” i „wg dni”, dni, programy, szczegóły)
/// z sekcjami Radio i Telewizja i usuwaniem stacji. Po usunięciu fokus VoiceOver
/// przechodzi na sąsiedni wiersz albo na komunikat pustej listy.
@MainActor
@Observable
public final class FavoritesModel {
    public let browser: ScheduleBrowserModel
    /// Wiersz, na który ma przejść fokus po usunięciu stacji.
    public private(set) var focusAfterRemoval: String?

    private let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
        self.browser = ScheduleBrowserModel(kind: .favorites, context: context)
    }

    /// „Ulubione”.
    public var title: String { browser.title }

    /// Sekcje Radio i Telewizja (`ScheduleBrowserModel.favoriteSections`).
    public var sections: [FavoriteSection] { browser.favoriteSections }

    /// Stacje w kolejności na ekranie.
    public var displayedStations: [Station] { FavoriteRows.displayed(sections) }

    /// Lista wczytana i pusta: komunikat „Brak ulubionych stacji.” z podpowiedzią.
    public var showsEmptyMessage: Bool { browser.stations.phase == .empty }

    /// Czy lista bieżącego widoku się wczytuje.
    public var isCurrentListLoading: Bool {
        browser.viewMode == .byDay ? browser.days.isLoading : browser.stations.isLoading
    }

    /// Przycisk trybu edycji ma sens tylko przy liście stacji, która nie jest pusta.
    public var canEdit: Bool {
        browser.viewMode == .byChannel && !displayedStations.isEmpty
    }

    /// Identyfikatory wierszy bieżącego widoku (do `FocusPlanner`).
    public var rowFocusIDs: [String] {
        guard browser.viewMode == .byChannel else { return browser.visibleRowFocusIDs }
        return FavoriteRows.rowFocusIDs(displayedStations, isEmpty: showsEmptyMessage)
    }

    /// Fokus po przeładowaniu: sąsiad usuniętej stacji, otwierana stacja albo pierwszy wiersz.
    public var preferredFocusRowID: String? {
        guard browser.viewMode == .byChannel else { return browser.preferredFocusRowID }
        return FavoriteRows.preferredFocusID(
            displayedStations, isEmpty: showsEmptyMessage, afterRemoval: focusAfterRemoval, selected: browser.selectedStationID
        )
    }

    /// Zmienia się przy każdej zmianie wierszy bieżącego widoku (wczytanie, usunięcie).
    public var focusSettleToken: String {
        "\(browser.viewMode.rawValue)|\(browser.stations.phase)|\(browser.days.phase)|\(browser.showsPastDays)|"
            + rowFocusIDs.joined(separator: ",")
    }

    /// Usuwa stację z ulubionych (przesunięcie w bok, które VoiceOver wystawia jako akcję
    /// niestandardową, menu kontekstowe, tryb edycji). Ogłoszenie z nazwą stacji daje
    /// `ScheduleBrowserModel.removeFavorite`. Fokus — na sąsiedni wiersz.
    public func remove(_ station: Station) async {
        await FavoriteRows.remove(station, from: displayedStations, focus: \.focusAfterRemoval, of: self) {
            await browser.removeFavorite(station)
            return !(browser.stations.value ?? []).contains { $0.id == station.id }
        }
    }

    /// Tryb edycji: usuwa stacje wskazane w sekcji, po kolei.
    public func remove(at offsets: IndexSet, in section: FavoriteSection) async {
        for station in FavoriteRows.stations(at: offsets, in: section) {
            await remove(station)
        }
    }

    /// „wg dni”: stacje ulubione w danym dniu.
    public func makeDayStations(for day: CalendarDay) -> FavoriteDayStationsModel {
        FavoriteDayStationsModel(day: day, context: context)
    }
}

/// Krok 8: stacje ulubione w danym dniu (widok „wg dni” zakładki Ulubione,
/// `sources_for_day` rodzaju `favorites`), z sekcjami i usuwaniem jak na liście zakładki
/// (desktop: klawisz Delete działa na każdej stacji w drzewie).
@MainActor
@Observable
public final class FavoriteDayStationsModel {
    public let day: CalendarDay
    public private(set) var stations: LoadState<[Station]> = .idle
    public private(set) var today: CalendarDay
    public var selectedStationID: StationID?
    public private(set) var focusAfterRemoval: String?

    private let context: ModelContext
    private let requests = RequestSequence()

    public init(day: CalendarDay, context: ModelContext) {
        self.day = day
        self.context = context
        self.today = context.today()
    }

    /// „Dziś, wtorek, 8 grudnia”.
    public var title: String { DayLabels.label(for: day, today: today) }

    public var sections: [FavoriteSection] { FavoriteRows.sections(stations.value ?? []) }

    public var displayedStations: [Station] { FavoriteRows.displayed(sections) }

    public var showsEmptyMessage: Bool { stations.phase == .empty }

    public var rowFocusIDs: [String] {
        FavoriteRows.rowFocusIDs(displayedStations, isEmpty: showsEmptyMessage)
    }

    public var preferredFocusRowID: String? {
        FavoriteRows.preferredFocusID(
            displayedStations, isEmpty: showsEmptyMessage, afterRemoval: focusAfterRemoval, selected: selectedStationID
        )
    }

    public var focusSettleToken: String {
        "\(stations.phase)|" + rowFocusIDs.joined(separator: ",")
    }

    /// Pierwsze wczytanie przy pojawieniu się ekranu (powrót na ekran nie wczytuje ponownie).
    public func loadIfNeeded() async {
        guard stations.phase == .idle else { return }
        await load()
    }

    public func load(forceRefresh: Bool = false) async {
        let backend = context.backend
        let day = self.day
        let force = context.consumeForceRefresh(forceRefresh)
        guard let result = await context.load(
            \.stations, of: self, requests: requests, startAnnouncement: AnnouncementTexts.loadingStations, {
                try await backend.sourcesForDay(kind: .favorites, day: day, forceRefresh: force)
            }
        ) else {
            return
        }
        today = result.today
        apply(result.sources)
        context.announce(.finished(AnnouncementTexts.loaded(result.sources.count, .station, emptyText: UIText.noFavorites)))
    }

    /// Usuwa stację z ulubionych; ogłoszenie z nazwą stacji, fokus na sąsiedni wiersz.
    public func remove(_ station: Station) async {
        await FavoriteRows.remove(station, from: displayedStations, focus: \.focusAfterRemoval, of: self) {
            guard await FavoriteActions.remove(station, kind: .favorites, context: context) != nil else { return false }
            apply((stations.value ?? []).filter { $0.id != station.id })
            return true
        }
    }

    public func makeProgramList(station: Station) -> ProgramListModel {
        ProgramListModel(source: .schedule(kind: .favorites, station: station, day: day), context: context)
    }

    private func apply(_ list: [Station]) {
        stations = list.isEmpty ? .empty(message: UIText.noFavorites) : .loaded(list)
        if let selectedStationID, !list.contains(where: { $0.id == selectedStationID }) {
            self.selectedStationID = nil
        }
    }
}
