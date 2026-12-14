import Foundation
import Observation

/// Dni stacji (widok „wg kanałów”: rozwinięcie stacji, `days_for_source`).
///
/// Krok 18: przy kanale sportowym (`liveChannel`; Telewizja i telewizyjne stacje Ulubionych)
/// przełącznik „Pokaż tylko programy na żywo” — wspólny filtr aplikacji. Gdy działa, lista
/// to dni z transmisjami na żywo kanału (z listy transmisji, bez wczytywania), a pusta —
/// „Brak transmisji na żywo dla wybranego kanału.”. Krok 19: kanał sportowy to kanał
/// z kategorii Sport (`LiveSportChannels`, lista stacji w `LiveSportFilter.sportStations`).
@MainActor
@Observable
public final class StationDaysModel {
    public let kind: ScheduleKind
    public let station: Station
    public private(set) var days: LoadState<[CalendarDay]> = .idle
    public private(set) var today: CalendarDay
    public var selectedDay: CalendarDay?
    /// Krok 28: most ma minione dni stacji (`can_load_earlier` z `days_for_source`).
    public private(set) var canLoadEarlierDays = false
    /// Krok 28: lista zawiera minione dni (do opuszczenia ekranu, także po „Odśwież”).
    public private(set) var showsPastDays = false
    /// Krok 28: trwa wczytywanie minionych dni.
    public private(set) var isLoadingEarlierDays = false

    private let context: ModelContext
    private let requests = RequestSequence()
    /// Wejście z działającym filtrem ogłoszone (powrót na ekran nie ogłasza ponownie).
    @ObservationIgnored private var liveEntryAnnounced = false
    @ObservationIgnored private let liveLatch = LiveChannelLatch()

    public init(kind: ScheduleKind, station: Station, context: ModelContext) {
        self.kind = kind
        self.station = station
        self.context = context
        self.today = context.today()
    }

    /// Kanał sportowy z przełącznikiem; `nil` — ekran bez przełącznika. Krok 19: według
    /// kategorii Sport, więc może się pojawić, gdy jej lista dotrze po wejściu na ekran
    /// (`LiveChannelLatch`: raz pokazany przełącznik nie znika).
    public var liveChannel: LiveSportChannel? {
        liveLatch.resolve(context.liveSportFilter.channel(for: station, kind: kind))
    }

    public var title: String { station.name }

    // MARK: filtr na żywo (krok 18)

    /// Przełącznik „Pokaż tylko programy na żywo” na ekranie.
    public var showsLiveToggle: Bool { liveChannel != nil }

    /// Stan przełącznika (wspólny filtr).
    public var liveOnly: Bool { context.liveSportFilter.isOn(for: liveChannel) }

    /// Trwa pobieranie listy transmisji.
    public var isLoadingLive: Bool { context.liveSportFilter.isLoading(for: liveChannel) }

    /// Lista pokazuje dni z transmisjami na żywo.
    public var isLiveActive: Bool { context.liveSportFilter.isActive(for: liveChannel) }

    /// Dni z transmisjami na żywo kanału (gdy filtr działa).
    public var liveDays: [CalendarDay] {
        guard let liveChannel, let list = context.liveSportFilter.activeList else { return [] }
        return list.days(for: liveChannel)
    }

    /// Komunikat pustej listy przy działającym filtrze.
    public var liveEmptyText: String? {
        isLiveActive && liveDays.isEmpty ? UIText.noLiveForChannel : nil
    }

    /// Dni na ekranie: z transmisjami na żywo albo wszystkie dni stacji.
    public var visibleDays: [CalendarDay] {
        isLiveActive ? liveDays : (days.value ?? [])
    }

    public var dayRows: [DayRow] {
        visibleDays.map { DayRow(day: $0, today: today) }
    }

    public var preferredFocusDay: CalendarDay? {
        let list = visibleDays
        if let selectedDay, list.contains(selectedDay) {
            return selectedDay
        }
        return list.first
    }

    /// Fokus VoiceOver (identyfikator wiersza jak `ScheduleBrowserModel.focusID(_:)`); bez
    /// wierszy — przełącznik, gdy jest.
    public var preferredFocusRowID: String? {
        if let day = preferredFocusDay {
            return ScheduleBrowserModel.focusID(day)
        }
        // Pusta lista dni z przyciskiem „Pokaż wcześniejsze dni” — przycisk.
        if showsEarlierDaysButton {
            return EarlierDays.buttonFocusID
        }
        // Pusta lista po wczytaniu (np. brak transmisji na żywo) — przełącznik; w czasie
        // pierwszego wczytywania — nic (fokus czeka na dni).
        return showsLiveToggle && (isLiveActive || days.phase == .empty) ? LiveSportChannels.toggleFocusID : nil
    }

    /// Identyfikatory do `FocusPlanner`: przełącznik (gdy jest), przycisk „Pokaż wcześniejsze
    /// dni” (gdy jest) i wiersze dni. Przełącznik jest na liście, żeby zmiana listy po jego
    /// przełączeniu nie przenosiła z niego fokusu.
    public var rowFocusIDs: [String] {
        let rows = EarlierDays.focusIDs(visibleDays.map(ScheduleBrowserModel.focusID), showsButton: showsEarlierDaysButton)
        return showsLiveToggle ? [LiveSportChannels.toggleFocusID] + rows : rows
    }

    // MARK: wcześniejsze dni

    /// Przycisk „Pokaż wcześniejsze dni” na początku listy: most ma minione dni stacji, lista
    /// jest wczytana (także pusta), bez filtra na żywo (dni transmisji to wycinek listy
    /// transmisji, bez minionych dni) i jeszcze bez minionych dni.
    public var showsEarlierDaysButton: Bool {
        canLoadEarlierDays && !showsPastDays && !isLiveActive && (days.phase == .loaded || days.phase == .empty)
    }

    /// „Pokaż wcześniejsze dni” (`EarlierDays`): dni stacji z minionymi dniami od mostu.
    public func loadEarlierDays() async {
        guard showsEarlierDaysButton, !isLoadingEarlierDays else { return }
        isLoadingEarlierDays = true
        defer { isLoadingEarlierDays = false }
        let backend = context.backend
        let kind = self.kind
        let station = self.station
        await EarlierDays.load(
            previous: days.value ?? [], context: context, requests: requests, days: \StationDays.days,
            fetch: { try await backend.daysForSource(kind: kind, source: station, forceRefresh: false, pastDays: true) }
        ) { result, focusDay in
            showsPastDays = true
            canLoadEarlierDays = false
            today = result.today
            selectedDay = focusDay
            days = result.days.isEmpty ? .empty(message: UIText.noDays) : .loaded(result.days)
        }
    }

    /// Lista dni jest gotowa (do `FocusPlanner`).
    public var isSettled: Bool {
        isLiveActive ? !isLoadingLive : !days.isLoading && !isLoadingLive
    }

    /// Zmienia się przy każdej zmianie listy (do `FocusPlanner`).
    public var focusSettleToken: String {
        "\(days.phase)|\(isLiveActive)|\(context.liveSportFilter.revision)|\(showsPastDays)|"
            + visibleDays.map(\.iso).joined(separator: ",")
    }

    /// Przełącznik „Pokaż tylko programy na żywo”. Włączenie: lista transmisji, ogłoszenie
    /// „Pobrano transmisje na żywo: N.” (transmisje tego kanału) albo „Brak transmisji na żywo
    /// dla wybranego kanału.”; przy błędzie przełącznik wraca i błąd jest ogłaszany.
    /// Wyłączenie: „Wyłączono filtr programów sportowych na żywo.” i znów wszystkie dni.
    public func setLiveOnly(_ enabled: Bool) async {
        guard showsLiveToggle else { return }
        await context.liveSportFilter.setOnForChannel(enabled) { isOn in
            if isOn {
                announceLiveResult()
            } else if days.phase == .idle {
                await load()
            }
        }
    }

    private func announceLiveResult() {
        guard let liveChannel, let list = context.liveSportFilter.activeList else { return }
        let count = list.items(for: liveChannel).count
        context.announce(.finished(count == 0 ? UIText.noLiveForChannel : UIText.liveBroadcastsFetched(count)))
    }

    /// Pierwsze wczytanie przy pojawieniu się ekranu (powrót na ekran nie wczytuje ponownie).
    /// Z działającym filtrem dni pochodzą z listy transmisji — ekran ogłasza tylko ich liczbę
    /// („Wczytano 2 dni.” albo „Brak transmisji na żywo dla wybranego kanału.”).
    public func loadIfNeeded() async {
        if kind == .tv || kind == .favorites {
            context.liveSportFilter.retrySportStationsIfFailed()
        }
        if isLiveActive {
            if !liveEntryAnnounced {
                liveEntryAnnounced = true
                context.announce(.finished(AnnouncementTexts.loaded(liveDays.count, .day, emptyText: UIText.noLiveForChannel)))
            }
            return
        }
        guard days.phase == .idle else { return }
        await load()
    }

    /// Wczytanie dni („Odśwież”, „Spróbuj ponownie”). Z działającym filtrem — lista transmisji
    /// od nowa (wymuszona przy „Odśwież”) i ogłoszenie jak po włączeniu przełącznika.
    public func load(forceRefresh: Bool = false) async {
        if liveOnly, context.liveSportFilter.broadcasts.value != nil {
            let force = context.consumeForceRefresh(forceRefresh)
            if await context.liveSportFilter.reload(forceRefresh: force, announcesResult: false) {
                announceLiveResult()
            }
            return
        }
        let backend = context.backend
        let kind = self.kind
        let station = self.station
        let force = context.consumeForceRefresh(forceRefresh)
        let pastDays = showsPastDays
        guard let result = await context.load(
            \.days, of: self, requests: requests, startAnnouncement: AnnouncementTexts.loadingDays, {
                try await backend.daysForSource(kind: kind, source: station, forceRefresh: force, pastDays: pastDays)
            }
        ) else {
            return
        }
        today = result.today
        canLoadEarlierDays = result.canLoadEarlier ?? false
        days = result.days.isEmpty ? .empty(message: UIText.noDays) : .loaded(result.days)
        if let selectedDay, !result.days.contains(selectedDay) {
            self.selectedDay = nil
        }
        context.announce(.finished(AnnouncementTexts.loaded(result.days.count, .day, emptyText: UIText.noDays)))
    }

    public func makeProgramList(day: CalendarDay) -> ProgramListModel {
        ProgramListModel(source: .schedule(kind: kind, station: station, day: day), context: context)
    }
}
