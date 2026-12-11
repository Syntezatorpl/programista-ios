import BackgroundTasks
import Foundation
import ProgramistaKit

/// Krok 16b: sprawdzanie ramówki przypomnień w tle (decyzja właściciela 13, 2026-12-10:
/// „Tak”; `docs/ios/powiadomienia.md`, 6.6). Co sprawdzić, ile i kiedy następnym razem —
/// pakiet (`BackgroundRefreshPlanner`, `RemindersService.performBackgroundRefresh`); tu tylko
/// system:
/// - `BackgroundRefreshTaskScheduler` — zgłaszanie i anulowanie żądania `BGAppRefreshTaskRequest`
///   z identyfikatorem z `Info.plist` (`BGTaskSchedulerPermittedIdentifiers`, tryb tła `fetch`);
/// - `BackgroundRefreshTask.register` — obsługa zadania, rejestrowana przed końcem uruchamiania
///   aplikacji (`ProgramistaAppDelegate`, wymóg Apple).
///
/// iOS nie gwarantuje, kiedy i czy zadanie się uruchomi (`earliestBeginDate` to tylko „nie
/// wcześniej niż”; „Odświeżanie w tle” w Ustawieniach i tryb niskiego zużycia energii je
/// wyłączają). Dlatego sprawdzanie przy otwartej aplikacji i powiadomienie „strażnik” zostają.
/// Na symulatorze `submit` kończy się błędem „niedostępne” — usługa go pomija.
struct BackgroundRefreshTaskScheduler: BackgroundRefreshScheduling {
    /// `submit(_:)` — według strony Apple (2026-12-10) oznaczone jako przestarzałe na rzecz
    /// `submitTaskRequest(_:completionHandler:)`, ale dostępne od iOS 13 i działające; nowa
    /// metoda wymagałaby sprawdzania wersji systemu (aplikacja wspiera iOS 17).
    func submit(_ request: BackgroundRefreshRequest) async throws {
        let task = BGAppRefreshTaskRequest(identifier: request.identifier)
        task.earliestBeginDate = request.earliestBeginDate
        try BGTaskScheduler.shared.submit(task)
    }

    func cancel(identifier: String) async {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
    }
}

enum BackgroundRefreshTask {
    /// Rejestracja obsługi zadania — raz, przed końcem uruchamiania aplikacji.
    @MainActor
    static func register() {
        let registered = BGTaskScheduler.shared.register(
            forTaskWithIdentifier: BackgroundRefreshIdentifiers.task, using: nil
        ) { task in
            handle(task)
        }
        if !registered {
            print("PROGRAMISTA-TLO rejestracja zadania \(BackgroundRefreshIdentifiers.task) nie powiodła się")
        }
    }

    /// Obsługa uruchomienia w tle. System woła ją na własnej kolejce. Praca idzie na głównym
    /// wątku (usługa przypomnień jest `@MainActor`), most startuje sam przy pierwszym zapytaniu
    /// (`PythonBackend` czeka na start osadzonego Pythona). `expirationHandler` (koniec czasu od
    /// systemu) anuluje zadanie Swift — usługa nie zaczyna wtedy nowych zapytań, zapisuje stan
    /// „przerwane” i zgłasza następne żądanie — i od razu kończy zadanie w systemie.
    private static func handle(_ task: BGTask) {
        let completion = CompletionOnce(task: task)
        let work = Task { @MainActor in
            let services = AppServices.shared
            await services.remindersReady()
            let result = await services.reminders.performBackgroundRefresh()
            completion.complete(success: !result.interrupted)
        }
        task.expirationHandler = {
            work.cancel()
            completion.complete(success: false)
        }
    }
}

/// `setTaskCompleted` dokładnie raz — z obsługi albo z `expirationHandler`, zależnie od tego,
/// co będzie pierwsze.
private final class CompletionOnce: @unchecked Sendable {
    private let lock = NSLock()
    private let task: BGTask
    private var done = false

    init(task: BGTask) {
        self.task = task
    }

    func complete(success: Bool) {
        lock.lock()
        let first = !done
        done = true
        lock.unlock()
        if first {
            task.setTaskCompleted(success: success)
        }
    }
}
