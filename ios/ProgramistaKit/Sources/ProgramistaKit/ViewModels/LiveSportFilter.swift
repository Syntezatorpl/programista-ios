import Foundation
import Observation

// Krok 18: filtr „Pokaż tylko programy na żywo” przy kanałach sportowych — rozszerzenie
// względem desktopu z decyzji właściciela (PLAN.md, sekcja 5, „Odstępstwa od desktopu”).
// Desktop ma to pole wyboru tylko w widoku „wg kategorii”, w kategorii Sport (`TvTab`).
// Właściciel po teście na telefonie (2026-12-09): „Kanały sportowe - filtr na żywo
// przypisany do wszystkich kanałów ze słowem Sport w nazwie. Powinien być możliwy do
// wybrania z poziomu wyboru kanału z głównej listy i z wyników filtrowania i wyszukiwania,
// nie tylko w filtrze kategorii.”
//
// - Reguła „kanał sportowy” jest tylko tutaj (`LiveSportChannels`). Krok 19 (decyzja właściciela
//   z 2026-12-10): kanał z kategorii Sport Teleman.pl (`SportCategoryStations`, z `tv_categories`),
//   a dopasowanie po nazwie („sport” w nazwie) zostaje tylko jako cichy zapas, gdy lista stacji
//   kategorii nie jest jeszcze znana albo nie dała się pobrać.
// - Filtr jest jeden na aplikację (`ModelContext.liveSportFilter`), jak jedno pole wyboru
//   desktopu: ten sam stan w kategorii Sport, przy kanałach z głównej listy, w Ulubionych
//   i w wynikach wyszukiwania. Nie jest zapamiętywany między uruchomieniami (desktop też nie).
// - Dane to lista transmisji Teleman.pl z `live_sport` (ta sama co w kategorii Sport); most
//   się nie zmienia. Dni kanału i programy dnia to wycinki tej listy (jak `category_schedule`
//   z `live_only`), a wyniki wyszukiwania na żywo — znalezione pozycje kanału, które są na
//   liście transmisji (ten sam dzień i godzina rozpoczęcia).

/// Kanał telewizyjny z przełącznikiem „Pokaż tylko programy na żywo”.
public struct LiveSportChannel: Hashable, Sendable {
    /// Stacja w liście transmisji Teleman.pl: dostawca i identyfikator.
    public let id: StationID
    /// Nazwa stacji bez prefiksu „TV: ” i dopisku typu (zapasowe dopasowanie po nazwie).
    public let name: String

    public init(id: StationID, name: String) {
        self.id = id
        self.name = name
    }
}

/// Stacje kategorii Sport Teleman.pl („Sportowe”, w moście `live_filter`) — krok 19: reguła
/// kanału z przełącznikiem „Pokaż tylko programy na żywo”. Stacja należy do kategorii, gdy ma
/// tego samego dostawcę i identyfikator co stacja kategorii, a bez tego — tę samą nazwę (jak
/// dopasowanie kanału do listy transmisji, `LiveSport.station(for:)`).
public struct SportCategoryStations: Hashable, Sendable {
    public let ids: Set<StationID>
    /// Nazwy do porównania (`LiveSportChannels.comparableName`).
    public let names: Set<String>

    public init(stations: [Station]) {
        ids = Set(stations.map(\.id))
        names = Set(stations.map { LiveSportChannels.comparableName($0.name) })
    }

    /// Stacje kategorii z filtrem na żywo (`sport`); `nil`, gdy jej nie ma albo jest pusta —
    /// wtedy obowiązuje zapasowe dopasowanie po nazwie.
    public init?(categories: TvCategories) {
        guard let sport = categories.categories.first(where: \.liveFilter), !sport.sources.isEmpty else {
            return nil
        }
        self.init(stations: sport.sources)
    }

    public func contains(id: StationID, name: String) -> Bool {
        ids.contains(id) || names.contains(LiveSportChannels.comparableName(name))
    }
}

/// Reguła „kanał sportowy” (kroki 18 i 19) i dopasowanie kanału do listy transmisji.
public enum LiveSportChannels {
    /// Identyfikator przełącznika przy kanale (fokus VoiceOver, testy interfejsu); przełącznik
    /// w kategorii Sport ma `CategoryScreensModel.liveToggleFocusID`.
    public static let toggleFocusID = "kanal:na-zywo"

    /// Zapasowa reguła (krok 18): „sport” w nazwie, bez rozróżniania wielkości liter, także
    /// jako część wyrazu („Polsat Sport 1”, „Eleven Sports 2”, „Eurosport 1”, „SportKlub”).
    /// Od kroku 19 tylko wtedy, gdy lista stacji kategorii Sport nie jest znana.
    public static func isSportChannel(name: String) -> Bool {
        name.lowercased().contains("sport")
    }

    /// Reguła kroku 19 (decyzja właściciela z 2026-12-10): kanał z kategorii Sport, a gdy jej
    /// lista stacji nie jest znana (`sportStations == nil`) — „sport” w nazwie.
    public static func isSportChannel(id: StationID, name: String, sportStations: SportCategoryStations?) -> Bool {
        guard let sportStations else { return isSportChannel(name: name) }
        return sportStations.contains(id: id, name: name)
    }

    /// Kanał z przełącznikiem dla stacji z listy rodzaju ramówki:
    /// - Telewizja (`tv`): stacja z kategorii Sport (bez listy kategorii — ze słowem „sport”
    ///   w nazwie);
    /// - Ulubione: stacja telewizyjna z wpisu ulubionych (identyfikator stacji Telewizji);
    /// - Radio i Programy TV z udogodnieniami: brak (transmisje są z Teleman.pl, czyli z Telewizji).
    public static func channel(
        for station: Station, kind: ScheduleKind, sportStations: SportCategoryStations? = nil
    ) -> LiveSportChannel? {
        if kind == .tv {
            return make(providerId: station.providerId, sourceId: station.sourceId, name: station.name, sportStations)
        }
        if kind == .favorites, let entry = station.favorite, entry.kind == .tv {
            let name = entry.name ?? withoutFavoritePrefix(station.name)
            return make(providerId: entry.providerId, sourceId: entry.sourceId, name: name, sportStations)
        }
        return nil
    }

    /// Kanał z przełącznikiem dla stacji z wynikami wyszukiwania: tylko typ „Telewizja”.
    public static func channel(for source: SearchSource, sportStations: SportCategoryStations? = nil) -> LiveSportChannel? {
        guard source.kind == .tv else { return nil }
        // Stacje o tej samej nazwie mają dopisek typu: „TVP Sport (Telewizja)”.
        let suffix = " (\(source.kindLabel))"
        let name = source.name.hasSuffix(suffix) ? String(source.name.dropLast(suffix.count)) : source.name
        return make(providerId: source.providerId, sourceId: source.sourceId, name: name, sportStations)
    }

    /// Nazwa do zapasowego dopasowania: małe litery, bez spacji na brzegach.
    static func comparableName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func make(
        providerId: String, sourceId: String, name: String, _ sportStations: SportCategoryStations?
    ) -> LiveSportChannel? {
        let id = StationID(providerId: providerId, sourceId: sourceId)
        guard isSportChannel(id: id, name: name, sportStations: sportStations) else { return nil }
        return LiveSportChannel(id: id, name: name)
    }

    private static func withoutFavoritePrefix(_ name: String) -> String {
        let prefix = FavoriteKind.tv.namePrefix
        return name.hasPrefix(prefix) ? String(name.dropFirst(prefix.count)) : name
    }
}

extension LiveSport {
    /// Stacja kanału na liście transmisji: ten sam dostawca i identyfikator (stacje Telewizji
    /// to stacje Teleman.pl, jak na liście transmisji), a bez tego — ta sama nazwa.
    public func station(for channel: LiveSportChannel) -> Station? {
        if let exact = sources.first(where: { $0.id == channel.id }) {
            return exact
        }
        let name = LiveSportChannels.comparableName(channel.name)
        return sources.first { LiveSportChannels.comparableName($0.name) == name }
    }

    /// Transmisje kanału (w dniu albo wszystkie), w kolejności listy.
    public func items(for channel: LiveSportChannel, day: CalendarDay? = nil) -> [ScheduleItem] {
        guard let station = station(for: channel) else { return [] }
        return items.filter { item in
            item.source.id == station.id && (day == nil || item.day == day)
        }
    }

    /// Dni z transmisjami kanału, od najwcześniejszego.
    public func days(for channel: LiveSportChannel) -> [CalendarDay] {
        guard let station = station(for: channel) else { return [] }
        if let days = station.days {
            return days
        }
        return Array(Set(items(for: channel).map(\.day))).sorted()
    }

    /// Czy pozycja (np. wynik wyszukiwania) jest transmisją na żywo kanału: ten sam dzień
    /// i godzina rozpoczęcia co transmisja z listy (tytuły z listy transmisji i z ramówek
    /// stacji bywają różne; dwa programy jednego kanału nie zaczynają się o tej samej minucie).
    public func isLive(_ item: ScheduleItem, on channel: LiveSportChannel) -> Bool {
        LiveStarts(self, channel: channel).contains(item)
    }
}

/// Początki transmisji jednego kanału po dniach — dopasowanie stacji do listy transmisji
/// liczone raz dla wielu pozycji (wyniki wyszukiwania kanału).
struct LiveStarts {
    private let startsByDay: [CalendarDay: Set<ClockTime>]

    init(_ list: LiveSport, channel: LiveSportChannel) {
        var startsByDay: [CalendarDay: Set<ClockTime>] = [:]
        for item in list.items(for: channel) {
            if let start = item.start {
                startsByDay[item.day, default: []].insert(start)
            }
        }
        self.startsByDay = startsByDay
    }

    /// Ta sama reguła co `LiveSport.isLive(_:on:)`.
    func contains(_ item: ScheduleItem) -> Bool {
        guard let start = item.start else { return false }
        return startsByDay[item.day]?.contains(start) ?? false
    }
}

/// Filtr „Pokaż tylko programy na żywo” — jeden na aplikację (krok 18): przełącznik
/// w kategorii Sport i przy każdym kanale sportowym zmienia ten sam stan. Lista transmisji
/// z `live_sport`; przy błędzie wraca poprzedni stan (desktop: odznacza pole i przywraca listę).
///
/// Krok 19: tu jest też lista stacji kategorii Sport (`sportStations`) — reguła, przy których
/// kanałach jest przełącznik. Pobierana raz, po cichu (bez ogłoszeń), przy starcie aplikacji
/// (`AppServices`); widok „wg kategorii” odświeża ją swoją odpowiedzią `tv_categories`. Po
/// nieudanym pobraniu (np. bez internetu przy pierwszym uruchomieniu — strona kategorii ma
/// w rdzeniu cache 7 dni) ekrany kanału próbują ponownie przy wejściu.
@MainActor
@Observable
public final class LiveSportFilter {
    /// Stan przełącznika.
    public private(set) var isOn = false
    /// Lista transmisji (zostaje w czasie ponownego pobierania).
    public private(set) var broadcasts: LoadState<LiveSport> = .idle
    /// Rośnie po każdym udanym pobraniu listy (ekrany przeliczają wtedy swoje wycinki).
    public private(set) var revision = 0
    /// Krok 19: stacje kategorii Sport. Bez wartości (przed pobraniem, w czasie pierwszego
    /// pobierania, po błędzie albo bez kategorii Sport) obowiązuje zapasowa reguła po nazwie.
    public private(set) var sportStations: LoadState<SportCategoryStations> = .idle

    @ObservationIgnored private let requests = RequestSequence()
    @ObservationIgnored private weak var context: ModelContext?

    init() {}

    func attach(to context: ModelContext) {
        self.context = context
    }

    /// Filtr działa: przełącznik włączony i lista transmisji pobrana.
    public var isActive: Bool { isOn && broadcasts.value != nil }

    /// Trwa pobieranie listy transmisji.
    public var isLoading: Bool { broadcasts.isLoading }

    /// Lista transmisji, gdy filtr działa.
    public var activeList: LiveSport? { isActive ? broadcasts.value : nil }

    // MARK: stacje kategorii Sport (krok 19)

    /// Kanał z przełącznikiem dla stacji z listy rodzaju ramówki (reguła: `LiveSportChannels`).
    public func channel(for station: Station, kind: ScheduleKind) -> LiveSportChannel? {
        LiveSportChannels.channel(for: station, kind: kind, sportStations: sportStations.value)
    }

    /// Kanał z przełącznikiem dla stacji z wynikami wyszukiwania.
    public func channel(for source: SearchSource) -> LiveSportChannel? {
        LiveSportChannels.channel(for: source, sportStations: sportStations.value)
    }

    /// Pobiera listę stacji kategorii Sport, jeśli jej nie ma i nie jest pobierana (start
    /// aplikacji). Po cichu: bez ogłoszeń startu, wyniku i błędu — błąd zostawia regułę po nazwie.
    public func loadSportStationsIfNeeded() async {
        guard sportStations.value == nil, !sportStations.isLoading, sportStations.phase != .empty else { return }
        await loadSportStations()
    }

    /// Ponowna próba po nieudanym pobraniu (wejście na ekran kanału), w tle — ekran nie czeka:
    /// gdy lista dotrze, przełącznik pojawia się bez ruszania fokusu i bez ogłoszenia.
    @discardableResult
    public func retrySportStationsIfFailed() -> Task<Void, Never>? {
        guard sportStations.phase == .failed else { return nil }
        sportStations = sportStations.startingLoad()
        return Task { await self.loadSportStations() }
    }

    /// Lista kategorii pobrana gdzie indziej (widok „wg kategorii”).
    public func updateSportStations(from categories: TvCategories) {
        if let stations = SportCategoryStations(categories: categories) {
            sportStations = .loaded(stations)
        } else if sportStations.value == nil {
            sportStations = .empty(message: UIText.noCategories)
        }
    }

    private func loadSportStations() async {
        guard let context else { return }
        if !sportStations.isLoading {
            sportStations = sportStations.startingLoad()
        }
        do {
            let categories = try await context.backend.tvCategories(forceRefresh: false)
            updateSportStations(from: categories)
        } catch {
            let bridgeError = BridgeError.wrapping(error)
            sportStations = sportStations.failing(with: bridgeError)
        }
    }

    /// Włącza albo wyłącza filtr.
    /// - Włączenie pobiera listę transmisji (desktop: przy każdym zaznaczeniu pola; Teleman.pl
    ///   ma cache 60 s). Start pobierania ogłaszany z opóźnieniem, błąd zawsze; wynik — gdy
    ///   `announcesResult` (kategoria Sport: „Pobrano transmisje na żywo: N.” z mostu). Ekrany
    ///   kanału ogłaszają wynik same, liczony dla kanału.
    /// - Wyłączenie ogłasza „Wyłączono filtr programów sportowych na żywo.”.
    /// Zwraca `true`, gdy filtr działa z nową listą transmisji (udane włączenie).
    @discardableResult
    public func setOn(_ enabled: Bool, announcesResult: Bool) async -> Bool {
        guard enabled else {
            requests.invalidate()
            isOn = false
            if broadcasts.isLoading {
                broadcasts = Self.settled(broadcasts)
            }
            context?.announce(.info(UIText.liveOnlyDisabled))
            return false
        }
        isOn = true
        return await load(forceRefresh: false, announcesResult: announcesResult)
    }

    /// Ponowne pobranie listy przy włączonym filtrze („Odśwież”). Zwraca `true` po udanym pobraniu.
    @discardableResult
    public func reload(forceRefresh: Bool, announcesResult: Bool) async -> Bool {
        guard isOn else { return false }
        return await load(forceRefresh: forceRefresh, announcesResult: announcesResult)
    }

    private func load(forceRefresh: Bool, announcesResult: Bool) async -> Bool {
        guard let context else { return false }
        let request = requests.begin()
        let previous = Self.settled(broadcasts)
        broadcasts = broadcasts.startingLoad()
        let backend = context.backend
        let outcome = await context.run(requests, request, startAnnouncement: AnnouncementTexts.loadingLiveSport) {
            try await backend.liveSport(forceRefresh: forceRefresh)
        }
        switch outcome {
        case .superseded(let cancelled):
            if cancelled {
                restore(previous)
            }
            return false
        case .failure(let error, _):
            restore(previous)
            context.announce(.failed(AnnouncementTexts.error(error.message)))
            return false
        case .success(let result, _):
            broadcasts = .loaded(result)
            revision += 1
            if announcesResult {
                context.announce(.finished(result.emptyMessage ?? result.statusText))
            }
            return true
        }
    }

    /// Po błędzie albo anulowaniu: poprzednia lista; bez niej przełącznik wraca do „wyłączony”.
    private func restore(_ previous: LoadState<LiveSport>) {
        broadcasts = previous
        if previous.value == nil {
            isOn = false
        }
    }

    /// Stan bez „ładowania”: lista, jeśli była, albo stan bezczynny.
    private static func settled(_ state: LoadState<LiveSport>) -> LoadState<LiveSport> {
        if let value = state.value {
            return .loaded(value)
        }
        return .idle
    }
}

extension LiveSportFilter {
    /// Stan filtra widziany z ekranu kanału sportowego (lista programów, dni stacji, dni
    /// wyników wyszukiwania): bez kanału z przełącznikiem (`nil`) — wyłączony.
    func isOn(for channel: LiveSportChannel?) -> Bool { channel != nil && isOn }

    /// Trwa pobieranie listy transmisji dla ekranu kanału z przełącznikiem.
    func isLoading(for channel: LiveSportChannel?) -> Bool { channel != nil && isLoading }

    /// Filtr działa (jest lista transmisji) na ekranie kanału z przełącznikiem.
    func isActive(for channel: LiveSportChannel?) -> Bool { channel != nil && isActive }

    /// Przełącznik na ekranie kanału: lista transmisji bez ogłoszenia wyniku — ekran ogłasza
    /// wynik liczony dla swojego kanału; wyłączenie ogłasza „Wyłączono filtr programów
    /// sportowych na żywo.”. `then` — dalszy ciąg na ekranie po udanym włączeniu (`true`)
    /// albo po wyłączeniu (`false`); po nieudanym włączeniu (przełącznik wraca) nie jest wołany.
    func setOnForChannel(_ enabled: Bool, then: (_ isOn: Bool) async -> Void) async {
        if await setOn(enabled, announcesResult: false) || !enabled {
            await then(enabled)
        }
    }
}

/// Kanał z przełącznikiem jednego ekranu. Lista stacji kategorii Sport może dotrzeć po wejściu
/// na ekran — wtedy przełącznik się pojawia (nad listą, bez ruszania fokusu VoiceOver i bez
/// ogłoszenia). Raz pokazany nie znika, dopóki ekran istnieje (gdyby kanał spełniał tylko
/// zapasową regułę po nazwie, a lista kategorii go nie miała): zniknięcie zabrałoby fokus
/// z przełącznika. Przy następnym wejściu obowiązuje już reguła kategorii.
@MainActor
final class LiveChannelLatch {
    private var shown: LiveSportChannel?

    func resolve(_ current: LiveSportChannel?) -> LiveSportChannel? {
        if let current {
            shown = current
            return current
        }
        return shown
    }
}
