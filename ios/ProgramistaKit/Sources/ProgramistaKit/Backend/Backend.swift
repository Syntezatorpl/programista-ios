import Foundation

/// Typowane zaplecze: po jednej metodzie na każdą metodę mostu. Modele widoków znają
/// tylko ten protokół. Błędy mostu przychodzą jako `BridgeError` z polskim komunikatem.
public protocol Backend: Sendable {
    // start
    func ping() async throws -> PingInfo
    func initialize(_ arguments: InitArguments) async throws -> InitResult
    // ramówki: rodzaje `tv`, `tv_accessibility`, `radio`, `favorites`
    func listSources(kind: ScheduleKind, forceRefresh: Bool) async throws -> SourceList
    /// Krok 28: `pastDays` — z minionymi dniami (`past_days`).
    func listDays(kind: ScheduleKind, forceRefresh: Bool, pastDays: Bool) async throws -> DayList
    func daysForSource(kind: ScheduleKind, source: Station, forceRefresh: Bool, pastDays: Bool) async throws -> StationDays
    func sourcesForDay(kind: ScheduleKind, day: CalendarDay, forceRefresh: Bool, pastDays: Bool) async throws -> DayStations
    /// Krok 20: `fullDay` — z wcześniejszymi programami dzisiejszej ramówki (`full_day`).
    func schedule(kind: ScheduleKind, source: Station, day: CalendarDay, forceRefresh: Bool, fullDay: Bool) async throws -> ScheduleResult
    func details(kind: ScheduleKind, item: ScheduleItem, forceRefresh: Bool) async throws -> ScheduleDetails
    // Teraz w TV i widok „wg kategorii”
    func nowTv(forceRefresh: Bool) async throws -> NowTvResult
    func nowTvDetails(item: NowTvItem, forceRefresh: Bool) async throws -> NowTvDetails
    func tvCategories(forceRefresh: Bool) async throws -> TvCategories
    func liveSport(forceRefresh: Bool) async throws -> LiveSport
    func categorySchedule(categoryId: String, source: Station, day: CalendarDay, liveOnly: Bool, forceRefresh: Bool, fullDay: Bool) async throws -> CategorySchedule
    func categoryDetails(item: ScheduleItem, forceRefresh: Bool) async throws -> DetailsText
    // analiza udogodnień
    func a11yIndexStart(forceRefresh: Bool, rebuild: Bool) async throws -> A11yJobStatus
    func a11yIndexStatus(jobId: String?, waitMilliseconds: Int) async throws -> A11yJobStatus
    func a11yIndexCancel(jobId: String) async throws -> A11yJobStatus
    // wyszukiwanie
    func search(query: String, kinds: [ContentKind]?) async throws -> SearchResults
    func searchMore(searchId: String) async throws -> SearchResults
    func searchSchedule(searchId: String, source: SearchSource, day: CalendarDay) async throws -> SearchSchedule
    func searchDetails(item: ScheduleItem) async throws -> SearchDetails
    // archiwum
    func archiveYears() async throws -> ArchiveYears
    func archiveDaysInMonth(year: Int, month: Int, forceRefresh: Bool) async throws -> ArchiveMonthDays
    func archiveSourcesForDay(day: CalendarDay, forceRefresh: Bool) async throws -> ArchiveDayStations
    func archiveSchedule(source: Station, day: CalendarDay, forceRefresh: Bool) async throws -> ArchiveSchedule
    // ulubione
    func favoritesList() async throws -> FavoritesList
    func favoriteAdd(kind: ScheduleKind, source: Station) async throws -> FavoriteChange
    func favoriteRemove(kind: ScheduleKind, source: Station) async throws -> FavoriteChange
    // ustawienia
    func settings() async throws -> Settings
    func updateSettings(_ update: SettingsUpdate) async throws -> Settings
    // dane i dostawcy
    func updateProviders(forceCheck: Bool) async throws -> UpdateProvidersResult
    func providersStatus() async throws -> ProvidersStatus
    func clearCache() async throws -> MessageResult
    func logPath() async throws -> LogFiles
    // zgłoszenia
    func diagnostics() async throws -> Diagnostics
    func feedbackPrepare(_ request: FeedbackRequest) async throws -> PreparedFeedback
    // testy własne z kroku 2
    func selftestCache() async throws -> CacheSelftest
    func selftestHTTPS(url: String?) async throws -> HttpsSelftest
}

/// Krok 20: wywołania bez wcześniejszych programów (`full_day`) — jak przed krokiem 20.
/// Krok 28: listy dni bez minionych dni (`past_days`) — jak przed krokiem 28.
extension Backend {
    public func listDays(kind: ScheduleKind, forceRefresh: Bool) async throws -> DayList {
        try await listDays(kind: kind, forceRefresh: forceRefresh, pastDays: false)
    }

    public func daysForSource(kind: ScheduleKind, source: Station, forceRefresh: Bool) async throws -> StationDays {
        try await daysForSource(kind: kind, source: source, forceRefresh: forceRefresh, pastDays: false)
    }

    public func sourcesForDay(kind: ScheduleKind, day: CalendarDay, forceRefresh: Bool) async throws -> DayStations {
        try await sourcesForDay(kind: kind, day: day, forceRefresh: forceRefresh, pastDays: false)
    }

    public func schedule(kind: ScheduleKind, source: Station, day: CalendarDay, forceRefresh: Bool) async throws -> ScheduleResult {
        try await schedule(kind: kind, source: source, day: day, forceRefresh: forceRefresh, fullDay: false)
    }

    public func categorySchedule(
        categoryId: String, source: Station, day: CalendarDay, liveOnly: Bool, forceRefresh: Bool
    ) async throws -> CategorySchedule {
        try await categorySchedule(
            categoryId: categoryId, source: source, day: day, liveOnly: liveOnly, forceRefresh: forceRefresh, fullDay: false
        )
    }
}

/// Zaplecze zbudowane na transporcie: koduje argumenty, woła transport i odczytuje
/// odpowiedź. Wszystkie metody `Backend` mają tu wspólną implementację, więc atrapa
/// (`MockBackend`) i prawdziwe zaplecze (krok 6) przechodzą przez ten sam kod.
public protocol TransportBackend: Backend {
    var transport: any BridgeTransport { get }
}

extension TransportBackend {
    /// Wywołanie dowolnej metody mostu z dowolnymi argumentami.
    public func invoke<Arguments: Encodable & Sendable, Result: Decodable & Sendable>(
        _ method: BridgeMethod, _ arguments: Arguments, as type: Result.Type = Result.self
    ) async throws -> Result {
        let data = try BridgeCoding.encodeArguments(arguments, method: method.rawValue)
        let response: Data
        do {
            response = try await transport.call(method: method.rawValue, arguments: data)
        } catch let error as BridgeError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw BridgeError.wrapping(error)
        }
        return try BridgeCoding.decodeResult(type, from: response, method: method.rawValue)
    }

    public func ping() async throws -> PingInfo {
        try await invoke(.ping, BridgeArguments())
    }

    public func initialize(_ arguments: InitArguments) async throws -> InitResult {
        try await invoke(.initialize, arguments)
    }

    public func listSources(kind: ScheduleKind, forceRefresh: Bool) async throws -> SourceList {
        try await invoke(.listSources, ["kind": kind, "force_refresh": forceRefresh] as BridgeArguments)
    }

    // Krok 28: `past_days` tylko wtedy, gdy prawda — wywołania bez minionych dni są takie jak
    // przed krokiem 28 (te same argumenty, te same przykłady atrapy).
    public func listDays(kind: ScheduleKind, forceRefresh: Bool, pastDays: Bool) async throws -> DayList {
        var arguments: BridgeArguments = ["kind": kind, "force_refresh": forceRefresh]
        if pastDays {
            arguments.set("past_days", true)
        }
        return try await invoke(.listDays, arguments)
    }

    public func daysForSource(kind: ScheduleKind, source: Station, forceRefresh: Bool, pastDays: Bool) async throws -> StationDays {
        var arguments: BridgeArguments = ["kind": kind, "source": source, "force_refresh": forceRefresh]
        if pastDays {
            arguments.set("past_days", true)
        }
        return try await invoke(.daysForSource, arguments)
    }

    public func sourcesForDay(kind: ScheduleKind, day: CalendarDay, forceRefresh: Bool, pastDays: Bool) async throws -> DayStations {
        var arguments: BridgeArguments = ["kind": kind, "day": day, "force_refresh": forceRefresh]
        if pastDays {
            arguments.set("past_days", true)
        }
        return try await invoke(.sourcesForDay, arguments)
    }

    public func schedule(kind: ScheduleKind, source: Station, day: CalendarDay, forceRefresh: Bool, fullDay: Bool) async throws -> ScheduleResult {
        var arguments: BridgeArguments = ["kind": kind, "source": source, "day": day, "force_refresh": forceRefresh]
        if fullDay {
            // Tylko gdy potrzeba — argumenty zwykłego wywołania bez zmian (przykłady, atrapy).
            arguments.set("full_day", true)
        }
        return try await invoke(.getSchedule, arguments)
    }

    public func details(kind: ScheduleKind, item: ScheduleItem, forceRefresh: Bool) async throws -> ScheduleDetails {
        try await invoke(.getDetails, ["kind": kind, "item": item, "force_refresh": forceRefresh] as BridgeArguments)
    }

    public func nowTv(forceRefresh: Bool) async throws -> NowTvResult {
        try await invoke(.nowTv, ["force_refresh": forceRefresh] as BridgeArguments)
    }

    public func nowTvDetails(item: NowTvItem, forceRefresh: Bool) async throws -> NowTvDetails {
        try await invoke(.nowTvDetails, ["item": item, "force_refresh": forceRefresh] as BridgeArguments)
    }

    public func tvCategories(forceRefresh: Bool) async throws -> TvCategories {
        try await invoke(.tvCategories, ["force_refresh": forceRefresh] as BridgeArguments)
    }

    public func liveSport(forceRefresh: Bool) async throws -> LiveSport {
        try await invoke(.liveSport, ["force_refresh": forceRefresh] as BridgeArguments)
    }

    public func categorySchedule(
        categoryId: String, source: Station, day: CalendarDay, liveOnly: Bool, forceRefresh: Bool, fullDay: Bool
    ) async throws -> CategorySchedule {
        var arguments: BridgeArguments = [
            "category_id": categoryId, "source": source, "day": day,
            "live_only": liveOnly, "force_refresh": forceRefresh,
        ]
        if fullDay {
            arguments.set("full_day", true)
        }
        return try await invoke(.categorySchedule, arguments)
    }

    public func categoryDetails(item: ScheduleItem, forceRefresh: Bool) async throws -> DetailsText {
        try await invoke(.categoryDetails, ["item": item, "force_refresh": forceRefresh] as BridgeArguments)
    }

    public func a11yIndexStart(forceRefresh: Bool, rebuild: Bool) async throws -> A11yJobStatus {
        try await invoke(.a11yIndexStart, ["force_refresh": forceRefresh, "rebuild": rebuild] as BridgeArguments)
    }

    public func a11yIndexStatus(jobId: String?, waitMilliseconds: Int) async throws -> A11yJobStatus {
        try await invoke(.a11yIndexStatus, ["job_id": jobId, "wait_ms": waitMilliseconds] as BridgeArguments)
    }

    public func a11yIndexCancel(jobId: String) async throws -> A11yJobStatus {
        try await invoke(.a11yIndexCancel, ["job_id": jobId] as BridgeArguments)
    }

    public func search(query: String, kinds: [ContentKind]?) async throws -> SearchResults {
        try await invoke(.search, ["query": query, "kinds": kinds] as BridgeArguments)
    }

    public func searchMore(searchId: String) async throws -> SearchResults {
        try await invoke(.searchMore, ["search_id": searchId] as BridgeArguments)
    }

    public func searchSchedule(searchId: String, source: SearchSource, day: CalendarDay) async throws -> SearchSchedule {
        try await invoke(.searchSchedule, ["search_id": searchId, "source": source, "day": day] as BridgeArguments)
    }

    public func searchDetails(item: ScheduleItem) async throws -> SearchDetails {
        try await invoke(.searchDetails, ["item": item] as BridgeArguments)
    }

    public func archiveYears() async throws -> ArchiveYears {
        try await invoke(.archiveYears, BridgeArguments())
    }

    public func archiveDaysInMonth(year: Int, month: Int, forceRefresh: Bool) async throws -> ArchiveMonthDays {
        try await invoke(
            .archiveDaysInMonth, ["year": year, "month": month, "force_refresh": forceRefresh] as BridgeArguments
        )
    }

    public func archiveSourcesForDay(day: CalendarDay, forceRefresh: Bool) async throws -> ArchiveDayStations {
        try await invoke(.archiveSourcesForDay, ["day": day, "force_refresh": forceRefresh] as BridgeArguments)
    }

    public func archiveSchedule(source: Station, day: CalendarDay, forceRefresh: Bool) async throws -> ArchiveSchedule {
        try await invoke(
            .archiveSchedule, ["source": source, "day": day, "force_refresh": forceRefresh] as BridgeArguments
        )
    }

    public func favoritesList() async throws -> FavoritesList {
        try await invoke(.favoritesList, BridgeArguments())
    }

    public func favoriteAdd(kind: ScheduleKind, source: Station) async throws -> FavoriteChange {
        try await invoke(.favoriteAdd, ["kind": kind, "source": source] as BridgeArguments)
    }

    public func favoriteRemove(kind: ScheduleKind, source: Station) async throws -> FavoriteChange {
        try await invoke(.favoriteRemove, ["kind": kind, "source": source] as BridgeArguments)
    }

    public func settings() async throws -> Settings {
        try await invoke(.getSettings, BridgeArguments())
    }

    public func updateSettings(_ update: SettingsUpdate) async throws -> Settings {
        try await invoke(.setSettings, update)
    }

    public func updateProviders(forceCheck: Bool) async throws -> UpdateProvidersResult {
        try await invoke(.updateProviders, ["force_check": forceCheck] as BridgeArguments)
    }

    public func providersStatus() async throws -> ProvidersStatus {
        try await invoke(.providersStatus, BridgeArguments())
    }

    public func clearCache() async throws -> MessageResult {
        try await invoke(.clearCache, BridgeArguments())
    }

    public func logPath() async throws -> LogFiles {
        try await invoke(.logPath, BridgeArguments())
    }

    public func diagnostics() async throws -> Diagnostics {
        try await invoke(.diagnostics, BridgeArguments())
    }

    public func feedbackPrepare(_ request: FeedbackRequest) async throws -> PreparedFeedback {
        try await invoke(.feedbackPrepare, request)
    }

    public func selftestCache() async throws -> CacheSelftest {
        try await invoke(.selftestCache, BridgeArguments())
    }

    public func selftestHTTPS(url: String?) async throws -> HttpsSelftest {
        try await invoke(.selftestHttps, ["url": url] as BridgeArguments)
    }
}

/// Zaplecze nad dowolnym transportem. W kroku 6: `BridgeBackend(transport: PythonTransport())`.
public struct BridgeBackend: TransportBackend {
    public let transport: any BridgeTransport

    public init(transport: any BridgeTransport) {
        self.transport = transport
    }
}
