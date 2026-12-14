import Foundation
import Observation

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
    public internal(set) var reminders: [Reminder] = []
    public private(set) var settings = ReminderSettings()
    public private(set) var authorization: NotificationAuthorization = .notDetermined
    /// „Nie udało się odczytać zapisanych przypomnień. Zachowano kopię pliku.” albo brak.
    public private(set) var loadProblem: String?
    /// Plik z nowszej wersji aplikacji — zmiany nie są zapisywane (sekcja 7).
    public private(set) var isReadOnly = false
    /// Trwa sprawdzanie ramówek („Odśwież” na ekranie „Przypomnienia”).
    public internal(set) var isChecking = false
    /// Ostatni plan powiadomień (ile zaplanowano, czy jest strażnik).
    public internal(set) var lastPlan: NotificationPlan?
    /// Rośnie przy każdej zmianie przypomnień (dla widoków i testów).
    public internal(set) var revision = 0
    /// Stan ostatniego sprawdzania w tle (zapisany w pliku).
    public internal(set) var backgroundState = BackgroundRefreshState()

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

    @ObservationIgnored var syncTask: Task<Bool, Never>?
    @ObservationIgnored var lastAutomaticCheck: Date?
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

    /// Kandydaci z listy w strefie usługi (atrapa i testy mogą mieć inną niż systemowa).
    public func candidates(
        for items: [ScheduleItem], source: ProgramListModel.Source, showsLiveOnly: Bool
    ) -> [ReminderCandidate] {
        ReminderCandidates.forList(items, source: source, showsLiveOnly: showsLiveOnly, zone: zone)
    }

    /// Kandydat z „Teraz w TV” w chwili „teraz” usługi (atrapa: stała chwila).
    public func candidate(forNowTv item: NowTvItem) -> ReminderCandidate {
        ReminderCandidates.forNowTv(item, now: now(), zone: zone)
    }

    /// Kandydat zapisanego przypomnienia (szczegóły z listy przypomnień i z powiadomienia).
    public func candidate(for reminder: Reminder) -> ReminderCandidate {
        ReminderCandidates.forReminder(reminder, zone: zone)
    }

    /// Centrum powiadomień usługi — kanał testów interfejsu odczytuje plan atrapy
    /// (`InMemoryNotificationScheduler.pendingSorted`) albo oczekujące żądania systemu.
    public var notificationScheduler: any NotificationScheduling { scheduler }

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

    // MARK: wewnętrzne

    func remove(_ id: UUID, announces: Bool) async -> ReminderActionResult {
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
    func persist() -> Bool {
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

    func removeExpired() {
        let kept = ReminderStore.removingExpired(reminders, now: now())
        guard kept.count != reminders.count else { return }
        reminders = kept
        revision += 1
        _ = persist()
    }

    func announceTimeChanges(_ changed: [Reminder]) {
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
}
