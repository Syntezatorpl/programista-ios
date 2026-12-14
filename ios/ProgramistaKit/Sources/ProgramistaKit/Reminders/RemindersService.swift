import Foundation
import Observation

/// Wynik czynności na przypomnieniu. Ogłoszenia usługa przekazuje sama do `Announcer`
/// z `ModelContext` (pole `announcement` — dla testów i dziennika).
public struct ReminderActionResult: Hashable, Sendable {
    public enum Status: Hashable, Sendable {
        case done
        /// Program już ma przypomnienie (np. drugie stuknięcie przed odświeżeniem wiersza).
        case alreadySet
        /// Program nie kwalifikuje się (sekcja 4.5) — opcji nie powinno być na ekranie.
        case unavailable
        /// Przypomnienia już nie ma.
        case notFound
        /// Zapis pliku się nie udał (albo plik z nowszej wersji — tylko do odczytu).
        case saveFailed
    }

    public var status: Status
    public var reminderID: UUID?
    public var announcement: String?
    /// Pokaż okno „Powiadomienia są wyłączone” (sekcja 6.1) — tylko za pierwszym razem po odmowie;
    /// wtedy bez ogłoszenia (okno mówi to samo).
    public var showsDeniedAlert: Bool
    /// Nie udało się zaplanować któregoś powiadomienia (ogłoszone osobno).
    public var schedulingFailed: Bool

    public init(status: Status, reminderID: UUID? = nil, announcement: String? = nil, showsDeniedAlert: Bool = false, schedulingFailed: Bool = false) {
        self.status = status
        self.reminderID = reminderID
        self.announcement = announcement
        self.showsDeniedAlert = showsDeniedAlert
        self.schedulingFailed = schedulingFailed
    }
}

/// Dokąd prowadzi stuknięcie powiadomienia (sekcja 6.8).
public enum ReminderRoute: Hashable, Sendable {
    /// Szczegóły programu z zapisanej pozycji i źródła (fokus na nagłówku).
    case details(reminderID: UUID, source: ProgramDetailsModel.Source)
    /// Ekran „Przypomnienia” — strażnik albo przypomnienie usunięte w międzyczasie (z ogłoszeniem).
    case remindersList(announcement: String?)
    case none
}

/// Reakcja na powiadomienie (`didReceive`).
public enum NotificationResponseAction: Hashable, Sendable {
    /// Czynność domyślna (stuknięcie).
    case open
    /// „Nie przypominaj więcej” (`przyp.stop`).
    case stop
}

/// Krok 16a: usługa przypomnień — fasada dla interfejsu (`docs/ios/powiadomienia.md`, 9.1).
/// Jedna na aplikację (w `AppServices` w kroku 16b). Trzyma listę przypomnień i ustawienia,
/// zapisuje plik, planuje powiadomienia przez `NotificationScheduling` (szeregowo, idempotentnie),
/// uzgadnia przypomnienia z ramówką i ogłasza wyniki przez `ModelContext`.
///
/// Kiedy wołać (aplikacja, krok 16b):
/// - `start()` — raz przy starcie (przed obsługą powiadomienia, które uruchomiło aplikację);
/// - `appDidBecomeActive()` — przy każdym powrocie na pierwszy plan (`scenePhase == .active`);
/// - `appDidEnterBackground()` — przy przejściu w tło (żądanie sprawdzania ramówek w tle);
/// - `performBackgroundRefresh(deadline:)` — w obsłudze zadania `BGAppRefreshTask`;
/// - `syncNotifications()` — po zmianie strefy albo daty systemowej i po `willPresent`;
/// - `handleNotification(identifier:action:)` — z `didReceive`;
/// - `ingest(_:from:showsLiveOnly:)` — po każdym wczytaniu listy programów.
@MainActor
@Observable
public final class RemindersService {
    /// Przypomnienia rosnąco po chwili rozpoczęcia.
    public private(set) var reminders: [Reminder] = []
    public private(set) var settings = ReminderSettings()
    public private(set) var authorization: NotificationAuthorization = .notDetermined
    /// „Nie udało się odczytać zapisanych przypomnień. Zachowano kopię pliku.” albo brak.
    public private(set) var loadProblem: String?
    /// Plik z nowszej wersji aplikacji — zmiany nie są zapisywane (sekcja 7).
    public private(set) var isReadOnly = false
    /// Trwa sprawdzanie ramówek („Odśwież” na ekranie „Przypomnienia”).
    public private(set) var isChecking = false
    /// Ostatni plan powiadomień (ile zaplanowano, czy jest strażnik).
    public private(set) var lastPlan: NotificationPlan?
    /// Rośnie przy każdej zmianie przypomnień (dla widoków i testów).
    public private(set) var revision = 0
    /// Stan ostatniego sprawdzania w tle (zapisany w pliku).
    public private(set) var backgroundState = BackgroundRefreshState()

    public let context: ModelContext
    let store: ReminderStore?
    let scheduler: any NotificationScheduling
    let zone: PolishTimeZone
    let clock: @Sendable () -> Date
    let deviceOffset: @Sendable (Date) -> Int
    let planOptions: NotificationPlanOptions
    let queryLimit: Int
    let backgroundScheduler: (any BackgroundRefreshScheduling)?
    let backgroundOptions: BackgroundRefreshOptions

    @ObservationIgnored private var syncTask: Task<Bool, Never>?
    @ObservationIgnored private var lastAutomaticCheck: Date?
    @ObservationIgnored private var keyIndex: ReminderKeyIndex?

    /// Zapytania o ramówki naraz (zalecenie kontraktu).
    public static let concurrentQueries = 4
    /// Automatyczne sprawdzanie: przypomnienia z najbliższych 7 dni, nie sprawdzane od 6 godzin,
    /// najwyżej raz na godzinę.
    public static let automaticHorizon: TimeInterval = 7 * 86_400
    public static let automaticStaleAfter: TimeInterval = 6 * 3600
    public static let automaticInterval: TimeInterval = 3600

    /// - Parameters:
    ///   - store: plik przypomnień; `nil` — tylko w pamięci (podglądy).
    ///   - scheduler: centrum powiadomień (adapter systemu albo `InMemoryNotificationScheduler`).
    ///   - now: zegar (testy i atrapa interfejsu: stała chwila).
    ///   - deviceOffset: przesunięcie strefy telefonu w danej chwili (dopisek „czasu polskiego”).
    ///   - planOptions: budżet i „Pilne” (aplikacja nie włącza `timeSensitiveEnabled`).
    ///   - concurrentQueries: zapytania o ramówki naraz przy sprawdzaniu (testy: 1 — kolejność stała).
    ///   - backgroundScheduler: planista zadań w tle (adapter `BGTaskScheduler`); `nil` — bez odświeżania w tle.
    ///   - backgroundOptions: limity sprawdzania w tle.
    public init(
        context: ModelContext,
        store: ReminderStore?,
        scheduler: any NotificationScheduling,
        zone: PolishTimeZone = .standard,
        now: @escaping @Sendable () -> Date = { Date() },
        deviceOffset: @escaping @Sendable (Date) -> Int = { TimeZone.current.secondsFromGMT(for: $0) },
        planOptions: NotificationPlanOptions = NotificationPlanOptions(),
        concurrentQueries: Int = RemindersService.concurrentQueries,
        backgroundScheduler: (any BackgroundRefreshScheduling)? = nil,
        backgroundOptions: BackgroundRefreshOptions = BackgroundRefreshOptions()
    ) {
        self.context = context
        self.store = store
        self.scheduler = scheduler
        self.zone = zone
        self.clock = now
        self.deviceOffset = deviceOffset
        self.planOptions = planOptions
        self.queryLimit = max(1, concurrentQueries)
        self.backgroundScheduler = backgroundScheduler
        self.backgroundOptions = backgroundOptions
    }

    public func now() -> Date { clock() }

    // MARK: cykl życia

    /// Odczyt pliku, sprzątanie po 6 godzinach, stan zgody i uzgodnienie z systemem.
    public func start() async {
        if let store {
            let result = store.load(now: now(), zone: zone)
            settings = result.file.settings
            reminders = Self.sorted(result.file.reminders)
            isReadOnly = result.isReadOnly
            loadProblem = result.problem
            backgroundState = result.file.backgroundRefresh ?? BackgroundRefreshState()
            revision += 1
        }
        removeExpired()
        authorization = await scheduler.authorization()
        await syncNotifications()
        await scheduleBackgroundRefresh()
    }

    /// Powrót na pierwszy plan: sprzątanie, stan zgody (mógł się zmienić w Ustawieniach),
    /// uzgodnienie z systemem, automatyczne sprawdzenie ramówek (najwyżej raz na godzinę).
    public func appDidBecomeActive() async {
        removeExpired()
        authorization = await scheduler.authorization()
        await syncNotifications()
        await checkSchedulesIfDue()
    }

    /// Przejście aplikacji w tło (`scenePhase == .background`): zgłoszenie (albo anulowanie)
    /// żądania sprawdzania ramówek w tle.
    public func appDidEnterBackground() async {
        await scheduleBackgroundRefresh()
    }

    /// Stan zgody odczytany na nowo (ekran „Ustawienia powiadomień” przy każdym wejściu).
    public func refreshAuthorization() async {
        authorization = await scheduler.authorization()
    }

    /// Przycisk „Zezwól na powiadomienia” (stan `notDetermined`).
    public func requestAuthorization() async {
        authorization = await scheduler.requestAuthorization()
        await syncNotifications()
    }

    // MARK: odczyt

    public func reminder(id: UUID) -> Reminder? {
        reminders.first { $0.id == id }
    }

    /// Przypomnienie tego samego programu (klucz programu albo klucz luźny).
    public func reminder(for candidate: ReminderCandidate) -> Reminder? {
        guard let key = candidate.programKey else { return nil }
        let index = currentKeyIndex
        if let exact = index.byProgramKey[key] {
            return exact
        }
        guard let loose = candidate.looseKey else { return nil }
        return index.byLooseKey[loose]
    }

    /// Przypomnienia po kluczach programu. Aplikacja pyta o każdy wiersz listy programów, więc
    /// klucze są liczone raz na zmianę listy przypomnień (`revision` rośnie przy każdej zmianie
    /// `reminders`). Przy kilku przypomnieniach o tym samym kluczu wygrywa pierwsze na liście.
    struct ReminderKeyIndex {
        let revision: Int
        let byProgramKey: [ReminderProgramKey: Reminder]
        let byLooseKey: [String: Reminder]

        init(_ reminders: [Reminder], revision: Int) {
            self.revision = revision
            var byProgramKey: [ReminderProgramKey: Reminder] = [:]
            var byLooseKey: [String: Reminder] = [:]
            for reminder in reminders {
                byProgramKey[reminder.programKey] = byProgramKey[reminder.programKey] ?? reminder
                byLooseKey[reminder.looseKey] = byLooseKey[reminder.looseKey] ?? reminder
            }
            self.byProgramKey = byProgramKey
            self.byLooseKey = byLooseKey
        }
    }

    private var currentKeyIndex: ReminderKeyIndex {
        if let keyIndex, keyIndex.revision == revision {
            return keyIndex
        }
        let index = ReminderKeyIndex(reminders, revision: revision)
        keyIndex = index
        return index
    }

    /// Opcje przy programie jako dane (nazwy, kolejność, szybka, arkusz, stan) — mechanizm
    /// (akcja nazwana, przesunięcie, menu kontekstowe) wybiera interfejs (sekcja 4.2).
    public func options(for candidate: ReminderCandidate) -> ReminderRowOptions {
        ReminderRowOptions.make(candidate: candidate, reminder: reminder(for: candidate), settings: settings, now: now())
    }

    /// Sekcja „Przypomnienie” w szczegółach programu; `nil` — bez sekcji (archiwum).
    public func detailsState(for candidate: ReminderCandidate) -> ReminderDetailsState? {
        ReminderDetailsState.make(candidate: candidate, reminder: reminder(for: candidate), settings: settings, now: now(), zone: zone)
    }

    /// Etykieta wiersza z dopiskiem „z przypomnieniem”, gdy program ma przypomnienie.
    public func rowLabel(_ label: String, for candidate: ReminderCandidate) -> String {
        VoiceOverLabels.withReminderState(label, hasReminder: reminder(for: candidate) != nil)
    }

    // MARK: czynności

    /// Szybka opcja („Przypomnij 15 minut przed”) — czas domyślny (także odstępy, jeśli włączone).
    public func quickAdd(_ candidate: ReminderCandidate) async -> ReminderActionResult {
        await add(candidate, timing: nil)
    }

    /// Nowe przypomnienie; `timing` z arkusza („Ustaw przypomnienie”) zapisuje się jako własny
    /// czas, `nil` — czas domyślny (sekcja 5.4).
    public func add(_ candidate: ReminderCandidate, timing: ReminderTiming?) async -> ReminderActionResult {
        if let existing = reminder(for: candidate) {
            return ReminderActionResult(status: .alreadySet, reminderID: existing.id)
        }
        var candidate = candidate
        if !candidate.isVerified {
            candidate = await verified(candidate)
        }
        let moment = now()
        guard ReminderUnavailability.evaluate(candidate, now: moment) == nil,
              let key = candidate.stationKey, let start = candidate.start, let startDate = candidate.startDate
        else {
            return ReminderActionResult(status: .unavailable)
        }
        if let existing = reminder(for: candidate) {
            return ReminderActionResult(status: .alreadySet, reminderID: existing.id)
        }
        guard !isReadOnly else {
            return failSave()
        }
        // Zgoda przy pierwszym ustawieniu przypomnienia, przed planowaniem (sekcja 6.1).
        if authorization == .notDetermined {
            authorization = await scheduler.authorization()
            if authorization == .notDetermined {
                authorization = await scheduler.requestAuthorization()
            }
        }
        let newReminder = Reminder(
            created: moment, stationKey: key, stationName: candidate.stationName, title: candidate.title,
            day: candidate.day, start: start, startDate: startDate, source: candidate.source,
            program: candidate.program, customTiming: timing,
            check: candidate.isVerified ? nil : ReminderCheck(date: moment, result: .unverified)
        )
        if let existing = self.reminder(for: candidate) {
            return ReminderActionResult(status: .alreadySet, reminderID: existing.id)
        }
        reminders = Self.sorted(reminders + [newReminder])
        revision += 1
        guard persist() else {
            reminders.removeAll { $0.id == newReminder.id }
            revision += 1
            return failSave()
        }
        let scheduled = await syncNotifications()
        var showsAlert = false
        var text: String?
        let effective = newReminder.timing(settings)
        if authorization == .denied {
            if settings.deniedAlertShown {
                text = ReminderText.addedNotificationsOff(newReminder.displayTitle)
            } else {
                settings.deniedAlertShown = true
                _ = persist()
                showsAlert = true
            }
        } else if ReminderSeries.leadHasPassed(start: startDate, timing: effective, now: moment) {
            text = ReminderText.addedLate(newReminder.displayTitle, minutesToStart: Self.minutes(from: moment, to: startDate))
        } else {
            text = ReminderText.added(newReminder.displayTitle, timing: effective)
        }
        if let text {
            context.announce(.finished(text))
        }
        if !scheduled {
            context.announce(.failed(ReminderText.scheduleFailed))
        }
        return ReminderActionResult(status: .done, reminderID: newReminder.id, announcement: text, showsDeniedAlert: showsAlert, schedulingFailed: !scheduled)
    }

    /// Zmiana w arkuszu („Zapisz”) — zapisuje własny czas.
    public func change(_ id: UUID, timing: ReminderTiming) async -> ReminderActionResult {
        guard let index = reminders.firstIndex(where: { $0.id == id }) else {
            context.announce(.failed(ReminderText.alreadyRemoved))
            return ReminderActionResult(status: .notFound, announcement: ReminderText.alreadyRemoved)
        }
        guard !isReadOnly else { return failSave() }
        let previous = reminders[index]
        reminders[index].customTiming = timing
        revision += 1
        guard persist() else {
            if let index = reminders.firstIndex(where: { $0.id == id }) {
                reminders[index] = previous
            }
            revision += 1
            return failSave()
        }
        let scheduled = await syncNotifications()
        let text = ReminderText.changed(previous.displayTitle, timing: timing)
        context.announce(.finished(text))
        if !scheduled {
            context.announce(.failed(ReminderText.scheduleFailed))
        }
        return ReminderActionResult(status: .done, reminderID: id, announcement: text, schedulingFailed: !scheduled)
    }

    /// „Usuń przypomnienie” — także oczekujące i dostarczone powiadomienia tej serii.
    public func remove(_ id: UUID) async -> ReminderActionResult {
        await remove(id, announces: true)
    }

    /// „Usuń wszystkie przypomnienia” (po potwierdzeniu w interfejsie).
    public func removeAll() async -> ReminderActionResult {
        guard !reminders.isEmpty else {
            return ReminderActionResult(status: .notFound)
        }
        guard !isReadOnly else { return failSave() }
        let previous = reminders
        reminders = []
        revision += 1
        guard persist() else {
            reminders = previous
            revision += 1
            return failSave()
        }
        let identifiers = previous.flatMap { NotificationIdentifiers.all(for: $0.id) }
        await scheduler.removePending(identifiers)
        await scheduler.removeDelivered(identifiers)
        await syncNotifications()
        let text = ReminderText.removedMany(previous.count)
        context.announce(.finished(text))
        return ReminderActionResult(status: .done, announcement: text)
    }

    /// Zmiana ustawień domyślnych: przeliczenie serii przypomnień z czasem domyślnym, bez
    /// ogłoszeń (sekcja 5.4). Okno odmowy (`deniedAlertShown`) zostaje bez zmian.
    @discardableResult
    public func updateSettings(_ newSettings: ReminderSettings) async -> Bool {
        var updated = newSettings
        updated.deniedAlertShown = settings.deniedAlertShown
        guard updated != settings else { return true }
        let previous = settings
        settings = updated
        revision += 1
        guard persist() else {
            settings = previous
            revision += 1
            context.announce(.failed(ReminderText.saveFailed))
            return false
        }
        return await syncNotifications()
    }

    // MARK: powiadomienia

    /// Reakcja na powiadomienie (`didReceive`). „Nie przypominaj więcej” usuwa przypomnienie
    /// bez ogłoszenia (aplikacja zwykle działa w tle).
    public func handleNotification(identifier: String, action: NotificationResponseAction) async -> ReminderRoute {
        if identifier == NotificationIdentifiers.guardian {
            await syncNotifications()
            return .remindersList(announcement: nil)
        }
        guard let parsed = NotificationIdentifiers.parse(identifier) else { return .none }
        switch action {
        case .stop:
            // Najpierw oczekujące — nawet gdy zapis pliku się nie uda (sekcja 6.9).
            await scheduler.removePending(NotificationIdentifiers.all(for: parsed.id))
            _ = await remove(parsed.id, announces: false)
            return .none
        case .open:
            await syncNotifications()
            guard let reminder = self.reminder(id: parsed.id) else {
                return .remindersList(announcement: ReminderText.alreadyRemoved)
            }
            return .details(reminderID: reminder.id, source: reminder.detailsSource)
        }
    }

    /// Uzgodnienie planu z systemem (sekcja 6.2): szeregowo, idempotentnie. Zwraca `false`,
    /// gdy któregoś powiadomienia nie udało się dodać.
    @discardableResult
    public func syncNotifications() async -> Bool {
        let previous = syncTask
        let task = Task { @MainActor [weak self] () -> Bool in
            _ = await previous?.value
            guard let self else { return true }
            return await self.performSync()
        }
        syncTask = task
        return await task.value
    }

    private func performSync() async -> Bool {
        let plan = NotificationPlanner.plan(
            reminders: reminders, settings: settings, now: now(), zone: zone,
            deviceOffset: deviceOffset, options: planOptions
        )
        let pending = await scheduler.pending()
        let changes = NotificationPlanner.changes(plan: plan, pending: pending)
        await scheduler.removePending(changes.remove)
        var succeeded = true
        for notification in changes.add {
            do {
                try await scheduler.add(notification)
            } catch {
                succeeded = false
            }
        }
        lastPlan = plan
        return succeeded
    }

    // MARK: uzgadnianie z ramówką (sekcja 6.6)

    /// Wczytana lista programów (dowolny ekran) — bez dodatkowych zapytań. Pomija listy, które
    /// nie są pełną ramówką stacji: wycinki transmisji na żywo, wyniki wyszukiwania, archiwum.
    public func ingest(_ items: [ScheduleItem], from listSource: ProgramListModel.Source, showsLiveOnly: Bool) {
        guard !showsLiveOnly, let identity = ListIdentity(listSource) else { return }
        var changed: [Reminder] = []
        var modified = false
        let moment = now()
        // Lista przygotowana raz, przy pierwszym przypomnieniu z tej ramówki.
        var schedule: ReminderReconciler.Schedule?
        for (index, reminder) in reminders.enumerated() {
            let queries = ReminderReconciler.queries(for: reminder)
            guard queries.count == 1, let query = queries.first, ListIdentity(query) == identity else { continue }
            let prepared = schedule ?? ReminderReconciler.Schedule(lists: [items], zone: zone)
            schedule = prepared
            let outcome = ReminderReconciler.reconcile(reminder, in: prepared)
            let updated = ReminderReconciler.applying(outcome, to: reminder, replacementSource: identity.source, now: moment)
            if updated != reminder {
                reminders[index] = updated
                modified = true
                if case .timeChanged = outcome {
                    changed.append(updated)
                }
            }
        }
        guard modified else { return }
        reminders = Self.sorted(reminders)
        revision += 1
        _ = persist()
        announceTimeChanges(changed)
        if !changed.isEmpty {
            Task { await self.syncNotifications() }
        }
    }

    /// Sprawdzenie ramówek: „Odśwież” na ekranie „Przypomnienia” (`userInitiated`, wszystkie
    /// przypomnienia, ogłoszenia startu z opóźnieniem, końca i błędu) albo automatyczne
    /// (tylko zmiany godzin). Zwraca liczbę sprawdzonych przypomnień.
    @discardableResult
    public func checkSchedules(forceRefresh: Bool = false, userInitiated: Bool = true) async -> Int {
        guard !isChecking else { return 0 }
        let moment = now()
        let targets = userInitiated ? reminders : reminders.filter { reminder in
            reminder.startDate.timeIntervalSince(moment) <= Self.automaticHorizon
                && (reminder.check.map { moment.timeIntervalSince($0.date) >= Self.automaticStaleAfter } ?? true)
        }
        guard !targets.isEmpty else {
            if userInitiated {
                context.announce(.finished(ReminderText.checked(0)))
            }
            return 0
        }
        isChecking = true
        var queries: [ReminderReconciler.Query] = []
        for reminder in targets {
            for query in ReminderReconciler.queries(for: reminder) where !queries.contains(query) {
                queries.append(query)
            }
        }
        let announceTask: Task<Void, Never>? = userInitiated
            ? context.scheduleStartAnnouncement(ReminderText.checking) { [weak self] in self?.isChecking == true }
            : nil
        let results = await Self.fetchAll(queries, backend: context.backend, forceRefresh: forceRefresh, limit: queryLimit)
        announceTask?.cancel()
        isChecking = false

        let (checkedCount, changed, firstError) = apply(results, to: targets.map(\.id))
        _ = persist()
        if userInitiated {
            if checkedCount == 0, let firstError {
                context.announce(.failed(AnnouncementTexts.error(firstError.message)))
            } else {
                context.announce(.finished(ReminderText.checked(checkedCount)))
            }
        }
        announceTimeChanges(changed)
        if !changed.isEmpty {
            await syncNotifications()
        }
        return checkedCount
    }

    /// Wyniki zapytań naniesione na przypomnienia (reguły 6.6). Przypomnienie z nieudanym
    /// zapytaniem zostaje bez zmian i bez adnotacji (reguła 5).
    private func apply(
        _ results: [ReminderReconciler.Query: Result<[ScheduleItem], BridgeError>], to ids: [UUID]
    ) -> (checked: Int, changed: [Reminder], firstError: BridgeError?) {
        var changed: [Reminder] = []
        var checkedCount = 0
        var firstError: BridgeError?
        let applied = now()
        for id in ids {
            guard let index = reminders.firstIndex(where: { $0.id == id }) else { continue }
            let reminder = reminders[index]
            let reminderQueries = ReminderReconciler.queries(for: reminder)
            var lists: [[ScheduleItem]] = []
            var failed = false
            for query in reminderQueries {
                switch results[query] {
                case .success(let items)?:
                    lists.append(items)
                case .failure(let error)?:
                    failed = true
                    firstError = firstError ?? error
                case nil:
                    failed = true
                }
            }
            guard !failed else { continue }
            checkedCount += 1
            let outcome = ReminderReconciler.reconcile(reminder, lists: lists, zone: zone)
            let updated = ReminderReconciler.applying(outcome, to: reminder, replacementSource: reminderQueries.first?.reminderSource, now: applied)
            reminders[index] = updated
            if case .timeChanged = outcome {
                changed.append(updated)
            }
        }
        reminders = Self.sorted(reminders)
        revision += 1
        return (checkedCount, changed, firstError)
    }

    // MARK: sprawdzanie w tle (decyzja 13, sekcja 6.6)

    /// Żądanie następnego uruchomienia w tle albo `nil` (nic do sprawdzania).
    public func backgroundRefreshRequest() -> BackgroundRefreshRequest? {
        BackgroundRefreshPlanner.nextEarliestBegin(reminders: reminders, now: now(), options: backgroundOptions)
            .map { BackgroundRefreshRequest(earliestBeginDate: $0) }
    }

    /// Zgłasza albo anuluje żądanie w systemie. Wołać przy przejściu aplikacji w tło, po zmianie
    /// przypomnień i po każdym uruchomieniu w tle (robi to `performBackgroundRefresh`).
    @discardableResult
    public func scheduleBackgroundRefresh() async -> BackgroundRefreshRequest? {
        guard let backgroundScheduler else { return nil }
        guard let request = backgroundRefreshRequest() else {
            await backgroundScheduler.cancel(identifier: BackgroundRefreshIdentifiers.task)
            return nil
        }
        do {
            try await backgroundScheduler.submit(request)
            return request
        } catch {
            return nil
        }
    }

    /// Jedno uruchomienie w tle (obsługa `BGAppRefreshTask` w 16b): plan od najbliższej emisji,
    /// zapytania partiami po `concurrentQueries` do `deadline` albo anulowania zadania (system
    /// kończy czas — `expirationHandler`), uzgodnienie bez ogłoszeń, nowy plan powiadomień,
    /// zapis stanu i zgłoszenie następnego żądania. Wymaga uruchomionego mostu.
    public func performBackgroundRefresh(deadline: Date? = nil) async -> BackgroundRefreshResult {
        let started = now()
        let limit = deadline ?? started.addingTimeInterval(backgroundOptions.timeBudget)
        removeExpired()
        backgroundState.lastStarted = started
        let plan = BackgroundRefreshPlanner.plan(reminders: reminders, now: started, options: backgroundOptions)
        var results: [ReminderReconciler.Query: Result<[ScheduleItem], BridgeError>] = [:]
        var remaining = plan.queries[...]
        var interrupted = false
        while !remaining.isEmpty {
            if Task.isCancelled || now() >= limit {
                interrupted = true
                break
            }
            let batch = Array(remaining.prefix(backgroundOptions.concurrentQueries))
            remaining = remaining.dropFirst(batch.count)
            let fetched = await Self.fetchAll(batch, backend: context.backend, forceRefresh: false, limit: batch.count)
            results.merge(fetched) { $1 }
        }
        if Task.isCancelled, !remaining.isEmpty {
            interrupted = true
        }
        let completedIDs = plan.reminderIDs.filter { id in
            guard let reminder = self.reminder(id: id) else { return false }
            return ReminderReconciler.queries(for: reminder).allSatisfy { results[$0] != nil }
        }
        let (checked, changed, _) = apply(results, to: completedIDs)
        let failed = results.values.filter { if case .failure = $0 { return true } else { return false } }.count
        backgroundState = BackgroundRefreshState(
            lastStarted: started, lastFinished: now(), checked: checked, failedQueries: failed,
            changed: changed.count, interrupted: interrupted
        )
        revision += 1
        _ = persist()
        if !changed.isEmpty {
            await syncNotifications()
        }
        let next = await scheduleBackgroundRefresh()
        return BackgroundRefreshResult(checked: checked, failedQueries: failed, changed: changed.count, interrupted: interrupted, nextRequest: next)
    }

    /// Automatyczne sprawdzenie przy powrocie na pierwszy plan — najwyżej raz na godzinę.
    public func checkSchedulesIfDue() async {
        let moment = now()
        if let lastAutomaticCheck, moment.timeIntervalSince(lastAutomaticCheck) < Self.automaticInterval {
            return
        }
        lastAutomaticCheck = moment
        await checkSchedules(forceRefresh: false, userInitiated: false)
    }

    /// Wynik wyszukiwania: dzień emisji ustalany z ramówki stacji (sekcja 6.4) — pozycja
    /// odszukana po tytule i godzinie. Bez odpowiedzi albo bez pozycji kandydat zostaje
    /// niesprawdzony (przypomnienie dostanie adnotację „nie sprawdzono w ramówce”).
    public func verified(_ candidate: ReminderCandidate) async -> ReminderCandidate {
        guard !candidate.isVerified, case .schedule(let item) = candidate.program,
              let key = candidate.stationKey, let start = item.start
        else {
            return candidate
        }
        do {
            let result = try await context.backend.schedule(
                kind: key.kind, source: key.station(name: candidate.stationName), day: item.day, forceRefresh: false
            )
            let days = BroadcastDayResolver.calendarDays(for: result.items)
            let title = ReminderNormalization.title(item.title)
            guard let index = result.items.indices.first(where: {
                result.items[$0].start == start && ReminderNormalization.title(result.items[$0].title) == title
            }) else {
                return candidate
            }
            var verified = candidate
            verified.broadcastDay = days[index]
            let startDate = zone.date(day: days[index], time: start)
            verified.startDate = startDate
            verified.endDate = ReminderCandidates.endDate(start: startDate, day: days[index], startTime: start, end: item.end, zone: zone)
            verified.isVerified = true
            return verified
        } catch {
            return candidate
        }
    }

    // MARK: wewnętrzne

    private func remove(_ id: UUID, announces: Bool) async -> ReminderActionResult {
        guard let index = reminders.firstIndex(where: { $0.id == id }) else {
            await scheduler.removePending(NotificationIdentifiers.all(for: id))
            return ReminderActionResult(status: .notFound)
        }
        guard !isReadOnly else { return failSave(announces: announces) }
        let removed = reminders.remove(at: index)
        revision += 1
        let identifiers = NotificationIdentifiers.all(for: id)
        guard persist() else {
            // Powiadomienia i tak znikają; przypomnienie wraca na listę (zapis się nie udał).
            await scheduler.removePending(identifiers)
            reminders = Self.sorted(reminders + [removed])
            revision += 1
            return failSave(announces: announces)
        }
        await scheduler.removePending(identifiers)
        await scheduler.removeDelivered(identifiers)
        await syncNotifications()
        let text = ReminderText.removed(removed.displayTitle)
        if announces {
            context.announce(.finished(text))
        }
        return ReminderActionResult(status: .done, reminderID: id, announcement: announces ? text : nil)
    }

    private func failSave(announces: Bool = true) -> ReminderActionResult {
        if announces {
            context.announce(.failed(ReminderText.saveFailed))
        }
        return ReminderActionResult(status: .saveFailed, announcement: announces ? ReminderText.saveFailed : nil)
    }

    /// Zapis pliku; `false` — nie udał się albo plik jest tylko do odczytu.
    private func persist() -> Bool {
        guard let store else { return true }
        guard !isReadOnly else { return false }
        do {
            try store.save(ReminderFile(
                version: store.migrations.currentVersion, settings: settings, reminders: reminders,
                backgroundRefresh: backgroundState == BackgroundRefreshState() ? nil : backgroundState
            ))
            return true
        } catch {
            return false
        }
    }

    private func removeExpired() {
        let kept = ReminderStore.removingExpired(reminders, now: now())
        guard kept.count != reminders.count else { return }
        reminders = kept
        revision += 1
        _ = persist()
    }

    private func announceTimeChanges(_ changed: [Reminder]) {
        if changed.count == 1, let reminder = changed.first {
            context.announce(.info(ReminderText.timeChanged(reminder.displayTitle, now: reminder.start)))
        } else if changed.count > 1 {
            context.announce(.info(ReminderText.timesChanged(changed.count)))
        }
    }

    static func sorted(_ reminders: [Reminder]) -> [Reminder] {
        reminders.sorted { lhs, rhs in
            if lhs.startDate != rhs.startDate { return lhs.startDate < rhs.startDate }
            if lhs.title != rhs.title { return lhs.title < rhs.title }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    /// Minuty do rozpoczęcia, zaokrąglone, co najmniej 1.
    static func minutes(from start: Date, to end: Date) -> Int {
        max(1, Int((end.timeIntervalSince(start) / 60).rounded()))
    }

    nonisolated static func fetchAll(
        _ queries: [ReminderReconciler.Query], backend: any Backend, forceRefresh: Bool, limit: Int
    ) async -> [ReminderReconciler.Query: Result<[ScheduleItem], BridgeError>] {
        var results: [ReminderReconciler.Query: Result<[ScheduleItem], BridgeError>] = [:]
        await withTaskGroup(of: (ReminderReconciler.Query, Result<[ScheduleItem], BridgeError>).self) { group in
            var iterator = queries.makeIterator()
            var running = 0
            while running < max(1, limit), let query = iterator.next() {
                group.addTask { (query, await RemindersService.fetch(query, backend: backend, forceRefresh: forceRefresh)) }
                running += 1
            }
            while let finished = await group.next() {
                results[finished.0] = finished.1
                if let next = iterator.next() {
                    group.addTask { (next, await RemindersService.fetch(next, backend: backend, forceRefresh: forceRefresh)) }
                }
            }
        }
        return results
    }

    nonisolated static func fetch(
        _ query: ReminderReconciler.Query, backend: any Backend, forceRefresh: Bool
    ) async -> Result<[ScheduleItem], BridgeError> {
        do {
            switch query {
            case .schedule(let kind, let station, let day):
                return .success(try await backend.schedule(kind: kind, source: station, day: day, forceRefresh: forceRefresh).items)
            case .category(let categoryId, let station, let day):
                return .success(try await backend.categorySchedule(
                    categoryId: categoryId, source: station, day: day, liveOnly: false, forceRefresh: forceRefresh
                ).items)
            }
        } catch {
            return .failure(BridgeError.wrapping(error))
        }
    }
}

/// Tożsamość pełnej ramówki stacji: rodzaj stacji, dostawca, stacja i dzień ramówki. Lista
/// z ekranu i zapytanie uzgadniania z tą samą tożsamością dają tę samą ramówkę.
struct ListIdentity: Hashable {
    let kind: ScheduleKind
    let providerId: String
    let sourceId: String
    let day: CalendarDay
    /// Źródło przypomnienia po zastąpieniu pozycji pozycją z tej listy.
    let source: ReminderSource

    static func == (lhs: ListIdentity, rhs: ListIdentity) -> Bool {
        (lhs.kind, lhs.providerId, lhs.sourceId, lhs.day) == (rhs.kind, rhs.providerId, rhs.sourceId, rhs.day)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(kind)
        hasher.combine(providerId)
        hasher.combine(sourceId)
        hasher.combine(day)
    }

    init?(_ listSource: ProgramListModel.Source) {
        switch listSource {
        case .schedule(let kind, let station, let day):
            if kind == .favorites {
                guard let favorite = station.favorite else { return nil }
                self.kind = ScheduleKind(rawValue: favorite.kind.rawValue)
                self.providerId = favorite.providerId
                self.sourceId = favorite.sourceId
                // Pozycje Ulubionych mają dostawcę `favorites` — szczegóły tylko przez ten rodzaj.
                self.source = .schedule(kind: .favorites)
            } else {
                self.kind = kind
                self.providerId = station.providerId
                self.sourceId = station.sourceId
                self.source = .schedule(kind: kind)
            }
            self.day = day
        case .category(let categoryId, let station, let day, let liveOnly):
            guard !liveOnly else { return nil }
            self.kind = .tv
            self.providerId = station.providerId
            self.sourceId = station.sourceId
            self.day = day
            self.source = .category(categoryId: categoryId)
        case .search, .archive:
            return nil
        }
    }

    init(_ query: ReminderReconciler.Query) {
        switch query {
        case .schedule(let kind, let station, let day):
            self.kind = kind
            self.providerId = station.providerId
            self.sourceId = station.sourceId
            self.day = day
        case .category(_, let station, let day):
            self.kind = .tv
            self.providerId = station.providerId
            self.sourceId = station.sourceId
            self.day = day
        }
        self.source = query.reminderSource
    }
}
