import Foundation
import Observation

/// Widok „wg kategorii” zakładki Telewizja z przełącznikiem „Pokaż tylko programy
/// na żywo” w kategorii Sport (`TvTab` desktopu): kategoria → stacje → dni → programy.
@MainActor
@Observable
public final class CategoryBrowserModel {
    public private(set) var state: LoadState<TvCategories> = .idle
    /// Filtr stacji po nazwie; kategorie bez pasujących stacji są ukryte.
    public var stationFilter = ""
    public var selectedCategoryID: String?
    public private(set) var today: CalendarDay

    private let context: ModelContext
    private let requests = RequestSequence()

    /// Stan przełącznika „Pokaż tylko programy na żywo”. Od kroku 18 to wspólny filtr
    /// aplikacji (`ModelContext.liveSportFilter`), ten sam co przy kanałach sportowych.
    public var liveOnly: Bool { context.liveSportFilter.isOn }
    /// Lista transmisji na żywo wspólnego filtra.
    public var liveSport: LoadState<LiveSport> { context.liveSportFilter.broadcasts }

    public init(context: ModelContext) {
        self.context = context
        self.today = context.today()
    }

    public var categories: [TvCategory] { state.value?.categories ?? [] }

    /// Kategorie po filtrze stacji (desktop ukrywa kategorie bez pasujących stacji).
    public var categoryRows: [CategoryRow] {
        categories.compactMap { category in
            let count = stations(in: category).count
            if count == 0, !StationFilter.normalized(stationFilter).isEmpty {
                return nil
            }
            return CategoryRow(category: category, stationCount: count)
        }
    }

    /// Czy w kategorii działa filtr na żywo (przełącznik widoczny tylko w niej).
    public func showsLiveToggle(for category: TvCategory) -> Bool {
        category.liveFilter
    }

    /// Czy kategoria pokazuje teraz tylko transmisje na żywo.
    public func isLiveActive(in category: TvCategory) -> Bool {
        category.liveFilter && liveOnly && liveSport.value != nil
    }

    /// Stacje kategorii po filtrze; w Sporcie z filtrem — stacje z transmisjami.
    public func stations(in category: TvCategory) -> [Station] {
        let base = isLiveActive(in: category) ? (liveSport.value?.sources ?? []) : category.sources
        return StationFilter.apply(stationFilter, to: base)
    }

    public func stationRows(in category: TvCategory) -> [StationRow] {
        stations(in: category).map { StationRow(station: $0, supportsFavorites: true) }
    }

    /// Dni stacji: dni Teleman, a w Sporcie z filtrem — dni transmisji stacji.
    public func days(for station: Station, in category: TvCategory) -> [CalendarDay] {
        if isLiveActive(in: category) {
            if let live = liveSport.value?.sources.first(where: { $0.id == station.id }) {
                return live.days ?? []
            }
            return station.days ?? []
        }
        return state.value?.days ?? []
    }

    public func dayRows(for station: Station, in category: TvCategory) -> [DayRow] {
        days(for: station, in: category).map { DayRow(day: $0, today: today) }
    }

    /// Krok 28: minione dni stacji kategorii (dni Teleman.pl z `earlier_days`); w Sporcie
    /// z filtrem na żywo — żadnych (dni transmisji to wycinek listy transmisji).
    public func earlierDays(for station: Station, in category: TvCategory) -> [CalendarDay] {
        guard !isLiveActive(in: category) else { return [] }
        let days = Set(days(for: station, in: category))
        return (state.value?.earlierDays ?? []).filter { !days.contains($0) }
    }

    public func load(forceRefresh: Bool = false) async {
        let request = requests.begin()
        state = state.startingLoad()
        let backend = context.backend
        let force = context.consumeForceRefresh(forceRefresh)
        let outcome = await context.run(requests, request, startAnnouncement: AnnouncementTexts.loadingCategories) {
            try await backend.tvCategories(forceRefresh: force)
        }
        switch outcome {
        case .superseded(let cancelled):
            if cancelled { state = state.cancellingLoad() }
            return
        case .failure(let error, _):
            state = state.failing(with: error)
            context.announce(.failed(AnnouncementTexts.error(error.message)))
        case .success(let result, _):
            today = result.today
            if result.categories.isEmpty {
                let message = result.emptyMessage ?? UIText.noCategories
                state = .empty(message: message)
                context.announce(.finished(message))
            } else {
                state = .loaded(result)
                // Krok 19: ta sama lista stacji kategorii Sport co reguła przełącznika przy kanałach.
                context.liveSportFilter.updateSportStations(from: result)
                if let selectedCategoryID, !result.categories.contains(where: { $0.id == selectedCategoryID }) {
                    self.selectedCategoryID = nil
                }
                context.announce(.finished(
                    AnnouncementTexts.loaded(result.categories.count, .category, emptyText: UIText.noCategories)
                ))
            }
            // „Odśwież” w kategorii Sport z filtrem pobiera też listę transmisji.
            if liveOnly, force {
                await context.liveSportFilter.reload(forceRefresh: true, announcesResult: true)
            }
        }
    }

    /// Przełącznik „Pokaż tylko programy na żywo”. Przy błędzie wraca do poprzedniego
    /// stanu, jak desktop (odznacza pole i przywraca listę). Ogłasza wynik mostu
    /// („Pobrano transmisje na żywo: 3.”) albo „Wyłączono filtr programów sportowych na żywo.”.
    public func setLiveOnly(_ enabled: Bool) async {
        await context.liveSportFilter.setOn(enabled, announcesResult: true)
    }

    public func toggleFavorite(_ station: Station) async {
        guard let change = await FavoriteActions.toggle(station, kind: .tv, context: context) else { return }
        guard var result = state.value else { return }
        result.categories = result.categories.map { category in
            var copy = category
            copy.sources = category.sources.map { item in
                guard item.id == station.id else { return item }
                var updated = item
                updated.isFavorite = change.isFavorite
                return updated
            }
            return copy
        }
        state = .loaded(result)
    }

    public func makeProgramList(category: TvCategory, station: Station, day: CalendarDay) -> ProgramListModel {
        ProgramListModel(
            source: .category(categoryId: category.id, station: station, day: day, liveOnly: isLiveActive(in: category)),
            context: context
        )
    }
}

/// Okno „Teraz w TV”: sekcje „Teraz” i „Za chwilę” z licznikami (`NowTvDialog`).
@MainActor
@Observable
public final class NowTvModel {
    public private(set) var state: LoadState<NowTvResult> = .idle
    public var selectedRowID: String?

    private let context: ModelContext
    private let requests = RequestSequence()

    public init(context: ModelContext) {
        self.context = context
    }

    private var result: NowTvResult? {
        if let value = state.value {
            return value
        }
        return nil
    }

    public var rows: [NowTvRow] { NowTvRow.makeRows(result?.items ?? []) }
    public var currentRows: [NowTvRow] { rows.filter(\.item.isCurrent) }
    public var upcomingRows: [NowTvRow] { rows.filter { !$0.item.isCurrent } }

    /// „Teraz, 2 programy”.
    public var currentHeader: String {
        VoiceOverLabels.nowTvSectionHeader(current: true, count: currentRows.count)
    }

    /// „Za chwilę, 1 program”.
    public var upcomingHeader: String {
        VoiceOverLabels.nowTvSectionHeader(current: false, count: upcomingRows.count)
    }

    /// Wiersz stanu nad listą (desktop: etykieta stanu okna).
    public private(set) var statusText = ""

    /// Tekst panelu szczegółów, gdy nie ma wybranej pozycji.
    public var placeholderText: String? {
        switch state {
        case .idle: return nil
        case .loading(let previous): return previous == nil ? UIText.nowTvLoadingDetails : nil
        case .loaded: return nil
        case .empty(let message): return message
        case .failed(let error, _), .retrying(let error, _): return UIText.nowTvErrorDetails(error.message)
        }
    }

    public var preferredFocusRowID: String? {
        if let selectedRowID, rows.contains(where: { $0.id == selectedRowID }) {
            return selectedRowID
        }
        return rows.first?.id
    }

    /// Pierwsze otwarcie — `false`; przycisk „Odśwież” — `true` (jak desktop).
    public func load(forceRefresh: Bool = false) async {
        let request = requests.begin()
        state = state.startingLoad()
        statusText = UIText.nowTvLoadingStatus
        let backend = context.backend
        let outcome = await context.run(requests, request, startAnnouncement: AnnouncementTexts.loadingNowTv) {
            try await backend.nowTv(forceRefresh: forceRefresh)
        }
        switch outcome {
        case .superseded(let cancelled):
            if cancelled { state = state.cancellingLoad() }
            return
        case .failure(let error, _):
            state = .failed(error, previous: nil)
            statusText = UIText.nowTvFailedStatus
            context.announce(.failed(AnnouncementTexts.error(error.message)))
        case .success(let result, _):
            statusText = result.statusText
            if result.items.isEmpty {
                let message = result.emptyMessage ?? "Teleman.pl nie zwrócił żadnych programów."
                state = .empty(message: message)
                selectedRowID = nil
                context.announce(.finished(message))
            } else {
                state = .loaded(result)
                if let selectedRowID, !rows.contains(where: { $0.id == selectedRowID }) {
                    self.selectedRowID = nil
                }
                context.announce(.finished(result.statusText))
            }
        }
    }

    public func makeDetails(for row: NowTvRow) -> ProgramDetailsModel {
        ProgramDetailsModel(source: .nowTv(item: row.item), context: context)
    }
}

/// Zakładka „Programy TV z udogodnieniami”: filtry AD/JM/N z zapisem, analiza
/// udogodnień jako zadanie w tle z postępem i anulowaniem, a listy przez
/// `browser` (rodzaj `tv_accessibility`).
@MainActor
@Observable
public final class TvAccessibilityModel {
    public enum AnalysisPhase: Hashable, Sendable {
        case idle
        case running
        case finished
        case cancelled
        case failed
    }

    public let browser: ScheduleBrowserModel
    public private(set) var filters = AccessibilityFilters()
    public private(set) var job: A11yJobStatus?
    public private(set) var analysis: AnalysisPhase = .idle
    public private(set) var analysisError: BridgeError?
    /// Czy trwa zapis filtrów.
    public private(set) var isSavingFilters = false
    /// Czy ogłaszać przebieg analizy i wynik list (start, postęp, koniec, przerwanie, błąd).
    /// Krok 11: analiza rusza w tle zaraz po starcie aplikacji (jak na desktopie), także gdy
    /// użytkownik jest w innej zakładce — wtedy bez ogłoszeń, żeby VoiceOver nie mówił
    /// o udogodnieniach na ekranie Telewizji. Zakładka na ekranie włącza ogłoszenia.
    @ObservationIgnored public var announcesWork = true

    /// Ile milisekund most czeka w jednym `a11y_index_status` (zalecane 500–1000).
    public let pollWaitMilliseconds: Int

    private let context: ModelContext
    private let analysisRequests = RequestSequence()
    private let filterRequests = RequestSequence()
    private var lastAnnouncedPercent: Int?

    public init(context: ModelContext, pollWaitMilliseconds: Int = 800) {
        self.context = context
        self.pollWaitMilliseconds = pollWaitMilliseconds
        self.browser = ScheduleBrowserModel(kind: .tvAccessibility, context: context)
    }

    public var isAnalyzing: Bool { analysis == .running }

    /// Postęp 0…1 dla paska postępu (brak, gdy nie ma zadania).
    public var progressFraction: Double? {
        guard let percent = job?.percent else { return nil }
        return Double(max(0, min(100, percent))) / 100
    }

    /// Wartość paska postępu dla VoiceOver: „22 procent, krok 4 z 18”.
    public var progressValueText: String? {
        job.map(VoiceOverLabels.analysisProgressValue)
    }

    /// Tekst stanu analizy (komunikat mostu).
    public var statusText: String? {
        if let analysisError {
            return AnnouncementTexts.error(analysisError.message)
        }
        return job?.message
    }

    /// Pola wyboru „Audiodeskrypcja”, „Język migowy”, „Napisy”.
    public func isFilterEnabled(_ feature: AccessibilityFeature) -> Bool {
        filters.isEnabled(feature)
    }

    /// Wejście do zakładki: filtry z ustawień, potem gotowy indeks albo nowa analiza
    /// (desktop liczy indeks przy każdym wczytaniu list zakładki).
    public func load() async {
        do {
            filters = try await context.backend.settings().tvAccessibilityFilters
        } catch {
            // Bez ustawień zostają domyślne filtry; listy i tak pokażą filtry mostu.
        }
        let status: A11yJobStatus
        do {
            status = try await context.backend.a11yIndexStatus(jobId: nil, waitMilliseconds: 0)
        } catch {
            await startAnalysis()
            return
        }
        job = status
        if status.ready {
            analysis = .finished
            await browser.load(announce: announcesWork)
        } else if status.state == .running, let jobId = status.jobId {
            analysis = .running
            await poll(jobId: jobId, request: analysisRequests.begin())
        } else {
            await startAnalysis()
        }
    }

    /// Uruchamia analizę (`a11y_index_start`) i odpytuje postęp do końca.
    /// „Wymuś odświeżenie” zakładki to `forceRefresh: true`.
    public func startAnalysis(forceRefresh: Bool = false, rebuild: Bool = false) async {
        let request = analysisRequests.begin()
        analysis = .running
        analysisError = nil
        lastAnnouncedPercent = nil
        // Start z opóźnieniem (na ciepłym cache analiza trwa około sekundy).
        let announceTask = context.scheduleStartAnnouncement(AnnouncementTexts.analyzing) { [weak self] in
            guard let self else { return false }
            return self.announcesWork && self.analysis == .running && self.analysisRequests.isCurrent(request)
        }
        defer { announceTask.cancel() }
        do {
            let status = try await context.backend.a11yIndexStart(forceRefresh: forceRefresh, rebuild: rebuild)
            guard analysisRequests.isCurrent(request) else { return }
            job = status
            if status.state == .running, let jobId = status.jobId {
                await poll(jobId: jobId, request: request)
            } else {
                await finish(status, request: request)
            }
        } catch {
            guard analysisRequests.isCurrent(request) else { return }
            fail(BridgeError.wrapping(error))
        }
    }

    /// Przycisk przerwania: ustawia flagę w moście; stan zmieni się na `cancelled`
    /// w kolejnym odpytaniu.
    public func cancelAnalysis() async {
        guard let jobId = job?.jobId, analysis == .running else { return }
        do {
            let status = try await context.backend.a11yIndexCancel(jobId: jobId)
            if analysis == .running {
                job = status
            }
        } catch {
            context.announce(.failed(AnnouncementTexts.error(BridgeError.wrapping(error).message)))
        }
    }

    /// Zmiana pola wyboru filtra: zapis w ustawieniach, potem listy od nowa (bez nowej
    /// analizy). Przy błędzie zapisu pole wraca do poprzedniej wartości.
    public func setFilter(_ feature: AccessibilityFeature, enabled: Bool) async {
        let previous = filters
        let updated = filters.setting(feature, to: enabled)
        filters = updated
        let request = filterRequests.begin()
        isSavingFilters = true
        defer {
            if filterRequests.isCurrent(request) {
                isSavingFilters = false
            }
        }
        do {
            let settings = try await context.backend.updateSettings(.accessibilityFilters(updated))
            guard filterRequests.isCurrent(request) else { return }
            filters = settings.tvAccessibilityFilters
            context.accessibilityFiltersDidChange()
            if analysis == .finished {
                await browser.load(announce: false)
            }
        } catch {
            guard filterRequests.isCurrent(request) else { return }
            filters = previous
            context.announce(.failed(UIText.filtersSaveFailed))
        }
    }

    private func poll(jobId: String, request: Int) async {
        var current = jobId
        while analysisRequests.isCurrent(request), !Task.isCancelled {
            let status: A11yJobStatus
            do {
                status = try await context.backend.a11yIndexStatus(jobId: current, waitMilliseconds: pollWaitMilliseconds)
            } catch {
                guard analysisRequests.isCurrent(request) else { return }
                fail(BridgeError.wrapping(error))
                return
            }
            guard analysisRequests.isCurrent(request) else { return }
            job = status
            if let jobId = status.jobId {
                current = jobId
            }
            if status.state == .running {
                announceMilestone(status)
                continue
            }
            await finish(status, request: request)
            return
        }
    }

    private func announceMilestone(_ status: A11yJobStatus) {
        guard let percent = status.percent else { return }
        if let milestone = AnnouncementPolicy.analysisMilestone(previousPercent: lastAnnouncedPercent, currentPercent: percent) {
            lastAnnouncedPercent = milestone
            say(.progress(AnnouncementTexts.analysisProgress(percent: milestone)))
        }
    }

    private func finish(_ status: A11yJobStatus, request: Int) async {
        switch status.state {
        case .done:
            analysis = .finished
            filters = AccessibilityFilters(ad: status.filters.ad, jm: status.filters.jm, n: status.filters.n)
            await browser.load(announce: false)
            guard analysisRequests.isCurrent(request) else { return }
            if let error = browser.stations.error {
                say(.failed(AnnouncementTexts.error(error.message)))
            } else {
                say(.finished(AnnouncementTexts.analysisFinished(
                    stations: browser.stations.value?.count ?? 0,
                    days: browser.days.value?.count ?? 0
                )))
            }
        case .cancelled:
            analysis = .cancelled
            say(.finished(status.message))
        case .failed:
            fail(status.error?.bridgeError ?? BridgeError(code: .internalError, message: status.message))
        default:
            // `none`: zadanie zniknęło (np. ponowne `init`) — trzeba zacząć od nowa.
            analysis = .idle
        }
    }

    private func fail(_ error: BridgeError) {
        analysis = .failed
        analysisError = error
        say(.failed(AnnouncementTexts.error(error.message)))
    }

    /// Ogłoszenie przebiegu analizy — tylko gdy zakładka jest na ekranie (`announcesWork`).
    private func say(_ announcement: Announcement) {
        guard announcesWork else { return }
        context.announce(announcement)
    }
}
