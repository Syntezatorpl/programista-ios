import Foundation

/// Krok 16a: sprawdzanie ramówek w tle (decyzja właściciela 13, 2026-12-10: „Tak”;
/// `docs/ios/powiadomienia.md`, sekcja 6.6). Tu jest część sprawdzalna na Linuksie: które
/// ramówki sprawdzić, w jakiej kolejności i ile w jednym uruchomieniu, kiedy najwcześniej
/// następne uruchomienie, zapis stanu. Część systemową (`BGTaskScheduler`, `BGAppRefreshTask`,
/// klucze `Info.plist`, start osadzonego Pythona w tle) robi aplikacja w kroku 16b przez
/// `BackgroundRefreshScheduling`.
///
/// iOS nie gwarantuje, kiedy i czy zadanie się uruchomi: `earliestBeginDate` to tylko „nie
/// wcześniej niż”; odświeżanie w tle wyłącza użytkownik (Ustawienia, „Odświeżanie w tle”)
/// albo tryb niskiego zużycia energii; resztę decyduje system. Dlatego sprawdzanie przy
/// otwartej aplikacji i powiadomienie „strażnik” zostają jako zabezpieczenie.
public struct BackgroundRefreshOptions: Hashable, Sendable {
    /// Tylko przypomnienia z najbliższych dni.
    public var horizon: TimeInterval
    /// Przypomnienie sprawdzone niedawno (ręcznie, przy otwartej aplikacji albo w tle) — pomijane.
    public var staleAfter: TimeInterval
    /// Limit pracy na jedno uruchomienie: najwyżej tyle zapytań o ramówki.
    public var maximumQueries: Int
    /// Zapytania naraz (zalecenie kontraktu: najwyżej 4).
    public var concurrentQueries: Int
    /// Czas pracy jednego uruchomienia; potem bez nowych zapytań. Apple nie podaje limitu zadania
    /// odświeżania w dokumentacji — zapas na start Pythona i zapis.
    public var timeBudget: TimeInterval
    /// Najmniejszy odstęp między uruchomieniami (`earliestBeginDate`).
    public var minimumInterval: TimeInterval

    public init(
        horizon: TimeInterval = 7 * 86_400, staleAfter: TimeInterval = 6 * 3600, maximumQueries: Int = 8,
        concurrentQueries: Int = 4, timeBudget: TimeInterval = 20, minimumInterval: TimeInterval = 3600
    ) {
        self.horizon = horizon
        self.staleAfter = staleAfter
        self.maximumQueries = max(1, maximumQueries)
        self.concurrentQueries = max(1, concurrentQueries)
        self.timeBudget = timeBudget
        self.minimumInterval = minimumInterval
    }
}

/// Plan jednego uruchomienia w tle.
public struct BackgroundRefreshPlan: Hashable, Sendable {
    /// Zapytania od najbliższej emisji (bez powtórzeń).
    public var queries: [ReminderReconciler.Query]
    /// Przypomnienia, które to uruchomienie sprawdzi (z kompletem swoich zapytań).
    public var reminderIDs: [UUID]
    /// Przypomnienia do sprawdzenia, które nie zmieściły się w limicie pracy.
    public var deferredCount: Int

    public var isEmpty: Bool { queries.isEmpty }
}

/// Stan ostatniego uruchomienia w tle — w pliku `przypomnienia.json` pod kluczem
/// `odswiezanie_w_tle` (nowe pole; starszy czytnik je pomija, więc wersja pliku zostaje 1).
public struct BackgroundRefreshState: Hashable, Sendable, Codable {
    public var lastStarted: Date?
    public var lastFinished: Date?
    /// Sprawdzone przypomnienia, nieudane zapytania i zmiany godzin w ostatnim uruchomieniu.
    public var checked: Int
    public var failedQueries: Int
    public var changed: Int
    /// Uruchomienie przerwane (koniec czasu albo system zakończył zadanie) przed końcem planu.
    public var interrupted: Bool

    public init(lastStarted: Date? = nil, lastFinished: Date? = nil, checked: Int = 0, failedQueries: Int = 0, changed: Int = 0, interrupted: Bool = false) {
        self.lastStarted = lastStarted
        self.lastFinished = lastFinished
        self.checked = checked
        self.failedQueries = failedQueries
        self.changed = changed
        self.interrupted = interrupted
    }

    enum CodingKeys: String, CodingKey {
        case lastStarted = "ostatni_start"
        case lastFinished = "ostatni_koniec"
        case checked = "sprawdzone"
        case failedQueries = "bledy"
        case changed = "zmiany"
        case interrupted = "przerwane"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        lastStarted = try container.decodeIfPresent(String.self, forKey: .lastStarted).flatMap(ReminderDateFormat.date(from:))
        lastFinished = try container.decodeIfPresent(String.self, forKey: .lastFinished).flatMap(ReminderDateFormat.date(from:))
        checked = try container.decodeIfPresent(Int.self, forKey: .checked) ?? 0
        failedQueries = try container.decodeIfPresent(Int.self, forKey: .failedQueries) ?? 0
        changed = try container.decodeIfPresent(Int.self, forKey: .changed) ?? 0
        interrupted = try container.decodeIfPresent(Bool.self, forKey: .interrupted) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(lastStarted.map { ReminderDateFormat.string($0) }, forKey: .lastStarted)
        try container.encodeIfPresent(lastFinished.map { ReminderDateFormat.string($0) }, forKey: .lastFinished)
        try container.encode(checked, forKey: .checked)
        try container.encode(failedQueries, forKey: .failedQueries)
        try container.encode(changed, forKey: .changed)
        try container.encode(interrupted, forKey: .interrupted)
    }
}

/// Wynik uruchomienia w tle (adapter w 16b: `setTaskCompleted(success: !interrupted)` i nowe żądanie).
public struct BackgroundRefreshResult: Hashable, Sendable {
    public var checked: Int
    public var failedQueries: Int
    public var changed: Int
    public var interrupted: Bool
    /// Następne żądanie (`nil` — nic do sprawdzania, żądanie anulowane).
    public var nextRequest: BackgroundRefreshRequest?
}

public enum BackgroundRefreshPlanner {
    /// Które ramówki sprawdzić: przypomnienia przed emisją, w horyzoncie, niesprawdzane od
    /// `staleAfter`, od najbliższej emisji. Przypomnienie wchodzi do planu tylko z kompletem
    /// swoich zapytań (zapytania wspólne z wcześniejszymi się nie liczą); najwyżej `maximumQueries`.
    public static func plan(reminders: [Reminder], now: Date, options: BackgroundRefreshOptions = BackgroundRefreshOptions()) -> BackgroundRefreshPlan {
        let due = reminders
            .filter { isDue($0, now: now, options: options) }
            .sorted { ($0.startDate, $0.id.uuidString) < ($1.startDate, $1.id.uuidString) }
        var queries: [ReminderReconciler.Query] = []
        var ids: [UUID] = []
        var deferred = 0
        for reminder in due {
            let missing = ReminderReconciler.queries(for: reminder).filter { !queries.contains($0) }
            if queries.count + missing.count > options.maximumQueries {
                deferred += 1
                continue
            }
            queries += missing
            ids.append(reminder.id)
        }
        return BackgroundRefreshPlan(queries: queries, reminderIDs: ids, deferredCount: deferred)
    }

    /// Czy przypomnienie trzeba sprawdzić teraz.
    public static func isDue(_ reminder: Reminder, now: Date, options: BackgroundRefreshOptions) -> Bool {
        guard reminder.startDate > now, reminder.startDate.timeIntervalSince(now) <= options.horizon else { return false }
        guard let check = reminder.check else { return true }
        return now.timeIntervalSince(check.date) >= options.staleAfter
    }

    /// Najwcześniejsza chwila następnego uruchomienia (`earliestBeginDate`), nie wcześniej niż
    /// `minimumInterval` od teraz:
    /// - brak przypomnień przed emisją — `nil` (żądanie anulowane);
    /// - coś do sprawdzenia już teraz (np. nie zmieściło się w limicie) — za `minimumInterval`;
    /// - wszystko świeże — gdy pierwsze przypomnienie się zestarzeje albo wejdzie w horyzont.
    public static func nextEarliestBegin(reminders: [Reminder], now: Date, options: BackgroundRefreshOptions = BackgroundRefreshOptions()) -> Date? {
        let upcoming = reminders.filter { $0.startDate > now }
        guard !upcoming.isEmpty else { return nil }
        let soonest = now.addingTimeInterval(options.minimumInterval)
        var candidates: [Date] = []
        for reminder in upcoming {
            var due = reminder.check.map { $0.date.addingTimeInterval(options.staleAfter) } ?? now
            due = max(due, reminder.startDate.addingTimeInterval(-options.horizon))
            if due < reminder.startDate {
                candidates.append(due)
            }
        }
        guard let earliest = candidates.min() else { return nil }
        return max(earliest, soonest)
    }
}

/// Żądanie uruchomienia w tle (`BGAppRefreshTaskRequest`).
public struct BackgroundRefreshRequest: Hashable, Sendable {
    public var identifier: String
    public var earliestBeginDate: Date

    public init(identifier: String = BackgroundRefreshIdentifiers.task, earliestBeginDate: Date) {
        self.identifier = identifier
        self.earliestBeginDate = earliestBeginDate
    }
}

/// Stałe części systemowej (krok 16b, `ios/project.yml`):
/// - `Info.plist`: `UIBackgroundModes` z wartością `fetch` (Apple: „Executing app refresh tasks
///   requires setting the fetch UIBackgroundModes capability”) i `BGTaskSchedulerPermittedIdentifiers`
///   z identyfikatorem zadania;
/// - rejestracja obsługi przed końcem uruchamiania aplikacji (Apple: „Register all of the tasks
///   before the end of the app launch sequence”); obsługa czeka na start mostu (Python w tle),
///   woła `RemindersService.performBackgroundRefresh`, a z `expirationHandler` anuluje zadanie Swift.
public enum BackgroundRefreshIdentifiers {
    /// Identyfikator zadania (odwrotna notacja domeny, przedrostek identyfikatora pakietu aplikacji).
    public static let task = "io.github.syntezatorpl.programista.przypomnienia.odswiezanie"
    public static let backgroundMode = "fetch"
    public static let permittedIdentifiersKey = "BGTaskSchedulerPermittedIdentifiers"
    public static let backgroundModesKey = "UIBackgroundModes"
}

/// Systemowy planista zadań w tle (adapter `BGTaskScheduler` w kroku 16b) i jego wersja w pamięci.
public protocol BackgroundRefreshScheduling: Sendable {
    /// Zgłasza (albo zastępuje) żądanie o tym identyfikatorze.
    func submit(_ request: BackgroundRefreshRequest) async throws
    /// Anuluje oczekujące żądanie o tym identyfikatorze.
    func cancel(identifier: String) async
}

/// Planista zadań w tle w pamięci: testy i atrapa interfejsu.
public actor InMemoryBackgroundRefreshScheduler: BackgroundRefreshScheduling {
    public struct Failure: Error, Hashable, Sendable {
        public init() {}
    }

    /// Bieżące żądanie (jedno na identyfikator, jak w systemie).
    public private(set) var pending: [String: BackgroundRefreshRequest] = [:]
    public private(set) var submitCount = 0
    public private(set) var cancelCount = 0
    public private(set) var failsSubmit = false

    public init() {}

    public func submit(_ request: BackgroundRefreshRequest) async throws {
        if failsSubmit { throw Failure() }
        submitCount += 1
        pending[request.identifier] = request
    }

    public func cancel(identifier: String) async {
        cancelCount += 1
        pending[identifier] = nil
    }

    public func setFailsSubmit(_ fails: Bool) {
        failsSubmit = fails
    }

    public var current: BackgroundRefreshRequest? { pending[BackgroundRefreshIdentifiers.task] }
}
