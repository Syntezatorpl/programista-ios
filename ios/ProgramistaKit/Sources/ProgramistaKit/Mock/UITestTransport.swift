#if DEBUG
import Foundation

/// Warianty atrapy w testach interfejsu (`PROGRAMISTA_UI_SCENARIUSZ`).
public enum UITestScenario: String, CaseIterable, Sendable {
    /// Przykładowe odpowiedzi bez opóźnień.
    case standard = "standardowy"
    /// Pierwsze `list_sources` kończy się błędem sieci; „Spróbuj ponownie” wczytuje listę.
    case stationsError = "blad-listy"
    /// Listy stacji i dni wczytują się bardzo długo (stan ładowania na ekranie).
    case slow = "wolny"
    /// Analiza udogodnień trwa (22 procent, 4 z 18 kroków analizy) i sama się nie kończy; most
    /// przyjmuje „Przerwij analizę” (zadanie nadal trwa, z prośbą o przerwanie).
    case accessibilityAnalysis = "analiza-udogodnien"
    /// Brak sieci w wyszukiwaniu — jak w moście, wyniki z lokalnego indeksu z ostrzeżeniem
    /// (pierwsze wyszukiwanie bez wyników), szczegóły bez tekstu z serwera; sprawdzenie
    /// dostawców przy starcie też się nie udaje.
    case searchOffline = "szukaj-bez-sieci"
    /// Pierwsze wyszukiwanie kończy się błędem lokalnej bazy („Spróbuj ponownie” wyszukuje),
    /// pierwsze „Pokaż więcej” — błędem sieci (wyniki zostają).
    case searchErrors = "szukaj-bledy"
    /// Kategoria Sport ma dodatkowo stację bez „sport” w nazwie — Polsat (w atrapie w miejscu
    /// CANAL+ Extra 1–4 i Extreme Channel), więc ma ona przełącznik „Pokaż tylko programy
    /// na żywo”, a TVP 1 (spoza kategorii) — nie.
    case sportCategory = "kategoria-sport"
    /// Dzisiejsza ramówka TVP 1 (Telewizja, Ulubione, kategoria) zaczyna się od drugiej pozycji
    /// przykładu, a „Pokaż wcześniejsze programy” (`full_day`) dokłada pierwszą — jak Teleman.pl,
    /// który dla dzisiejszej daty ucina dzień do trwającego programu. W pozostałych wariantach
    /// przycisku nie ma (`can_load_earlier: false`), żeby transkrypty ekranów nie zależały
    /// od pory dnia.
    case earlierPrograms = "wczesniejsze-programy"
    /// „Pokaż więcej” dokłada 20 nowych stacji („Kanał 01”…„Kanał 20”) — lista stacji dłuższa
    /// niż ekran (przewijanie i osiągalność nowych wierszy).
    case searchMoreStations = "szukaj-nowe-stacje"
    /// Listy dni (`list_days`, `days_for_source`) mają minione dni do dołożenia,
    /// a `tv_categories` — `earlier_days`; „Pokaż wcześniejsze dni” (`past_days`) dokłada
    /// przedwczoraj i wczoraj. W pozostałych wariantach przycisku nie ma (`can_load_earlier:
    /// false`, puste `earlier_days`), żeby transkrypty innych ekranów nie zależały od minionych dni.
    case earlierDays = "wczesniejsze-dni"

    /// Ustawia atrapę. Wspólne dla wszystkich wariantów: sprawdzenie dostawców przy starcie
    /// odpowiada „Dostawcy są aktualni.” (bez ogłoszenia), żeby start był powtarzalny.
    public func configure(_ mock: MockTransport) async {
        await mock.setDefault(.updateProviders, .fixture("update_providers--current.json"))
        // Indeks udogodnień gotowy, a nowa analiza kończy się przy pierwszym odpytaniu. Bez tego
        // atrapa odpowiadałaby „trwa” bez końca (dopasowanie przykładu do `job_id`) w każdym
        // wariancie, w którym test otworzy zakładkę udogodnień.
        await mock.setDefault(.a11yIndexStart, .fixture("a11y_index_start.json"))
        await mock.setDefault(.a11yIndexStatus, .fixture("a11y_index_status.json"))
        // „Teraz w TV” odświeżane przyciskiem (`force_refresh: true`) trafiałoby w przykład błędu
        // dostawcy (`error--provider.json` ma dokładnie te argumenty), więc „Odśwież” kończyłby
        // się błędem.
        await mock.setDefault(.nowTv, .fixture("now_tv.json"))
        switch self {
        case .standard:
            break
        case .stationsError:
            // Jak bez internetu: sprawdzenie dostawców przy starcie też się nie udaje, więc
            // nie przeładowuje list (po udanym sprawdzeniu listy wczytują się ponownie,
            // co zasłoniłoby błąd).
            await mock.enqueue(.listSources, .fixture("error--network.json"))
            await mock.setDefault(.updateProviders, .fixture("error--network.json"))
        case .slow:
            await mock.setDelay(.seconds(600), for: .listSources)
            await mock.setDelay(.seconds(600), for: .listDays)
        case .accessibilityAnalysis:
            var running = A11yJobStatus(
                jobId: "a11y_index-1", state: .running, phase: .pairs, done: 4, total: 18, percent: 22,
                cancelRequested: false, message: UIText.analyzing
            )
            let progress = (try? MockResponse.result(running)) ?? .fixture("a11y_index_status--running.json")
            running.cancelRequested = true
            let cancelling = (try? MockResponse.result(running)) ?? .fixture("a11y_index_cancel.json")
            // Bez indeksu → nowa analiza → postęp → każde kolejne odpytanie czeka bez końca
            // z postępem 22 procent, ile by ich nie było. Sprawdzenie dostawców przy starcie
            // aplikacji zmienia `dataRevision`, a jeśli skończy się po starcie analizy, zakładka
            // zaczyna analizę od nowa. Z jedną czekającą odpowiedzią w kolejce o wyniku
            // decydowałaby kolejność zadań: odpytanie ponownej analizy dostawałoby albo czekającą
            // odpowiedź, albo domyślną „gotowe” (`a11y_index_status.json`) — wtedy analiza by się
            // kończyła, a sekcja postępu znikała.
            await mock.enqueue(.a11yIndexStatus, .fixture("a11y_index_status--none.json"), delay: .zero)
            await mock.enqueue(.a11yIndexStatus, progress, delay: .zero)
            await mock.setDefault(.a11yIndexStatus, progress)
            await mock.setDelay(.seconds(600), for: .a11yIndexStatus)
            // Start (także ponowny) od razu z postępem 22 procent — z przykładem startu
            // (0 procent) ponowna analiza pokazywałaby „0 procent” do końca.
            await mock.setDefault(.a11yIndexStart, progress)
            await mock.setDefault(.a11yIndexCancel, cancelling)
        case .searchOffline:
            let nothing = SearchResults(
                searchId: "search-3", query: "teleranek", mode: .local, count: 0,
                warning: "Nie udało się połączyć z serwerem wyszukiwania.",
                statusText: UIText.noResultsLocal, sources: [], days: []
            )
            let localDetails = SearchDetails(text: "magazyn informacyjny", source: .local)
            await mock.enqueue(.search, (try? MockResponse.result(nothing)) ?? .fixture("search--empty-query.json"))
            await mock.setDefault(.search, .fixture("search--local.json"))
            await mock.setDefault(.searchDetails, (try? MockResponse.result(localDetails)) ?? .fixture("search_details--local.json"))
            await mock.setDefault(.updateProviders, .fixture("error--network.json"))
        case .sportCategory:
            if let response = Self.sportCategoryWithPolsat(mock.catalog) {
                await mock.setDefault(.tvCategories, response)
            }
        case .searchErrors:
            await mock.enqueue(.search, .fixture("error--storage.json"))
            await mock.setDefault(.search, .fixture("search.json"))
            await mock.enqueue(.searchMore, .error(BridgeError(
                code: .network, message: "Nie udało się połączyć z serwerem wyszukiwania."
            )))
        case .earlierPrograms, .earlierDays:
            break
        case .searchMoreStations:
            if let response = Self.searchMoreWithNewStations(mock.catalog, count: 20) {
                await mock.setDefault(.searchMore, response)
            }
        }
    }
}

extension UITestScenario {
    /// `search_more` z przykładu i `count` nowych stacji telewizyjnych z jednym wynikiem
    /// w dniu „dziś” przykładów (`searchMoreStations`).
    static func searchMoreWithNewStations(_ catalog: FixtureCatalog, count: Int) -> MockResponse? {
        guard let entry = catalog.entry(named: "search_more.json"),
              var results = try? BridgeCoding.decodeResult(SearchResults.self, from: entry.response, method: entry.method),
              let todayIndex = results.days.firstIndex(where: { $0.day == catalog.today })
        else {
            return nil
        }
        let added = (1...count).map { number -> SearchSource in
            let name = String(format: "Kanał %02d", number)
            return SearchSource(
                providerId: "teleman", sourceId: String(format: "Kanal-%02d", number), name: name,
                kind: .tv, kindLabel: UIText.contentKindLabel(.tv), days: [results.days[todayIndex].day], count: 1
            )
        }
        results.sources = (results.sources + added).sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        results.days[todayIndex].sources += added.map { var day = $0; day.days = nil; return day }
        results.days[todayIndex].count = (results.days[todayIndex].count ?? 0) + count
        results.count += count
        results.resultsLabel = "Wyniki: \(results.count)"
        return try? MockResponse.result(results)
    }

    /// `get_schedule` i `category_schedule` atrapy — bez wariantu `earlierPrograms` przycisku
    /// „Pokaż wcześniejsze programy” nie ma; z nim dzisiejsza lista zaczyna się od drugiej
    /// pozycji, a `full_day` daje całość z pierwszą jako wcześniejszą.
    static func earlierPrograms(_ data: Data, arguments: Data, enabled: Bool) -> Data {
        let fullDay = isTrue((try? JSONValue(data: arguments))?["full_day"])
        return BridgeCoding.editingResult(data) { result in
            guard isTrue(result["can_load_earlier"]), case .array(let items)? = result["items"] else { return false }
            if !enabled || items.count < 2 {
                result["can_load_earlier"] = .bool(false)
            } else if fullDay {
                result["can_load_earlier"] = .bool(false)
                result["full_day"] = .bool(true)
                result["earlier_count"] = .number(1)
            } else {
                result["items"] = .array(Array(items.dropFirst()))
                result["count"] = .number(Double(items.count - 1))
            }
            return true
        }
    }

    /// Minione dni w atrapie (wariant `earlierDays`): przedwczoraj i wczoraj.
    static let earlierDayOffsets = [-2, -1]

    /// `list_days`, `days_for_source` i `tv_categories` atrapy — bez wariantu `earlierDays`
    /// przycisku „Pokaż wcześniejsze dni” nie ma; z nim listy mają minione dni do dołożenia,
    /// a `past_days` dokłada przedwczoraj i wczoraj.
    static func earlierDays(_ data: Data, method: String, arguments: Data, enabled: Bool) -> Data {
        let requested = isTrue((try? JSONValue(data: arguments))?["past_days"])
        return BridgeCoding.editingResult(data) { result in
            guard let today = result["today"]?.stringValue.flatMap(CalendarDay.init(iso:)) else { return false }
            let earlier = earlierDayOffsets.map { today.adding(days: $0) }
            if method == BridgeMethod.tvCategories.rawValue {
                result["earlier_days"] = .array(enabled ? earlier.map { .string($0.iso) } : [])
                return true
            }
            guard case .array(let listed)? = result["days"] else { return false }
            if enabled, requested {
                let current = listed.compactMap { $0.stringValue.flatMap(CalendarDay.init(iso:)) }.filter { $0 >= today }
                let days = EarlierDays.merged(current, earlier: earlier)
                result["days"] = .array(days.map { .string($0.iso) })
                result["count"] = .number(Double(days.count))
                result["can_load_earlier"] = .bool(false)
                result["past_days"] = .bool(true)
                result["earlier_count"] = .number(Double(days.count - current.count))
            } else {
                result["can_load_earlier"] = .bool(enabled)
                result["past_days"] = .bool(false)
                result["earlier_count"] = .number(0)
            }
            return true
        }
    }

    private static func isTrue(_ value: JSONValue?) -> Bool {
        if case .bool(let flag)? = value {
            return flag
        }
        return false
    }

    /// `tv_categories` z przykładu, a w kategorii Sport także stacja „Polsat” z kategorii
    /// Popularne (`sportCategory`).
    static func sportCategoryWithPolsat(_ catalog: FixtureCatalog) -> MockResponse? {
        guard let entry = catalog.entry(named: "tv_categories.json"),
              var categories = try? BridgeCoding.decodeResult(TvCategories.self, from: entry.response, method: entry.method),
              let polsat = categories.categories.flatMap(\.sources).first(where: { $0.sourceId == "Polsat" }),
              let index = categories.categories.firstIndex(where: \.liveFilter)
        else {
            return nil
        }
        categories.categories[index].sources.append(polsat)
        categories.categories[index].count = categories.categories[index].sources.count
        return try? MockResponse.result(categories)
    }
}

/// Transport testów interfejsu: przykładowe odpowiedzi z `MockTransport` i ulubione
/// trzymane w pamięci, żeby dodanie i usunięcie stacji dawało w atrapie te same skutki
/// co w moście (`is_favorite` w listach stacji, komunikat z nazwą tej stacji, lista
/// `favorites_list`). Na starcie ulubionych nie ma.
public actor UITestTransport: BridgeTransport {
    public let mock: MockTransport
    private let scenario: UITestScenario
    private var favorites: [FavoritesListEntry] = []
    /// Ustawienie atrapy według wariantu; każde wywołanie najpierw na nie czeka, więc
    /// transport można utworzyć synchronicznie (przy starcie aplikacji).
    private let prepared: Task<Void, Never>

    public init(mock: MockTransport, scenario: UITestScenario = .standard) {
        self.mock = mock
        self.scenario = scenario
        self.prepared = Task { await scenario.configure(mock) }
    }

    public func call(method: String, arguments: Data) async throws -> Data {
        await prepared.value
        switch method {
        case BridgeMethod.favoriteAdd.rawValue:
            return try change(arguments, add: true)
        case BridgeMethod.favoriteRemove.rawValue:
            return try change(arguments, add: false)
        case BridgeMethod.favoritesList.rawValue:
            _ = try await mock.call(method: method, arguments: arguments) // zapis wywołania
            return try Self.success(FavoritesList(favorites: favorites))
        case BridgeMethod.listSources.rawValue, BridgeMethod.sourcesForDay.rawValue:
            let data = try await mock.call(method: method, arguments: arguments)
            let kind = (try? JSONValue(data: arguments))?["kind"]?.stringValue
            return markFavorites(data, kind: kind.map(ScheduleKind.init(rawValue:)))
        case BridgeMethod.getSchedule.rawValue, BridgeMethod.categorySchedule.rawValue:
            let data = try await mock.call(method: method, arguments: arguments)
            return UITestScenario.earlierPrograms(data, arguments: arguments, enabled: scenario == .earlierPrograms)
        case BridgeMethod.listDays.rawValue, BridgeMethod.daysForSource.rawValue, BridgeMethod.tvCategories.rawValue:
            let data = try await mock.call(method: method, arguments: arguments)
            return UITestScenario.earlierDays(data, method: method, arguments: arguments, enabled: scenario == .earlierDays)
        default:
            return try await mock.call(method: method, arguments: arguments)
        }
    }

    // MARK: ulubione

    private struct ChangeArguments: Decodable {
        let kind: ScheduleKind
        let source: Station
    }

    private func change(_ arguments: Data, add: Bool) throws -> Data {
        let parsed = try BridgeCoding.makeDecoder().decode(ChangeArguments.self, from: arguments)
        let favoriteKind: FavoriteKind
        let providerId: String
        let sourceId: String
        let name: String
        if parsed.kind == .favorites, let entry = parsed.source.favorite {
            favoriteKind = entry.kind
            providerId = entry.providerId
            sourceId = entry.sourceId
            name = entry.name ?? parsed.source.name
        } else if let kind = parsed.kind.favoriteKind {
            favoriteKind = kind
            providerId = parsed.source.providerId
            sourceId = parsed.source.sourceId
            name = parsed.source.name
        } else {
            return try BridgeCoding.errorResponse(BridgeError(
                code: .unsupported, message: "Ulubione obsługują tylko Telewizję i Radio."
            ))
        }
        let index = favorites.firstIndex { $0.kind == favoriteKind && $0.providerId == providerId && $0.sourceId == sourceId }
        let shownName = parsed.kind == .favorites ? parsed.source.name : name
        var changed = false
        var message: String?
        if add, index == nil {
            favorites.append(Self.entry(kind: favoriteKind, providerId: providerId, sourceId: sourceId, name: name))
            changed = true
            message = AnnouncementTexts.favoriteAdded(shownName)
        } else if !add, let index {
            favorites.remove(at: index)
            changed = true
            message = AnnouncementTexts.favoriteRemoved(shownName)
        }
        let result = FavoriteChange(
            changed: changed,
            isFavorite: add,
            message: message,
            favorite: FavoriteEntry(kind: favoriteKind, providerId: providerId, sourceId: sourceId, name: add ? name : nil),
            count: favorites.count
        )
        return try Self.success(result)
    }

    static func entry(kind: FavoriteKind, providerId: String, sourceId: String, name: String) -> FavoritesListEntry {
        let opaque = "{\"k\":\"\(kind.rawValue)\",\"p\":\"\(providerId)\",\"s\":\"\(sourceId)\"}"
        let source = Station(providerId: "favorites", sourceId: opaque, name: kind.namePrefix + name)
        return FavoritesListEntry(kind: kind, providerId: providerId, sourceId: sourceId, name: name, source: source)
    }

    /// Ustawia `is_favorite` stacji w odpowiedzi listy według ulubionych w pamięci.
    private func markFavorites(_ data: Data, kind: ScheduleKind?) -> Data {
        guard let favoriteKind = kind?.favoriteKind else { return data }
        let ids = Set(favorites.filter { $0.kind == favoriteKind }.map(\.stationID))
        return BridgeCoding.editingResult(data) { result in
            guard case .array(let sources)? = result["sources"] else { return false }
            result["sources"] = .array(sources.map { source in
                guard case .object(var station) = source,
                      let provider = station["provider_id"]?.stringValue,
                      let id = station["id"]?.stringValue
                else {
                    return source
                }
                station["is_favorite"] = .bool(ids.contains(StationID(providerId: provider, sourceId: id)))
                return .object(station)
            })
            return true
        }
    }

    private static func success<Value: Encodable>(_ value: Value) throws -> Data {
        BridgeCoding.successResponse(resultJSON: try BridgeCoding.makeEncoder().encode(value))
    }
}

/// Zaplecze testów interfejsu nad `UITestTransport`.
public struct UITestBackend: TransportBackend {
    public let uiTransport: UITestTransport

    public var transport: any BridgeTransport { uiTransport }

    public init(_ transport: UITestTransport) {
        self.uiTransport = transport
    }

    /// Atrapa z katalogu przykładów, ustawiona według wariantu.
    public init(catalog: FixtureCatalog, scenario: UITestScenario = .standard) {
        self.init(UITestTransport(mock: MockTransport(catalog: catalog), scenario: scenario))
    }
}
#endif
