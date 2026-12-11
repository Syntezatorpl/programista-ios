#if DEBUG
import Foundation
import ProgramistaKit
import UIKit
import UserNotifications

extension AppServices {
    /// Aplikacja na atrapie dla testów interfejsu: przykładowe odpowiedzi mostu skopiowane
    /// do paczki w konfiguracji Debug (`ios/scripts/copy-ui-test-fixtures.sh`), „dziś”
    /// z przykładów (2026-12-08), żeby etykiety dni i transkrypty były powtarzalne.
    static func makeUITestServices(launch: UITestLaunchOptions) -> AppServices? {
        guard let directory = Bundle.main.url(forResource: "UITestFixtures", withExtension: nil),
              let catalog = try? FixtureCatalog(directory: directory)
        else {
            return nil
        }
        // Krok 16b: przypomnienia na atrapie — stała chwila „teraz” (domyślnie 19:00 dnia
        // przykładów), centrum powiadomień w pamięci ze stanem zgody ze zmiennej
        // `PROGRAMISTA_UI_POWIADOMIENIA` (albo prawdziwe centrum systemu), plik w katalogu
        // wymiany testu (nowy przy każdym uruchomieniu sesji testu), telefon w Polsce.
        let reminderOptions = UITestReminderOptions(environment: ProcessInfo.processInfo.environment)
        let now = reminderOptions.resolvedNow(today: catalog.today)
        let base = launch.channelDirectory.map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("programista-ui-\(UUID().uuidString)")
        let remindersDirectory = base.appendingPathComponent("przypomnienia", isDirectory: true)
        if UITestReminderOptions.seedsSample(ProcessInfo.processInfo.environment) {
            // Przykładowe przypomnienia zapisane przed startem usługi — bez ogłoszeń.
            try? ReminderStore(directory: remindersDirectory).save(UITestReminderOptions.sampleFile(today: catalog.today, now: now))
        }
        let scheduler: any NotificationScheduling
        if let authorization = reminderOptions.notifications.authorization {
            scheduler = InMemoryNotificationScheduler(authorization: authorization, answer: reminderOptions.notifications.answer)
        } else {
            scheduler = UserNotificationScheduler()
        }
        return AppServices(
            launch: launch,
            backend: UITestBackend(catalog: catalog, scenario: launch.scenario),
            dayClock: FixedDayClock(catalog.today),
            startup: nil,
            makeReminders: { context in
                RemindersService(
                    context: context,
                    store: ReminderStore(directory: remindersDirectory),
                    scheduler: scheduler,
                    now: { now },
                    deviceOffset: { PolishTimeZone.standard.secondsFromGMT(at: $0) },
                    backgroundScheduler: InMemoryBackgroundRefreshScheduler()
                )
            }
        )
    }
}

/// Wymiana z testem interfejsu przez katalog `PROGRAMISTA_UI_KANAL` (aplikacja
/// i test na symulatorze widzą te same pliki komputera). Test zapisuje zlecenie
/// `zadanie-<n>.json`, aplikacja wykonuje je w swoim procesie — tam, gdzie widać
/// pełne drzewo dostępności z cechami i akcjami niestandardowymi, których XCUITest nie
/// pokazuje — i odpowiada plikiem `wynik-<n>.txt`. Tylko konfiguracja Debug.
@MainActor
final class UITestChannel {
    private let directory: URL
    private weak var services: AppServices?
    private var nextID = 1
    private var timer: Timer?
    private var busy = false

    init(directory: URL, services: AppServices) {
        self.directory = directory
        self.services = services
    }

    func start() {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.poll()
            }
        }
    }

    private func poll() async {
        guard !busy else { return }
        let url = directory.appendingPathComponent(UITestRequest.requestFileName(id: nextID))
        guard let data = try? Data(contentsOf: url),
              let request = try? JSONDecoder().decode(UITestRequest.self, from: data)
        else {
            return
        }
        busy = true
        nextID += 1
        let result = await handle(request)
        let output = directory.appendingPathComponent(UITestRequest.resultFileName(id: request.id))
        try? Data(result.utf8).write(to: output, options: .atomic)
        busy = false
    }

    private func handle(_ request: UITestRequest) async -> String {
        switch request.kind {
        case .transcript:
            let elements = await AccessibilityTreeReader.readScreen()
            let transcript = AccessibilityTranscript(
                screen: request.screen ?? "ekran",
                settings: services?.launch.transcriptSettings ?? [],
                elements: elements,
                announcements: services?.announcer.takeTranscriptAnnouncements() ?? []
            )
            return transcript.rendered
        case .customAction:
            return AccessibilityTreeReader.performCustomAction(
                named: request.action ?? "",
                onElementLabeled: request.element ?? ""
            )
        case .diagnostics:
            return AccessibilityTreeReader.diagnostics()
        case .controls:
            let identifiers = (request.element ?? "").split(separator: ",").map { String($0) }
            return AccessibilityTreeReader.controlDiagnostics(identifiers)
        case .activate:
            return AccessibilityTreeReader.activate(identifier: request.element ?? "")
        case .rowActions:
            return AccessibilityTreeReader.rowActionDiagnostics(
                identifier: request.element ?? "",
                actionName: request.action ?? ""
            )
        case .notificationProbe:
            return await NotificationProbe.run()
        case .adjust:
            return AccessibilityTreeReader.adjust(identifier: request.element ?? "", increment: request.action != "minus")
        case .notificationPlan:
            return await notificationPlan()
        case .notificationResponse:
            return await notificationResponse(element: request.element ?? "", action: request.action ?? "")
        }
    }

    /// Krok 16b: oczekujące powiadomienia przypomnień, po jednym w linii:
    /// `<identyfikator> | <dzień i godzina czasu polskiego> | <tytuł> | <treść> | <kategoria>`,
    /// na końcu `zgoda: <stan>` i `liczba: <n>`.
    private func notificationPlan() async -> String {
        guard let services else { return "\(UITestRequest.failed) brak usług aplikacji" }
        await services.remindersReady()
        let reminders = services.reminders
        var lines: [String] = []
        if let memory = reminders.notificationScheduler as? InMemoryNotificationScheduler {
            for notification in await memory.pendingSorted {
                let local = PolishTimeZone.standard.local(notification.fireDate)
                lines.append([
                    notification.identifier, "\(local.day.iso) \(local.time.text)", notification.title,
                    notification.body, notification.categoryIdentifier,
                ].joined(separator: " | "))
            }
        } else {
            for pending in await reminders.notificationScheduler.pending() {
                lines.append(pending.identifier)
            }
        }
        lines.append("zgoda: \(reminders.authorization.rawValue)")
        lines.append("liczba: \(lines.count - 1)")
        return lines.joined(separator: "\n")
    }

    /// Krok 16b: reakcja na powiadomienie, jak `didReceive` delegata — `element`: `pierwsze`,
    /// `usuniete`, `straznik` albo identyfikator; `akcja`: `otworz` albo `stop`.
    private func notificationResponse(element: String, action: String) async -> String {
        guard let services else { return "\(UITestRequest.failed) brak usług aplikacji" }
        await services.remindersReady()
        let identifier: String
        switch element {
        case "pierwsze":
            guard let first = services.reminders.reminders.first else {
                return "\(UITestRequest.failed) brak przypomnień"
            }
            identifier = NotificationIdentifiers.reminder(first.id, number: 1)
        case "usuniete":
            identifier = NotificationIdentifiers.reminder(UUID(), number: 1)
        case "straznik":
            identifier = NotificationIdentifiers.guardian
        default:
            identifier = element
        }
        let responseAction: NotificationResponseAction = action == "stop" ? .stop : .open
        await services.handleNotificationResponse(identifier: identifier, action: responseAction)
        return "\(UITestRequest.actionPerformed) \(identifier) \(action)"
    }
}

/// Krok 16b: próba limitu oczekujących powiadomień (`docs/ios/powiadomienia.md`, 6.2) i adaptera
/// na prawdziwym centrum powiadomień — w procesie aplikacji, po zgodzie z okna systemu
/// (`RemindersScreensTests.test11`). 70 żądań z przyszłymi chwilami (prefiks spoza przypomnień),
/// odczyt oczekujących, sprzątanie; potem żądanie z planu pakietu przez adapter i odczyt jego
/// skrótu z `pending()`.
@MainActor
enum NotificationProbe {
    static func run() async -> String {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let prefix = "test.limit."
        let identifiers = (1...70).map { "\(prefix)\($0)" }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        let start = Date().addingTimeInterval(7 * 86_400)
        var failures = 0
        for (index, identifier) in identifiers.enumerated() {
            let content = UNMutableNotificationContent()
            content.title = "Próba limitu \(index + 1)"
            let request = UNNotificationRequest(
                identifier: identifier, content: content,
                trigger: UserNotificationScheduler.trigger(for: start.addingTimeInterval(Double(index) * 60))
            )
            do {
                try await center.add(request)
            } catch {
                failures += 1
            }
        }
        let pending = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(prefix) }
        let numbers = pending.compactMap { Int($0.identifier.dropFirst(prefix.count)) }.sorted()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)

        let reminderID = UUID()
        let planned = PlannedNotification(
            identifier: NotificationIdentifiers.reminder(reminderID, number: 1),
            fireDate: Date().addingTimeInterval(3 * 86_400), title: "Próba adaptera", body: "TVP 1, 19:30, rozpocznie się za 15 minut.",
            threadIdentifier: reminderID.uuidString.lowercased(), categoryIdentifier: NotificationIdentifiers.seriesCategory,
            userInfo: [NotificationIdentifiers.digestKey: "proba"]
        )
        let scheduler = UserNotificationScheduler(center: center)
        var adapter = "błąd dodania"
        do {
            try await scheduler.add(planned)
            let found = await scheduler.pending().first { $0.identifier == planned.identifier }
            adapter = found?.userInfo[NotificationIdentifiers.digestKey] ?? "brak"
        } catch {
            adapter = "błąd \(error)"
        }
        await scheduler.removePending([planned.identifier])
        return "\(UITestRequest.actionPerformed) zgoda=\(settings.authorizationStatus.rawValue) dodane=70 nieudane=\(failures) "
            + "oczekujace=\(pending.count) pierwszy=\(numbers.first ?? 0) ostatni=\(numbers.last ?? 0) adapter=\(adapter)"
    }
}
#endif
