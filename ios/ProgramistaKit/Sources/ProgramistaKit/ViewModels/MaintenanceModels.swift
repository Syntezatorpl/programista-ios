import Foundation
import Observation

/// Wiersz stanu paczki dostawców.
public struct ProviderRow: Identifiable, Hashable, Sendable {
    public let status: ProviderKindStatus
    /// „Telewizja: paczka 0.1.46, 1 dostawca”.
    public let accessibilityLabel: String

    public var id: ContentKind { status.kind }

    public init(status: ProviderKindStatus) {
        self.status = status
        self.accessibilityLabel = VoiceOverLabels.providerKindRow(status)
    }
}

/// Wiersz paczki zaktualizowanej przez ostatnią aktualizację dostawców.
public struct ProviderUpdateRow: Identifiable, Hashable, Sendable {
    public let kind: ContentKind
    /// „Telewizja: wersja 0.1.46”.
    public let accessibilityLabel: String

    public var id: ContentKind { kind }

    public init(update: ProviderUpdate) {
        self.kind = update.kind
        self.accessibilityLabel = DataMenuText.updatedRow(update)
    }
}

/// Wiersz błędu ładowania paczki (`load_errors` wyniku `update_providers`).
public struct ProviderLoadErrorRow: Identifiable, Hashable, Sendable {
    public let kind: ContentKind
    /// „Radio: <komunikat>”.
    public let accessibilityLabel: String

    public var id: ContentKind { kind }

    public init(kind: ContentKind, message: String) {
        self.kind = kind
        self.accessibilityLabel = DataMenuText.loadErrorRow(kind: kind, message: message)
    }

    /// Wiersze w kolejności rodzajów paczek (Telewizja, udogodnienia, Radio, archiwum),
    /// nieznane rodzaje na końcu, alfabetycznie.
    public static func makeRows(_ errors: [String: String]) -> [ProviderLoadErrorRow] {
        let order = [ContentKind.tv, .tvAccessibility, .radio, .archive].map(\.rawValue)
        let keys = errors.keys.sorted { first, second in
            let firstIndex = order.firstIndex(of: first) ?? order.count
            let secondIndex = order.firstIndex(of: second) ?? order.count
            return firstIndex == secondIndex ? first < second : firstIndex < secondIndex
        }
        return keys.map { ProviderLoadErrorRow(kind: ContentKind(rawValue: $0), message: errors[$0] ?? "") }
    }
}

/// Wiersz wyboru pliku logu w formularzu zgłoszenia.
public struct LogFileRow: Identifiable, Hashable, Sendable {
    public let file: LogFileInfo
    /// „Dziś, wtorek, 8 grudnia, 12:00”.
    public let label: String

    public var id: String { file.path }

    public init(file: LogFileInfo, today: CalendarDay) {
        self.file = file
        self.label = FeedbackText.logFileLabel(name: file.name, today: today)
    }
}

/// Menu Dane i ekran „O programie”: aktualizacja dostawców, stan paczek, czyszczenie
/// cache, pliki logów (`MainFrame` desktopu).
@MainActor
@Observable
public final class MaintenanceModel {
    public private(set) var providers: LoadState<ProvidersStatus> = .idle
    public private(set) var isUpdatingProviders = false
    /// Pasek stanu: „Aktualizowanie dostawców…”, komunikat mostu albo błąd.
    public private(set) var providersMessage: String?
    public private(set) var isClearingCache = false
    public private(set) var cacheMessage: String?
    /// Wynik ostatniej udanej aktualizacji (ręcznej albo przy starcie) — ekran
    /// „Aktualizuj dostawców” pokazuje z niego, co się zmieniło (krok 10).
    public private(set) var lastUpdate: UpdateProvidersResult?
    /// Błąd ostatniej aktualizacji; czyszczony na początku następnej (krok 10).
    public private(set) var updateError: BridgeError?

    private let context: ModelContext
    private let statusRequests = RequestSequence()
    private let updateRequests = RequestSequence()
    private let cacheRequests = RequestSequence()
    /// Czy wynik trwającej aktualizacji ogłosić jak wynik polecenia ręcznego. Ręczne
    /// „Aktualizuj dostawców” w czasie sprawdzania przy starcie nie uruchamia drugiej
    /// aktualizacji, tylko dołącza do trwającej i dostaje jej wynik (krok 10).
    @ObservationIgnored private var announcesRunningUpdate = false

    public init(context: ModelContext) {
        self.context = context
    }

    public var providerRows: [ProviderRow] {
        (providers.value?.kinds ?? []).map(ProviderRow.init)
    }

    /// Paczki zaktualizowane przez ostatnią aktualizację: „Telewizja: wersja 0.1.46”.
    public var updateRows: [ProviderUpdateRow] {
        (lastUpdate?.updated ?? []).map(ProviderUpdateRow.init)
    }

    /// Błędy ładowania paczek z ostatniej aktualizacji.
    public var loadErrorRows: [ProviderLoadErrorRow] {
        ProviderLoadErrorRow.makeRows(lastUpdate?.loadErrors ?? [:])
    }

    /// Stan paczek przy pierwszym pojawieniu się ekranu (bez sieci).
    public func loadProvidersStatusIfNeeded() async {
        guard providers.phase == .idle else { return }
        await loadProvidersStatus()
    }

    public func loadProvidersStatus() async {
        let request = statusRequests.begin()
        providers = providers.startingLoad()
        let backend = context.backend
        let outcome = await context.run(statusRequests, request, startAnnouncement: nil) {
            try await backend.providersStatus()
        }
        switch outcome {
        case .superseded:
            return
        case .failure(let error, _):
            providers = providers.failing(with: error)
        case .success(let status, _):
            providers = .loaded(status)
        }
    }

    /// „Aktualizuj dostawców” (Ctrl+U) albo sprawdzenie przy starcie (`automatic`).
    /// Wykonuje się pojedynczo. Po zainstalowaniu nowych paczek zakładki wczytują listy od
    /// nowa, a zakładka udogodnień liczy indeks od nowa (most unieważnia je tylko wtedy —
    /// kontrakt w wersji 4, krok 11). „Dostawcy są aktualni.” niczego nie przeładowuje:
    /// dane się nie zmieniły, a druga analiza udogodnień po każdym starcie ogłaszałaby
    /// drugi raz to samo. Sprawdzenie automatyczne ogłasza tylko faktyczną zmianę paczek.
    public func updateProviders(automatic: Bool = false) async {
        guard !isUpdatingProviders else {
            if !automatic {
                announcesRunningUpdate = true
            }
            return
        }
        isUpdatingProviders = true
        announcesRunningUpdate = !automatic
        updateError = nil
        defer { isUpdatingProviders = false }
        let startText = automatic ? AnnouncementTexts.checkingProviders : AnnouncementTexts.updatingProviders
        providersMessage = startText
        let request = updateRequests.begin()
        let backend = context.backend
        let outcome = await context.run(
            updateRequests, request, startAnnouncement: automatic ? nil : startText
        ) {
            try await backend.updateProviders(forceCheck: true)
        }
        switch outcome {
        case .superseded:
            return
        case .failure(let error, _):
            let text = UIText.providersUpdateError(error.message)
            providersMessage = text
            updateError = error
            if announcesRunningUpdate {
                context.announce(.failed(text))
            }
        case .success(let result, _):
            providers = .loaded(result.status)
            providersMessage = result.message
            lastUpdate = result
            if result.changed {
                context.dataDidChange(cacheCleared: false)
            }
            if announcesRunningUpdate || result.changed {
                context.announce(.finished(result.message))
            }
        }
    }

    /// „Wyczyść cache”. Kolejne wczytania zakładek idą z wymuszeniem (desktop przeładowuje
    /// bieżącą zakładkę z `force=True`).
    public func clearCache() async {
        guard !isClearingCache else { return }
        isClearingCache = true
        defer { isClearingCache = false }
        let request = cacheRequests.begin()
        let backend = context.backend
        let outcome = await context.run(cacheRequests, request, startAnnouncement: nil) {
            try await backend.clearCache()
        }
        switch outcome {
        case .superseded:
            return
        case .failure(let error, _):
            cacheMessage = AnnouncementTexts.error(error.message)
            context.announce(.failed(AnnouncementTexts.error(error.message)))
        case .success(let result, _):
            cacheMessage = result.message
            context.dataDidChange(cacheCleared: true)
            context.announce(.finished(result.message))
        }
    }
}

/// Formularz „Zgłoś błąd lub sugestię” (`FeedbackDialog`): kategoria, tytuł, opis, e-mail,
/// „Dołącz log”. Zgłoszenie przygotowuje most; wysyłka przez arkusz udostępniania — krok 10.
@MainActor
@Observable
public final class FeedbackFormModel {
    public enum Field: Hashable, Sendable {
        case title
        case description
    }

    /// „Błąd”, „Sugestia”.
    public nonisolated static let kinds: [FeedbackKind] = [.bug, .suggestion]

    public var kind: FeedbackKind = .bug
    public var title = ""
    public var descriptionText = ""
    public var email = ""
    public var includeLog = true
    /// Plik z `log_path.files`; brak — log bieżącego uruchomienia.
    public var logFile: String?
    /// „Tytuł jest wymagany.” albo „Opis jest wymagany.”.
    public private(set) var validationMessage: String?
    /// Pole, na które trzeba przenieść fokus po błędzie walidacji.
    public private(set) var invalidField: Field?
    public private(set) var state: LoadState<PreparedFeedback> = .idle
    /// Pliki logów do wyboru (`log_path.files`, od najnowszego) — odpowiednik pola
    /// „Plik logu” z przyciskiem „Wybierz…” desktopu (krok 10).
    public private(set) var logFiles: [LogFileInfo] = []

    private let context: ModelContext
    private let requests = RequestSequence()
    private var logFilesLoaded = false

    public init(context: ModelContext) {
        self.context = context
    }

    public var isPreparing: Bool { state.isLoading }

    /// Wiersze wyboru pliku logu: „Dziś, wtorek, 8 grudnia, 12:00” (krok 10).
    public var logFileRows: [LogFileRow] {
        let today = context.today()
        return logFiles.map { LogFileRow(file: $0, today: today) }
    }

    /// Wybrany plik logu (ścieżka); bez wyboru — log bieżącego uruchomienia (pierwszy).
    public var selectedLogPath: String? {
        if let logFile, logFiles.contains(where: { $0.path == logFile }) {
            return logFile
        }
        return logFiles.first?.path
    }

    /// Wczytuje listę plików logów raz, po cichu: bez niej formularz działa
    /// z logiem bieżącego uruchomienia (krok 10).
    public func loadLogFilesIfNeeded() async {
        guard !logFilesLoaded else { return }
        logFilesLoaded = true
        if let files = try? await context.backend.logPath() {
            logFiles = files.files
        }
    }

    /// Arkusz udostępniania został zamknięty; `completed` — użytkownik wybrał aplikację
    /// i ukończył udostępnianie (desktop po wysłaniu: „Wysłano zgłoszenie.”).
    public func shareFinished(completed: Bool) {
        if completed {
            context.announce(.finished(FeedbackText.shared))
        }
    }

    /// Nie udało się pokazać arkusza udostępniania (brak okna).
    public func shareUnavailable() {
        context.announce(.failed(FeedbackText.shareUnavailable))
    }

    /// Walidacja jak na desktopie: najpierw tytuł, potem opis (po obcięciu białych znaków).
    @discardableResult
    public func validate() -> Bool {
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            validationMessage = UIText.titleRequired
            invalidField = .title
            return false
        }
        if descriptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            validationMessage = UIText.descriptionRequired
            invalidField = .description
            return false
        }
        validationMessage = nil
        invalidField = nil
        return true
    }

    /// Argumenty `feedback_prepare` z pól formularza.
    public var request: FeedbackRequest {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        return FeedbackRequest(
            kind: kind,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            description: descriptionText.trimmingCharacters(in: .whitespacesAndNewlines),
            email: trimmedEmail.isEmpty ? nil : trimmedEmail,
            includeLog: includeLog,
            logFile: includeLog ? logFile : nil
        )
    }

    /// Przycisk „Wyślij”: walidacja, potem przygotowanie treści i plików do udostępnienia.
    public func prepare() async -> PreparedFeedback? {
        guard validate() else {
            if let validationMessage {
                context.announce(.failed(validationMessage))
            }
            return nil
        }
        let request = requests.begin()
        state = state.startingLoad()
        let backend = context.backend
        let arguments = self.request
        let outcome = await context.run(requests, request, startAnnouncement: AnnouncementTexts.preparingFeedback) {
            try await backend.feedbackPrepare(arguments)
        }
        switch outcome {
        case .superseded:
            return nil
        case .failure(let error, _):
            if error.code == .invalidInput {
                validationMessage = error.message
                invalidField = error.message == UIText.descriptionRequired ? .description : .title
                state = .idle
                context.announce(.failed(error.message))
            } else {
                state = .failed(error, previous: nil)
                context.announce(.failed(AnnouncementTexts.error(error.message)))
            }
            return nil
        case .success(let prepared, _):
            state = .loaded(prepared)
            context.announce(.finished(AnnouncementTexts.feedbackReady))
            return prepared
        }
    }
}
