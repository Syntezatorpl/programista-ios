import Foundation
import Observation

/// Dni z wynikami jednej stacji w zakładce Szukaj (rozwinięcie stacji w drzewie wyników
/// desktopu). Dni są już w wynikach, więc bez filtra ekran niczego nie wczytuje.
///
/// Krok 18: przy stacji typu „Telewizja” będącej kanałem sportowym (od kroku 19 — z kategorii
/// Sport, `LiveSportChannels`) — przełącznik „Pokaż tylko programy na żywo” (wspólny filtr aplikacji, `LiveSportFilter`). Gdy działa, lista
/// to dni, w których wśród znalezionych programów stacji jest transmisja na żywo (pozycja
/// z tym samym dniem i godziną rozpoczęcia co na liście transmisji Teleman.pl). Wyniki
/// każdego dnia daje `search_schedule` (wyniki są w pamięci mostu, bez sieci).
@MainActor
@Observable
public final class SearchSourceDaysModel {
    public let source: SearchSource
    public var selectedDay: CalendarDay?
    /// Dni z wynikami na żywo (liczone przy działającym filtrze).
    public private(set) var liveDays: LoadState<[CalendarDay]> = .idle

    private let search: SearchModel
    private let context: ModelContext
    @ObservationIgnored private let requests = RequestSequence()
    /// Lista transmisji i wyniki, dla których policzono `liveDays`.
    @ObservationIgnored private var computedKey: String?
    /// Liczba znalezionych transmisji na żywo (do ogłoszenia).
    @ObservationIgnored private var liveItemCount = 0
    @ObservationIgnored private let liveLatch = LiveChannelLatch()

    init(search: SearchModel, source: SearchSource, context: ModelContext) {
        self.search = search
        self.source = source
        self.context = context
    }

    /// Kanał sportowy z przełącznikiem; `nil` — ekran bez przełącznika. Krok 19: według
    /// kategorii Sport; może się pojawić po wejściu na ekran i potem nie znika (`LiveChannelLatch`).
    public var liveChannel: LiveSportChannel? {
        liveLatch.resolve(context.liveSportFilter.channel(for: source))
    }

    /// Tytuł ekranu: nazwa stacji (z dopiskiem typu, gdy most go dodał).
    public var title: String { search.daysTitle(for: source) }

    /// Przełącznik „Pokaż tylko programy na żywo” na ekranie.
    public var showsLiveToggle: Bool { liveChannel != nil }

    /// Stan przełącznika (wspólny filtr).
    public var liveOnly: Bool { showsLiveToggle && context.liveSportFilter.isOn }

    /// Trwa pobieranie listy transmisji albo liczenie dni.
    public var isLoadingLive: Bool {
        showsLiveToggle && (context.liveSportFilter.isLoading || liveDays.isLoading)
    }

    /// Lista pokazuje dni z wynikami na żywo.
    public var isLiveActive: Bool {
        showsLiveToggle && context.liveSportFilter.isActive && liveDays.value != nil
    }

    /// Komunikat pustej listy przy działającym filtrze.
    public var liveEmptyText: String? {
        isLiveActive && (liveDays.value ?? []).isEmpty ? UIText.noLiveSearchResults : nil
    }

    public var dayRows: [DayRow] {
        guard isLiveActive else { return search.dayRows(for: source) }
        return (liveDays.value ?? []).map { DayRow(day: $0, today: search.today) }
    }

    /// Identyfikatory do `FocusPlanner`: przełącznik (gdy jest) i wiersze dni.
    public var rowFocusIDs: [String] {
        let rows = dayRows.map { SearchModel.focusID($0.day) }
        return showsLiveToggle ? [LiveSportChannels.toggleFocusID] + rows : rows
    }

    /// Fokus: otwierany dzień, pierwszy dzień, a bez dni — przełącznik.
    public var preferredFocusRowID: String? {
        let rows = dayRows
        if let selectedDay, rows.contains(where: { $0.day == selectedDay }) {
            return SearchModel.focusID(selectedDay)
        }
        if let first = rows.first {
            return SearchModel.focusID(first.day)
        }
        return showsLiveToggle && isLiveActive ? LiveSportChannels.toggleFocusID : nil
    }

    public var isSettled: Bool { !isLoadingLive }

    public var focusSettleToken: String {
        "\(isLiveActive)|\(liveDays.phase)|" + dayRows.map(\.day.iso).joined(separator: ",")
    }

    /// Pojawienie się ekranu: przy działającym filtrze — dni z wynikami na żywo (ogłoszenie
    /// „Wczytano N dni.” albo „Brak transmisji na żywo wśród wyników tego kanału.”), jeśli
    /// lista transmisji albo wyniki zmieniły się od ostatniego liczenia.
    public func appeared() async {
        if source.kind == .tv {
            context.liveSportFilter.retrySportStationsIfFailed()
        }
        guard showsLiveToggle, context.liveSportFilter.isActive, computedKey != currentKey else { return }
        guard await computeLiveDays() else { return }
        let count = liveDays.value?.count ?? 0
        context.announce(.finished(AnnouncementTexts.loaded(count, .day, emptyText: UIText.noLiveSearchResults)))
    }

    /// Przełącznik: włączenie pobiera listę transmisji i liczy dni z wynikami na żywo
    /// („Pobrano transmisje na żywo: N.” — znalezione transmisje kanału — albo „Brak transmisji
    /// na żywo wśród wyników tego kanału.”); wyłączenie — „Wyłączono filtr programów
    /// sportowych na żywo.” i znów wszystkie dni z wynikami.
    public func setLiveOnly(_ enabled: Bool) async {
        guard showsLiveToggle else { return }
        let filter = context.liveSportFilter
        guard enabled else {
            requests.invalidate()
            await filter.setOn(false, announcesResult: false)
            return
        }
        guard await filter.setOn(true, announcesResult: false), await computeLiveDays() else { return }
        context.announce(.finished(liveItemCount == 0 ? UIText.noLiveSearchResults : UIText.liveBroadcastsFetched(liveItemCount)))
    }

    /// Klucz danych liczenia: lista transmisji i wyniki wyszukiwania.
    private var currentKey: String {
        "\(context.liveSportFilter.revision)|\(search.results?.searchId ?? "-")|\(search.results?.count ?? 0)"
    }

    /// Liczy dni z wynikami na żywo; `false` — przerwane albo błąd (ogłoszony).
    private func computeLiveDays() async -> Bool {
        guard let liveChannel, let list = context.liveSportFilter.activeList,
              let searchId = search.results?.searchId
        else {
            return false
        }
        let request = requests.begin()
        let key = currentKey
        liveDays = liveDays.startingLoad()
        let backend = context.backend
        let source = self.source
        let days = search.dayRows(for: source).map(\.day)
        let outcome = await context.run(requests, request, startAnnouncement: nil) {
            var found: [LiveDayCount] = []
            for day in days {
                let result = try await backend.searchSchedule(searchId: searchId, source: source, day: day)
                let count = result.items.filter { list.isLive($0, on: liveChannel) }.count
                if count > 0 {
                    found.append(LiveDayCount(day: day, count: count))
                }
            }
            return found
        }
        switch outcome {
        case .superseded(let cancelled):
            if cancelled { liveDays = liveDays.cancellingLoad() }
            return false
        case .failure(let error, _):
            liveDays = .idle
            computedKey = nil
            context.announce(.failed(AnnouncementTexts.error(error.message)))
            return false
        case .success(let found, _):
            liveDays = .loaded(found.map(\.day))
            liveItemCount = found.reduce(0) { $0 + $1.count }
            computedKey = key
            if let selectedDay, !found.contains(where: { $0.day == selectedDay }) {
                self.selectedDay = nil
            }
            return true
        }
    }

    /// Wyniki stacji w dniu (`search_schedule`; przy działającym filtrze — tylko na żywo).
    public func makeProgramList(day: CalendarDay) -> ProgramListModel? {
        search.makeProgramList(source: source, day: day)
    }
}

/// Dzień z liczbą znalezionych transmisji na żywo.
struct LiveDayCount: Sendable {
    let day: CalendarDay
    let count: Int
}

extension SearchModel {
    /// Ekran dni z wynikami jednej stacji (krok 18: z przełącznikiem przy kanale sportowym).
    public func makeSourceDays(_ source: SearchSource) -> SearchSourceDaysModel {
        SearchSourceDaysModel(search: self, source: source, context: context)
    }
}
