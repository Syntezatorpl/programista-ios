import Foundation
import Observation

/// Zakładka „Programy TV z udogodnieniami”: filtry AD/JM/N z zapisem, analiza
/// udogodnień jako zadanie w tle z postępem i anulowaniem, a listy przez
/// `browser` (rodzaj `tv_accessibility`).
@MainActor
@Observable
public final class TvAccessibilityModel {
    public enum AnalysisPhase: Hashable, Sendable {
        case idle
        case running
        case finished
        case cancelled
        case failed
    }

    public let browser: ScheduleBrowserModel
    public private(set) var filters = AccessibilityFilters()
    public private(set) var job: A11yJobStatus?
    public private(set) var analysis: AnalysisPhase = .idle
    public private(set) var analysisError: BridgeError?
    /// Czy ogłaszać przebieg analizy i wynik list (start, postęp, koniec, przerwanie, błąd).
    /// Krok 11: analiza rusza w tle zaraz po starcie aplikacji (jak na desktopie), także gdy
    /// użytkownik jest w innej zakładce — wtedy bez ogłoszeń, żeby VoiceOver nie mówił
    /// o udogodnieniach na ekranie Telewizji. Zakładka na ekranie włącza ogłoszenia.
    @ObservationIgnored public var announcesWork = true

    /// Ile milisekund most czeka w jednym `a11y_index_status` (zalecane 500–1000).
    public let pollWaitMilliseconds: Int

    private let context: ModelContext
    private let analysisRequests = RequestSequence()
    private let filterRequests = RequestSequence()
    private var lastAnnouncedPercent: Int?

    public init(context: ModelContext, pollWaitMilliseconds: Int = 800) {
        self.context = context
        self.pollWaitMilliseconds = pollWaitMilliseconds
        self.browser = ScheduleBrowserModel(kind: .tvAccessibility, context: context)
    }

    public var isAnalyzing: Bool { analysis == .running }

    /// Postęp 0…1 dla paska postępu (brak, gdy nie ma zadania).
    public var progressFraction: Double? {
        guard let percent = job?.percent else { return nil }
        return Double(max(0, min(100, percent))) / 100
    }

    /// Wartość paska postępu dla VoiceOver: „22 procent, krok 4 z 18”.
    public var progressValueText: String? {
        job.map(VoiceOverLabels.analysisProgressValue)
    }

    /// Tekst stanu analizy (komunikat mostu).
    public var statusText: String? {
        if let analysisError {
            return AnnouncementTexts.error(analysisError.message)
        }
        return job?.message
    }

    /// Pola wyboru „Audiodeskrypcja”, „Język migowy”, „Napisy”.
    public func isFilterEnabled(_ feature: AccessibilityFeature) -> Bool {
        filters.isEnabled(feature)
    }

    /// Wejście do zakładki: filtry z ustawień, potem gotowy indeks albo nowa analiza
    /// (desktop liczy indeks przy każdym wczytaniu list zakładki).
    public func load() async {
        do {
            filters = try await context.backend.settings().tvAccessibilityFilters
        } catch {
            // Bez ustawień zostają domyślne filtry; listy i tak pokażą filtry mostu.
        }
        let status: A11yJobStatus
        do {
            status = try await context.backend.a11yIndexStatus(jobId: nil, waitMilliseconds: 0)
        } catch {
            await startAnalysis()
            return
        }
        job = status
        if status.ready {
            analysis = .finished
            await browser.load(announce: announcesWork)
        } else if status.state == .running, let jobId = status.jobId {
            analysis = .running
            await poll(jobId: jobId, request: analysisRequests.begin())
        } else {
            await startAnalysis()
        }
    }

    /// Uruchamia analizę (`a11y_index_start`) i odpytuje postęp do końca.
    /// „Wymuś odświeżenie” zakładki to `forceRefresh: true`.
    public func startAnalysis(forceRefresh: Bool = false, rebuild: Bool = false) async {
        let request = analysisRequests.begin()
        analysis = .running
        analysisError = nil
        lastAnnouncedPercent = nil
        // Start z opóźnieniem (na ciepłym cache analiza trwa około sekundy).
        let announceTask = context.scheduleStartAnnouncement(AnnouncementTexts.analyzing) { [weak self] in
            guard let self else { return false }
            return self.announcesWork && self.analysis == .running && self.analysisRequests.isCurrent(request)
        }
        defer { announceTask.cancel() }
        do {
            let status = try await context.backend.a11yIndexStart(forceRefresh: forceRefresh, rebuild: rebuild)
            guard analysisRequests.isCurrent(request) else { return }
            job = status
            if status.state == .running, let jobId = status.jobId {
                await poll(jobId: jobId, request: request)
            } else {
                await finish(status, request: request)
            }
        } catch {
            guard analysisRequests.isCurrent(request) else { return }
            fail(BridgeError.wrapping(error))
        }
    }

    /// Przycisk przerwania: ustawia flagę w moście; stan zmieni się na `cancelled`
    /// w kolejnym odpytaniu.
    public func cancelAnalysis() async {
        guard let jobId = job?.jobId, analysis == .running else { return }
        do {
            let status = try await context.backend.a11yIndexCancel(jobId: jobId)
            if analysis == .running {
                job = status
            }
        } catch {
            context.announce(.failed(AnnouncementTexts.error(BridgeError.wrapping(error).message)))
        }
    }

    /// Zmiana pola wyboru filtra: zapis w ustawieniach, potem listy od nowa (bez nowej
    /// analizy). Przy błędzie zapisu pole wraca do poprzedniej wartości.
    public func setFilter(_ feature: AccessibilityFeature, enabled: Bool) async {
        let previous = filters
        let updated = filters.setting(feature, to: enabled)
        filters = updated
        let request = filterRequests.begin()
        do {
            let settings = try await context.backend.updateSettings(.accessibilityFilters(updated))
            guard filterRequests.isCurrent(request) else { return }
            filters = settings.tvAccessibilityFilters
            context.accessibilityFiltersDidChange()
            if analysis == .finished {
                await browser.load(announce: false)
            }
        } catch {
            guard filterRequests.isCurrent(request) else { return }
            filters = previous
            context.announce(.failed(UIText.filtersSaveFailed))
        }
    }

    private func poll(jobId: String, request: Int) async {
        var current = jobId
        while analysisRequests.isCurrent(request), !Task.isCancelled {
            let status: A11yJobStatus
            do {
                status = try await context.backend.a11yIndexStatus(jobId: current, waitMilliseconds: pollWaitMilliseconds)
            } catch {
                guard analysisRequests.isCurrent(request) else { return }
                fail(BridgeError.wrapping(error))
                return
            }
            guard analysisRequests.isCurrent(request) else { return }
            job = status
            if let jobId = status.jobId {
                current = jobId
            }
            if status.state == .running {
                announceMilestone(status)
                continue
            }
            await finish(status, request: request)
            return
        }
    }

    private func announceMilestone(_ status: A11yJobStatus) {
        guard let percent = status.percent else { return }
        if let milestone = AnnouncementPolicy.analysisMilestone(previousPercent: lastAnnouncedPercent, currentPercent: percent) {
            lastAnnouncedPercent = milestone
            say(.progress(AnnouncementTexts.analysisProgress(percent: milestone)))
        }
    }

    private func finish(_ status: A11yJobStatus, request: Int) async {
        switch status.state {
        case .done:
            analysis = .finished
            filters = AccessibilityFilters(ad: status.filters.ad, jm: status.filters.jm, n: status.filters.n)
            await browser.load(announce: false)
            guard analysisRequests.isCurrent(request) else { return }
            if let error = browser.stations.error {
                say(.failed(AnnouncementTexts.error(error.message)))
            } else {
                say(.finished(AnnouncementTexts.analysisFinished(
                    stations: browser.stations.value?.count ?? 0,
                    days: browser.days.value?.count ?? 0
                )))
            }
        case .cancelled:
            analysis = .cancelled
            say(.finished(status.message))
        case .failed:
            fail(status.error?.bridgeError ?? BridgeError(code: .internalError, message: status.message))
        default:
            // `none`: zadanie zniknęło (np. ponowne `init`) — trzeba zacząć od nowa.
            analysis = .idle
        }
    }

    private func fail(_ error: BridgeError) {
        analysis = .failed
        analysisError = error
        say(.failed(AnnouncementTexts.error(error.message)))
    }

    /// Ogłoszenie przebiegu analizy — tylko gdy zakładka jest na ekranie (`announcesWork`).
    private func say(_ announcement: Announcement) {
        guard announcesWork else { return }
        context.announce(announcement)
    }
}
