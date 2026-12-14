import Foundation
import Observation

/// Stan ładowania danych ekranu: jawne stany z PLAN.md (bezczynny, ładowanie, dane,
/// pusto, błąd z możliwością ponowienia). Przy ładowaniu i błędzie zostają poprzednie
/// dane, żeby lista nie znikała w czasie odświeżania.
public enum LoadState<Value: Sendable>: Sendable {
    case idle
    case loading(previous: Value?)
    /// Krok 17: ponowne wczytanie po błędzie („Spróbuj ponownie”, odświeżenie). Faza jak
    /// `loading`, ale ekran pokazuje dalej błąd z przyciskiem „Spróbuj ponownie”
    /// (`displayedError`): element z fokusem VoiceOver nie znika na czas wczytywania, więc
    /// VoiceOver nie przenosi fokusu i nie przerywa ogłoszenia wyniku (punkt 7 testu na
    /// telefonie: „Spróbuj ponownie” z tym samym błędem nie dawało żadnego komunikatu).
    case retrying(BridgeError, previous: Value?)
    case loaded(Value)
    case empty(message: String)
    case failed(BridgeError, previous: Value?)

    public enum Phase: Hashable, Sendable {
        case idle, loading, loaded, empty, failed
    }

    public var phase: Phase {
        switch self {
        case .idle: return .idle
        case .loading, .retrying: return .loading
        case .loaded: return .loaded
        case .empty: return .empty
        case .failed: return .failed
        }
    }

    /// Dane do pokazania (także poprzednie w czasie ładowania i po błędzie).
    public var value: Value? {
        switch self {
        case .loaded(let value): return value
        case .loading(let previous), .retrying(_, let previous), .failed(_, let previous): return previous
        case .idle, .empty: return nil
        }
    }

    public var isLoading: Bool { phase == .loading }

    public var error: BridgeError? {
        if case .failed(let error, _) = self { return error }
        return nil
    }

    /// Błąd, po którym trwa ponowne wczytanie (`retrying`).
    private var retryingError: BridgeError? {
        if case .retrying(let error, _) = self { return error }
        return nil
    }

    /// Błąd do pokazania w treści ekranu z „Spróbuj ponownie”: po błędzie i w czasie
    /// ponownego wczytywania po nim (krok 17).
    public var displayedError: BridgeError? {
        error ?? retryingError
    }

    public var emptyMessage: String? {
        if case .empty(let message) = self { return message }
        return nil
    }

    /// Stan ładowania z zachowaniem bieżących danych; po błędzie — `retrying` z tym błędem.
    public func startingLoad() -> LoadState<Value> {
        switch self {
        case .failed(let error, let previous), .retrying(let error, let previous):
            return .retrying(error, previous: previous)
        default:
            return .loading(previous: value)
        }
    }

    /// Stan błędu z zachowaniem bieżących danych.
    public func failing(with error: BridgeError) -> LoadState<Value> {
        .failed(error, previous: value)
    }

    /// Po anulowaniu ładowania (np. ekran zniknął): poprzednie dane albo stan bezczynny;
    /// po anulowanym ponownym wczytaniu — znów błąd z „Spróbuj ponownie”.
    public func cancellingLoad() -> LoadState<Value> {
        switch self {
        case .loading(let previous):
            if let previous {
                return .loaded(previous)
            }
            return .idle
        case .retrying(let error, let previous):
            return .failed(error, previous: previous)
        default:
            return self
        }
    }
}

extension LoadState: Equatable where Value: Equatable {}

/// Wynik operacji uruchomionej przez `ModelContext.run`.
public enum OperationOutcome<Value: Sendable>: Sendable {
    case success(Value, startAnnounced: Bool)
    case failure(BridgeError, startAnnounced: Bool)
    /// Odpowiedź do zignorowania: nowsze żądanie tego samego rodzaju (`cancelled: false`)
    /// albo anulowane zadanie, np. ekran zniknął (`cancelled: true` — model przywraca
    /// wtedy poprzedni stan zamiast zostać w „ładowaniu”).
    case superseded(cancelled: Bool)
}

/// Numeracja żądań jednego rodzaju: nowsze żądanie unieważnia starsze, więc spóźniona
/// odpowiedź zostaje odrzucona (odpowiednik `_request_token` wersji desktop).
@MainActor
public final class RequestSequence {
    public private(set) var current = 0

    public init() {}

    public func begin() -> Int {
        current += 1
        return current
    }

    public func isCurrent(_ id: Int) -> Bool {
        id == current
    }

    /// Unieważnia trwające żądanie (np. po zmianie wyboru).
    public func invalidate() {
        current += 1
    }
}

/// Wspólne zależności modeli widoków: zaplecze, zegar „dziś”, ogłoszenia i reguła
/// opóźnienia ogłoszeń. Aplikacja tworzy jeden kontekst na proces.
@MainActor
@Observable
public final class ModelContext {
    public let backend: any Backend
    public let dayClock: any DayClock
    public let announcer: any Announcer
    public let policy: AnnouncementPolicy
    /// Uśpienie przed ogłoszeniem startu; w testach podmieniane.
    public let sleep: @Sendable (Duration) async throws -> Void

    /// Rośnie po każdej zmianie ulubionych; zakładki odświeżają wtedy stan ulubionych.
    public private(set) var favoritesRevision = 0
    /// Rośnie po aktualizacji dostawców i po wyczyszczeniu cache; zakładki wczytują
    /// wtedy listy od nowa (desktop: `_refresh_all_tabs`).
    public private(set) var dataRevision = 0
    /// Po wyczyszczeniu cache kolejne wczytania zakładek idą z `force_refresh`.
    public private(set) var forceRefreshAfterClear = false
    /// Rośnie po zmianie filtrów udogodnień; otwarte listy programów udogodnień
    /// wczytują się wtedy ponownie.
    public private(set) var accessibilityFiltersRevision = 0
    /// Krok 18: filtr „Pokaż tylko programy na żywo” — jeden na aplikację (kategoria Sport
    /// i kanały sportowe; `LiveSportFilter`).
    public let liveSportFilter: LiveSportFilter

    public init(
        backend: any Backend,
        dayClock: any DayClock = SystemDayClock(),
        announcer: any Announcer,
        policy: AnnouncementPolicy = AnnouncementPolicy(),
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.backend = backend
        self.dayClock = dayClock
        self.announcer = announcer
        self.policy = policy
        self.sleep = sleep
        self.liveSportFilter = LiveSportFilter()
        liveSportFilter.attach(to: self)
    }

    public func today() -> CalendarDay {
        dayClock.today()
    }

    public func announce(_ announcement: Announcement) {
        announcer.announce(announcement)
    }

    public func favoritesDidChange() {
        favoritesRevision += 1
    }

    public func dataDidChange(cacheCleared: Bool) {
        dataRevision += 1
        if cacheCleared {
            forceRefreshAfterClear = true
        }
    }

    public func accessibilityFiltersDidChange() {
        accessibilityFiltersRevision += 1
    }

    /// Zwraca, czy wczytanie ma pominąć cache, i kasuje flagę po wyczyszczeniu cache.
    public func consumeForceRefresh(_ requested: Bool) -> Bool {
        let force = requested || forceRefreshAfterClear
        forceRefreshAfterClear = false
        return force
    }

    /// Ogłasza start operacji po `policy.startDelay`, jeśli `shouldAnnounce()` nadal
    /// zwraca `true` (operacja trwa i jest aktualna). Zadanie trzeba anulować po
    /// zakończeniu operacji — wtedy ogłoszenie przepada.
    @discardableResult
    public func scheduleStartAnnouncement(
        _ text: String,
        shouldAnnounce: @escaping @MainActor @Sendable () -> Bool
    ) -> Task<Void, Never> {
        let sleep = self.sleep
        let delay = policy.startDelay
        return Task { @MainActor [weak self] in
            do {
                try await sleep(delay)
            } catch {
                return
            }
            guard !Task.isCancelled, let self, shouldAnnounce() else { return }
            self.announce(.started(text))
        }
    }

    /// Uruchamia operację zaplecza:
    /// - start ogłasza po `policy.startDelay`, tylko jeśli operacja nadal trwa i jest aktualna;
    /// - odpowiedź nieaktualną (nowsze żądanie z `sequence` albo anulowane zadanie)
    ///   zwraca jako `.superseded`, żeby model ją zignorował;
    /// - błędy zamienia na `BridgeError`.
    /// `onStartAnnounced` (krok 7) — wołane, gdy start został ogłoszony; model może wtedy
    /// zapamiętać, że następne żądanie zastępujące to nie powinno ogłaszać startu drugi raz.
    public func run<Value: Sendable>(
        _ sequence: RequestSequence,
        _ request: Int,
        startAnnouncement: String?,
        onStartAnnounced: (@MainActor @Sendable () -> Void)? = nil,
        _ operation: @escaping @Sendable () async throws -> Value
    ) async -> OperationOutcome<Value> {
        let state = StartAnnouncementState()
        var announceTask: Task<Void, Never>?
        if let text = startAnnouncement {
            announceTask = scheduleStartAnnouncement(text) {
                guard !state.finished, sequence.isCurrent(request) else { return false }
                state.announced = true
                onStartAnnounced?()
                return true
            }
        }
        defer {
            state.finished = true
            announceTask?.cancel()
        }
        do {
            let value = try await operation()
            state.finished = true
            guard sequence.isCurrent(request) else {
                return .superseded(cancelled: false)
            }
            guard !Task.isCancelled else {
                return .superseded(cancelled: true)
            }
            return .success(value, startAnnounced: state.announced)
        } catch {
            state.finished = true
            guard sequence.isCurrent(request) else {
                return .superseded(cancelled: false)
            }
            guard !Task.isCancelled, !(error is CancellationError) else {
                return .superseded(cancelled: true)
            }
            return .failure(BridgeError.wrapping(error), startAnnounced: state.announced)
        }
    }
}

extension ModelContext {
    /// Wczytanie stanu ekranu (`LoadState`) wspólne dla większości modeli:
    /// - dane zostają na ekranie w czasie wczytywania (`startingLoad`), start jest ogłaszany
    ///   z opóźnieniem (`run`);
    /// - odpowiedź nieaktualna jest pomijana, a po anulowaniu wraca poprzedni stan;
    /// - błąd trafia do stanu i — gdy `announcesFailure` — do ogłoszenia.
    /// Zwraca wynik do pokazania albo `nil`, gdy stan jest już ustawiony.
    func load<Model: AnyObject, Shown: Sendable, Value: Sendable>(
        _ state: ReferenceWritableKeyPath<Model, LoadState<Shown>>,
        of model: Model,
        requests: RequestSequence,
        startAnnouncement: String?,
        announcesFailure: Bool = true,
        _ operation: @escaping @Sendable () async throws -> Value
    ) async -> Value? {
        let request = requests.begin()
        model[keyPath: state] = model[keyPath: state].startingLoad()
        switch await run(requests, request, startAnnouncement: startAnnouncement, operation) {
        case .superseded(let cancelled):
            if cancelled {
                model[keyPath: state] = model[keyPath: state].cancellingLoad()
            }
            return nil
        case .failure(let error, _):
            model[keyPath: state] = model[keyPath: state].failing(with: error)
            if announcesFailure {
                announce(.failed(AnnouncementTexts.error(error.message)))
            }
            return nil
        case .success(let value, _):
            return value
        }
    }
}

/// Stan ogłoszenia startu jednej operacji (tylko na głównym aktorze).
@MainActor
final class StartAnnouncementState {
    var announced = false
    var finished = false
}
