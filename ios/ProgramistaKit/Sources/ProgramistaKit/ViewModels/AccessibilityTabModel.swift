import Foundation
import Observation

/// Sekcja stanu analizy na ekranie zakładki udogodnień: co pokazać i jaki przycisk
/// (PLAN.md, sekcja 5: „Analiza udogodnień ukrywająca puste stacje i dni → 1:1,
/// z widocznym postępem”). `nil` z `AccessibilityTabModel.analysisSection` — sekcji nie ma
/// (analiza zakończona albo jeszcze nie sprawdzona).
public struct AnalysisSection: Hashable, Sendable {
    public enum Action: Hashable, Sendable {
        /// „Przerwij analizę”.
        case cancel
        /// „Analizuj udogodnienia”.
        case start
        /// „Spróbuj ponownie” po błędzie analizy.
        case retry

        public var title: String {
            switch self {
            case .cancel: return UIText.cancelAnalysis
            case .start: return UIText.startAnalysis
            case .retry: return UIText.retry
            }
        }
    }

    /// Tekst stanu: „Analizowanie udogodnień…”, „Przerywanie analizy…”,
    /// „Przerwano analizowanie udogodnień.”, „Błąd: …” albo komunikat mostu.
    public let text: String
    /// W toku: pasek postępu (0…1; `nil` — postęp nieokreślony).
    public let isRunning: Bool
    public let progressFraction: Double?
    /// W toku: wartość paska dla VoiceOver i napis pod paskiem, np. „22 procent, krok 4 z 18”.
    public let progressValue: String?
    public let action: Action

    public init(text: String, isRunning: Bool, progressFraction: Double?, progressValue: String?, action: Action) {
        self.text = text
        self.isRunning = isRunning
        self.progressFraction = progressFraction
        self.progressValue = progressValue
        self.action = action
    }
}

/// Model ekranu zakładki „Programy TV z udogodnieniami” (krok 9) nad `TvAccessibilityModel`:
/// wejście do zakładki i ponowna analiza po zmianie danych, odświeżanie (desktop:
/// `refresh_all` liczy indeks od nowa), sekcja stanu analizy, „Spróbuj ponownie” przy
/// błędzie list i ogłoszenie wyniku po zmianie filtrów. Logika tutaj, żeby widok SwiftUI
/// był cienki, a testy na Linuksie pilnowały zachowania.
@MainActor
@Observable
public final class AccessibilityTabModel {
    public let analysis: TvAccessibilityModel

    private let context: ModelContext
    /// `dataRevision` z chwili ostatniego wczytania; `nil` — zakładka jeszcze nie wczytana.
    @ObservationIgnored private var loadedDataRevision: Int?
    private let filterAnnouncements = RequestSequence()

    public init(context: ModelContext, pollWaitMilliseconds: Int = 800) {
        self.context = context
        self.analysis = TvAccessibilityModel(context: context, pollWaitMilliseconds: pollWaitMilliseconds)
    }

    /// Listy stacji i dni (rodzaj `tv_accessibility`).
    public var browser: ScheduleBrowserModel { analysis.browser }

    /// Czy zakładka była już wczytywana.
    public var hasLoaded: Bool { loadedDataRevision != nil }

    /// Czy ogłaszać przebieg analizy i wynik list (`TvAccessibilityModel.announcesWork`):
    /// `true`, gdy zakładka jest wybrana. Krok 11: analiza startuje w tle po sprawdzeniu
    /// dostawców przy starcie aplikacji, także gdy na ekranie jest inna zakładka.
    public var announcesWork: Bool {
        get { analysis.announcesWork }
        set { analysis.announcesWork = newValue }
    }

    /// Start aplikacji (po sprawdzeniu dostawców) i pojawienie się ekranu: za pierwszym razem
    /// filtry z ustawień i gotowy indeks albo nowa analiza; później tylko po zmianie danych
    /// (nowe paczki dostawców, wyczyszczenie cache — most unieważnia wtedy indeks, a desktop
    /// liczy go od nowa).
    public func loadIfNeeded() async {
        let revision = context.dataRevision
        guard let loaded = loadedDataRevision else {
            loadedDataRevision = revision
            await analysis.load()
            return
        }
        guard loaded != revision else { return }
        loadedDataRevision = revision
        // Od razu nowe żądanie: odpowiedź analizy przerwanej przez aktualizację dostawców
        // jest odrzucana, więc nie pada mylące „Przerwano analizowanie udogodnień.”.
        await analysis.startAnalysis()
    }

    /// Przycisk „Odśwież” i pociągnięcie w dół (`force: true`), polecenia menu „Odśwież”
    /// (`false`) i „Wymuś odświeżenie” (`true`): analiza od nowa, jak `refresh_all` desktopu.
    public func refresh(force: Bool) async {
        loadedDataRevision = context.dataRevision
        await analysis.startAnalysis(forceRefresh: context.consumeForceRefresh(force), rebuild: true)
    }

    /// „Spróbuj ponownie” pod błędem listy stacji albo dni: bez gotowego indeksu
    /// (`a11y_index_not_ready`) — analiza, w innym razie ponowne wczytanie list.
    public func retryLists() async {
        if browser.needsAccessibilityAnalysis {
            await analysis.startAnalysis()
        } else {
            await browser.load()
        }
    }

    /// Pole wyboru filtra: zapis w ustawieniach i listy od nowa (`TvAccessibilityModel`),
    /// a potem ogłoszenie, ile stacji (albo dni w widoku „wg dni”) zostało — przełącznik
    /// nie mówi, co się stało z listą pod nim. Szybkie kolejne zmiany ogłaszają tylko wynik
    /// ostatniej; błąd zapisu ogłasza model analizy.
    public func setFilter(_ feature: AccessibilityFeature, enabled: Bool) async {
        let request = filterAnnouncements.begin()
        let revision = context.accessibilityFiltersRevision
        await analysis.setFilter(feature, enabled: enabled)
        guard filterAnnouncements.isCurrent(request),
              context.accessibilityFiltersRevision != revision,
              analysis.analysis == .finished,
              let text = listsResultAnnouncement
        else {
            return
        }
        context.announce(text)
    }

    /// Ogłoszenie wyniku list bieżącego widoku po zmianie filtrów.
    var listsResultAnnouncement: Announcement? {
        switch browser.viewMode {
        case .byDay:
            return Self.announcement(for: browser.days, noun: .day, emptyText: UIText.noDays)
        case .byChannel, .byCategory:
            return Self.announcement(for: browser.stations, noun: .station, emptyText: UIText.noStations)
        }
    }

    private static func announcement<Value: Sendable>(
        for state: LoadState<[Value]>, noun: CountedNoun, emptyText: String
    ) -> Announcement? {
        switch state {
        case .loaded(let list):
            return .finished(AnnouncementTexts.loaded(list.count, noun, emptyText: emptyText))
        case .empty(let message):
            return .finished(message)
        case .failed(let error, _):
            return .failed(AnnouncementTexts.error(error.message))
        case .idle, .loading, .retrying:
            return nil
        }
    }

    /// Sekcja stanu analizy albo `nil`, gdy nie ma czego pokazać.
    public var analysisSection: AnalysisSection? {
        switch analysis.analysis {
        case .running:
            let cancelling = analysis.job?.cancelRequested == true
            return AnalysisSection(
                text: cancelling ? AccessibilityTabText.cancelling : UIText.analyzing,
                isRunning: true,
                progressFraction: analysis.progressFraction,
                progressValue: analysis.progressValueText,
                action: .cancel
            )
        case .cancelled:
            return AnalysisSection(
                text: Self.message(analysis.job, fallback: AccessibilityTabText.cancelled),
                isRunning: false, progressFraction: nil, progressValue: nil, action: .start
            )
        case .failed:
            return AnalysisSection(
                text: analysis.statusText ?? AnnouncementTexts.error(UIText.unknownError),
                isRunning: false, progressFraction: nil, progressValue: nil, action: .retry
            )
        case .idle:
            // Zadanie zniknęło (np. ponowne `init` mostu) albo analiza nie ruszyła:
            // trzeba ją uruchomić. Przed pierwszą odpowiedzią mostu — nic.
            guard let job = analysis.job, job.state != .running else { return nil }
            return AnalysisSection(
                text: Self.message(job, fallback: AccessibilityTabText.notAnalyzed),
                isRunning: false, progressFraction: nil, progressValue: nil, action: .start
            )
        case .finished:
            return nil
        }
    }

    /// Przycisk sekcji analizy.
    public func perform(_ action: AnalysisSection.Action) async {
        switch action {
        case .cancel:
            await analysis.cancelAnalysis()
        case .start, .retry:
            await analysis.startAnalysis()
        }
    }

    /// Zmienia się przy każdej zmianie stanu ekranu, po której trzeba sprawdzić fokus
    /// VoiceOver (`listFocus`): widok, listy i faza analizy.
    public var settleToken: String {
        "\(browser.viewMode.rawValue)|\(browser.stations.phase)|\(browser.days.phase)|\(analysis.analysis)|\(browser.showsPastDays)"
    }

    /// Listy bieżącego widoku nie są w trakcie wczytywania ani analizy.
    public var isSettled: Bool {
        guard !analysis.isAnalyzing else { return false }
        switch browser.viewMode {
        case .byDay: return !browser.days.isLoading
        case .byChannel, .byCategory: return !browser.stations.isLoading
        }
    }

    private static func message(_ job: A11yJobStatus?, fallback: String) -> String {
        VoiceOverLabels.cleaned(job?.message) ?? fallback
    }
}
