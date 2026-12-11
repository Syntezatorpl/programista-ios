import Foundation
import Observation
import ProgramistaKit
import UIKit

/// Zależności aplikacji (krok 7): jedno zaplecze, jeden `ModelContext`, modele zakładek
/// Telewizja i Radio oraz utrzymanie. Kroki 8–10 tworzą modele swoich ekranów same,
/// z `context` (i `maintenance`). Krok 11: model zakładki udogodnień też jest tutaj, bo
/// analiza udogodnień rusza przy starcie aplikacji, a nie przy pierwszym wejściu do zakładki.
///
/// Start jak w wersji desktop (`MainFrame.__init__`): zakładki od razu wczytują to, co
/// jest w cache i w zainstalowanych paczkach, a w tle trwa sprawdzenie aktualizacji
/// dostawców (`_auto_update_providers`). Po nim `context.dataRevision` rośnie i otwarte
/// listy wczytują się ponownie po cichu, bez utraty miejsca i fokusu (wiersze mają stałe
/// identyfikatory, a dane w czasie ładowania zostają na ekranie) — tylko po zainstalowaniu
/// nowych paczek (krok 11). Potem, jak desktop przy budowie zakładki udogodnień
/// (`TvAccessibilityTab`), rusza analiza udogodnień: gotowy indeks albo analiza w tle,
/// bez ogłoszeń, dopóki zakładka nie jest wybrana.
@MainActor
@Observable
final class AppServices {
    let launch: UITestLaunchOptions
    let backend: any Backend
    let announcer: VoiceOverAnnouncer
    let context: ModelContext
    let television: ScheduleBrowserModel
    let radio: ScheduleBrowserModel
    let maintenance: MaintenanceModel
    /// Zakładka „Programy TV z udogodnieniami” (krok 11: wspólny model, analiza od startu).
    let accessibility: AccessibilityTabModel
    /// Wybrana zakładka. Ogłoszenia analizy udogodnień przełącza `RootTabView` przy każdej
    /// zmianie (`accessibility.announcesWork`).
    var selectedTab: AppTab
    /// Krok 16b: przypomnienia o emisji (`docs/ios/powiadomienia.md`) — usługa z pakietu,
    /// centrum powiadomień systemu (albo atrapa w testach interfejsu) i zadanie w tle.
    let reminders: RemindersService
    /// Arkusz „Przypomnienie” (jeden na aplikację, pokazuje go `RootTabView`).
    var reminderSheet: ReminderSheetItem?
    /// Okno „Powiadomienia są wyłączone” — raz, po pierwszej odmowie zgody (sekcja 6.1).
    var showsNotificationsDeniedAlert = false
    /// Trasa ze stuknięcia powiadomienia; otwiera ją stos wybranej zakładki (`TabRootStack`).
    var pendingReminderRoute: PendingReminderRoute?
    /// Krok 20: ile razy zamknęła się nakładka nad ekranem (arkusz „Przypomnienie”, okno
    /// „Powiadomienia są wyłączone”, menu kontekstowe wiersza). Widoczny ekran przywraca wtedy
    /// fokus VoiceOver na element, z którego nakładkę otwarto (`ListFocusModifier`,
    /// `FocusPlanner.overlayDismissed`) — system stawiał go na górze ekranu („Wróć”).
    private(set) var overlayClosings = 0

    /// Nakładka nad wszystkimi zakładkami jest otwarta (arkusz albo okno).
    var isOverlayPresented: Bool {
        reminderSheet != nil || showsNotificationsDeniedAlert
    }

    private let startup: (@Sendable () async throws -> Void)?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var remindersStart: Task<Void, Never>?
    @ObservationIgnored private var systemObservers: [NSObjectProtocol] = []
    #if DEBUG
    @ObservationIgnored private var uiTestChannel: UITestChannel?
    #endif

    init(
        launch: UITestLaunchOptions,
        backend: any Backend,
        dayClock: any DayClock,
        startup: (@Sendable () async throws -> Void)?,
        makeReminders: (ProgramistaKit.ModelContext) -> RemindersService
    ) {
        let announcer = VoiceOverAnnouncer()
        let context = ModelContext(backend: backend, dayClock: dayClock, announcer: announcer)
        self.reminders = makeReminders(context)
        self.launch = launch
        self.backend = backend
        self.announcer = announcer
        self.context = context
        self.television = ScheduleBrowserModel(kind: .tv, context: context)
        self.radio = ScheduleBrowserModel(kind: .radio, context: context)
        self.maintenance = MaintenanceModel(context: context)
        let initialTab = launch.initialTab ?? .television
        let accessibility = AccessibilityTabModel(context: context)
        accessibility.announcesWork = initialTab == .accessibility
        self.accessibility = accessibility
        self.selectedTab = initialTab
        self.startup = startup
    }

    /// Usługi aplikacji — jedne na proces. Delegat powiadomień i zadanie w tle (system woła
    /// je poza widokami, także przy uruchomieniu w tle) sięgają po nie tutaj.
    static let shared = AppServices.make()

    /// Aplikacja z prawdziwym zapleczem Pythona albo — w testach interfejsu (tylko
    /// konfiguracja Debug) — z atrapą na przykładowych odpowiedziach.
    static func make() -> AppServices {
        let launch = UITestLaunchOptions(environment: ProcessInfo.processInfo.environment)
        #if DEBUG
        if launch.usesMock, let services = makeUITestServices(launch: launch) {
            return services
        }
        #endif
        let environment = AppEnvironment.standard()
        let python = PythonBackend(environment: environment)
        return AppServices(
            launch: launch,
            backend: python,
            dayClock: SystemDayClock(),
            startup: { _ = try await python.startup.run() },
            makeReminders: { context in
                // Plik `przypomnienia.json` obok ulubionych i ustawień mostu (sekcja 7).
                RemindersService(
                    context: context,
                    store: ReminderStore(directory: environment.dataDirectory),
                    scheduler: UserNotificationScheduler(),
                    backgroundScheduler: BackgroundRefreshTaskScheduler()
                )
            }
        )
    }

    /// Wołane raz, przy pierwszym pojawieniu się okna. Listy zakładek wczytują się same
    /// (`PythonBackend` czeka na start środowiska przed każdą metodą); tu startuje
    /// pobranie stacji kategorii Sport (krok 19) i sprawdzenie dostawców w tle, a po nim
    /// analiza udogodnień (także po nieudanym
    /// sprawdzeniu — desktop liczy indeks przy starcie zawsze). Błąd startu Pythona pokazują
    /// listy zakładek w treści ekranu, z przyciskiem „Spróbuj ponownie”.
    func startIfNeeded() {
        guard !started else { return }
        started = true
        #if DEBUG
        if let directory = launch.channelDirectory {
            let channel = UITestChannel(directory: URL(fileURLWithPath: directory), services: self)
            uiTestChannel = channel
            channel.start()
        }
        #endif
        observeSystemTimeChanges()
        Task { await self.remindersReady() }
        let startup = self.startup
        let maintenance = self.maintenance
        let accessibility = self.accessibility
        let liveSportFilter = context.liveSportFilter
        Task {
            if let startup {
                do {
                    try await startup()
                } catch {
                    return
                }
            }
            // Krok 19: lista stacji kategorii Sport (przy których kanałach jest przełącznik
            // „Pokaż tylko programy na żywo”) — po cichu, obok sprawdzenia dostawców, żeby przy
            // otwarciu kanału była zwykle już znana.
            Task { await liveSportFilter.loadSportStationsIfNeeded() }
            await maintenance.updateProviders(automatic: true)
            // Jeśli zakładka udogodnień była już otwarta, ten sam model niczego nie powtarza.
            await accessibility.loadIfNeeded()
        }
    }

    // MARK: przypomnienia (krok 16b)

    /// Usługa przypomnień wczytana (plik, sprzątanie, stan zgody, uzgodnienie z systemem).
    /// Raz na proces — przy starcie okna, przy uruchomieniu w tle i przed obsługą powiadomienia.
    func remindersReady() async {
        if remindersStart == nil {
            let reminders = self.reminders
            remindersStart = Task { await reminders.start() }
        }
        await remindersStart?.value
    }

    /// `scenePhase == .active`: sprzątanie, stan zgody, uzgodnienie, sprawdzenie ramówek
    /// najwyżej raz na godzinę (sekcja 6.6).
    func appBecameActive() {
        Task {
            await remindersReady()
            await reminders.appDidBecomeActive()
        }
    }

    /// `scenePhase == .background`: żądanie sprawdzania ramówek w tle (albo jego anulowanie).
    func appEnteredBackground() {
        Task {
            await remindersReady()
            await reminders.appDidEnterBackground()
        }
    }

    /// Powiadomienie przyszło przy otwartej aplikacji (`willPresent`): uzgodnienie planu.
    func notificationWillPresent() async {
        await remindersReady()
        await reminders.syncNotifications()
    }

    /// Stuknięcie powiadomienia albo „Nie przypominaj więcej” (`didReceive`, sekcje 6.8 i 6.9).
    func handleNotificationResponse(identifier: String, action: NotificationResponseAction) async {
        await remindersReady()
        let route = await reminders.handleNotification(identifier: identifier, action: action)
        switch route {
        case .details(let reminderID, let source):
            let candidate = reminders.reminder(id: reminderID).map { reminders.candidate(for: $0) }
            pendingReminderRoute = PendingReminderRoute(
                target: .details(ReminderDetailsRoute(reminderID: reminderID, source: source, candidate: candidate))
            )
        case .remindersList(let announcement):
            pendingReminderRoute = PendingReminderRoute(target: .list(announcement: announcement))
        case .none:
            break
        }
    }

    /// Opcja przy programie (wiersz listy, szczegóły programu): ustawienie, arkusz, usunięcie,
    /// edycja. Ogłoszenia wyniku daje usługa; po pierwszej odmowie zgody — okno z „Otwórz Ustawienia”.
    func perform(_ option: ReminderOption, for candidate: ReminderCandidate) {
        switch option.kind {
        case .quickAdd:
            Task {
                let result = await reminders.quickAdd(candidate)
                handle(result)
            }
        case .chooseTime:
            reminderSheet = ReminderSheetItem(model: ReminderSheetModel(candidate: candidate, service: reminders))
        case .remove, .change:
            guard let id = reminders.reminder(for: candidate)?.id else { return }
            perform(option, reminderID: id)
        }
    }

    /// Opcja na wierszu listy przypomnień („Usuń przypomnienie”, „Edytuj przypomnienie…”).
    func perform(_ option: ReminderOption, reminderID: UUID) {
        switch option.kind {
        case .remove:
            Task { _ = await reminders.remove(reminderID) }
        case .change:
            if let model = ReminderSheetModel(reminderID: reminderID, service: reminders) {
                reminderSheet = ReminderSheetItem(model: model)
            } else {
                announcer.announce(.failed(ReminderText.alreadyRemoved))
            }
        case .quickAdd, .chooseTime:
            break
        }
    }

    /// Wynik czynności: okno po pierwszej odmowie zgody.
    func handle(_ result: ReminderActionResult) {
        if result.showsDeniedAlert {
            showsNotificationsDeniedAlert = true
        }
    }

    // MARK: nakładki i fokus (krok 20)

    /// Nakładka (arkusz, okno, menu kontekstowe) się zamknęła: koniec wstrzymania ogłoszeń
    /// i cisza do pierwszej próby przywrócenia fokusu, a widoczny ekran przywraca fokus na element,
    /// z którego nakładkę otwarto. Gdy w jej miejsce otwiera się następna (np. „Wybierz czas
    /// przypomnienia…” z menu kontekstowego otwiera arkusz) — fokus wróci po jej zamknięciu.
    func overlayClosed() {
        announcer.releaseOverlay(focusAfter: FocusPlanner.defaultFocusAttempts[0])
        guard !isOverlayPresented else { return }
        overlayClosings += 1
    }

    /// Czynność z menu kontekstowego wiersza (z VoiceOver — po stuknięciu dwukrotnym
    /// z przytrzymaniem; akcja nazwana z pokrętła „Czynności” tego nie woła, bo menu się wtedy
    /// nie otwiera — krok 21): menu się zamyka, a VoiceOver przenosi fokus — ogłoszenie wyniku
    /// czeka, aż fokus wróci na wiersz. Wołać po wykonaniu czynności (wtedy wiadomo, czy otworzyła
    /// arkusz).
    func rowMenuActionPerformed() {
        overlayClosed()
    }

    /// Pozycja menu „Więcej” albo wybór w menu (np. „Odśwież”, „Wyczyść cache”): menu się zamyka,
    /// a VoiceOver wraca na przycisk menu — ogłoszenie wyniku czeka, żeby go nie przerwał.
    func menuItemChosen() {
        announcer.focusWillMove(after: FocusPlanner.defaultFocusAttempts[0])
    }

    /// Zmiana strefy czasowej albo daty systemowej: plan od nowa (tylko gdy aplikacja działa).
    private func observeSystemTimeChanges() {
        let names: [Notification.Name] = [.NSSystemTimeZoneDidChange, UIApplication.significantTimeChangeNotification]
        for name in names {
            let observer = NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    Task { await self.reminders.syncNotifications() }
                }
            }
            systemObservers.append(observer)
        }
    }

    /// Aplikacja jako gospodarz testów jednostkowych (krok 6): testy same sterują
    /// zapleczem, więc okno niczego nie wczytuje i nie uruchamia Pythona.
    static var isHostingUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil
    }
}
