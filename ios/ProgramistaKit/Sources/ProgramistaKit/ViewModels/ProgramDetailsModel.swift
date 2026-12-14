import Foundation
import Observation

/// Szczegóły programu: najpierw skrót, potem pełny opis z sieci (PLAN.md, sekcja 5).
@MainActor
@Observable
public final class ProgramDetailsModel {
    public enum Source: Hashable, Sendable {
        case schedule(kind: ScheduleKind, item: ScheduleItem)
        case category(item: ScheduleItem)
        case search(item: ScheduleItem)
        /// Archiwum nie ma metody szczegółów: opis jest w pozycji (`details_text`).
        case archive(item: ScheduleItem)
        case nowTv(item: NowTvItem)
    }

    public let source: Source
    /// Tekst panelu szczegółów.
    public private(set) var text: String
    public private(set) var state: LoadState<String>
    /// Tytuł programu.
    public let titleText: String
    public let stationName: String
    /// „od 19:30 do 20:05” albo pusty tekst.
    public let timeRangeText: String
    /// Etykieta dnia (brak w „Teraz w TV”).
    public let dayText: String?
    /// „audiodeskrypcja, napisy” albo brak.
    public let featuresText: String?
    /// Rodzaj programu albo brak.
    public let subtitleText: String?

    private let context: ModelContext
    private let requests = RequestSequence()

    public init(source: Source, context: ModelContext) {
        self.source = source
        self.context = context
        let today = context.today()
        switch source {
        case .schedule(_, let item), .category(let item), .search(let item), .archive(let item):
            let isArchive: Bool
            if case .archive = source { isArchive = true } else { isArchive = false }
            titleText = VoiceOverLabels.displayTitle(isArchive ? (VoiceOverLabels.cleaned(item.displayTitle) ?? item.title) : item.title)
            stationName = item.source.name
            timeRangeText = VoiceOverLabels.timeRange(start: item.start, end: item.end)
            dayText = DayLabels.label(for: item.day, today: today)
            featuresText = item.accessibility.isEmpty ? nil : VoiceOverLabels.featureList(item.accessibility)
            subtitleText = isArchive ? nil : VoiceOverLabels.cleaned(item.subtitle)
            if isArchive {
                let details = VoiceOverLabels.cleaned(item.detailsText) == nil ? UIText.noDetails : (item.detailsText ?? "")
                text = details
                state = .loaded(details)
            } else {
                text = VoiceOverLabels.cleaned(item.detailsSummary) == nil ? UIText.loadingDetails : (item.detailsSummary ?? "")
                state = .idle
            }
        case .nowTv(let item):
            titleText = VoiceOverLabels.displayTitle(item.title)
            stationName = item.source.name
            timeRangeText = VoiceOverLabels.timeRange(start: item.start, end: item.end)
            dayText = nil
            featuresText = nil
            subtitleText = VoiceOverLabels.cleaned(item.subtitle)
            if item.detailsRef == nil {
                text = item.summary
                state = .loaded(item.summary)
            } else {
                text = UIText.nowTvDetailsLoading(summary: item.summary)
                state = .idle
            }
        }
    }

    /// Nagłówek ekranu szczegółów jako jeden element: tytuł, stacja, dzień, czas, rodzaj, udogodnienia.
    public var headerAccessibilityLabel: String {
        var parts = [titleText, stationName]
        if let dayText { parts.append(dayText) }
        if !timeRangeText.isEmpty { parts.append(timeRangeText) }
        if let subtitleText, subtitleText.lowercased() != titleText.lowercased() { parts.append(subtitleText) }
        if let featuresText { parts.append(featuresText) }
        return parts.joined(separator: ", ")
    }

    /// Czy ekran pobiera pełny opis (archiwum i „Teraz w TV” bez odnośnika — nie).
    public var needsLoading: Bool {
        switch source {
        case .archive: return false
        case .nowTv(let item): return item.detailsRef != nil
        default: return true
        }
    }

    /// Pobranie pełnego opisu przy pierwszym pojawieniu się ekranu.
    public func loadIfNeeded() async {
        guard needsLoading, state.phase == .idle else { return }
        await load()
    }

    public func load(forceRefresh: Bool = false) async {
        guard needsLoading else { return }
        let request = requests.begin()
        state = state.startingLoad()
        let backend = context.backend
        let source = self.source
        let outcome = await context.run(requests, request, startAnnouncement: AnnouncementTexts.loadingDetails) {
            try await Self.fetch(source, backend: backend, forceRefresh: forceRefresh)
        }
        switch outcome {
        case .superseded(let cancelled):
            if cancelled { state = state.cancellingLoad() }
            return
        case .success(let fetched, let startAnnounced):
            text = resolvedText(fetched)
            state = .loaded(text)
            if startAnnounced {
                context.announce(.finished(AnnouncementTexts.detailsLoaded))
            }
        case .failure(let error, _):
            text = failureText(error.message)
            state = .failed(error, previous: nil)
            context.announce(.failed(AnnouncementTexts.error(error.message)))
        }
    }

    private var summary: String? {
        switch source {
        case .schedule(_, let item), .category(let item), .search(let item), .archive(let item):
            return VoiceOverLabels.cleaned(item.detailsSummary) == nil ? nil : item.detailsSummary
        case .nowTv(let item):
            return item.summary
        }
    }

    private func resolvedText(_ fetched: String) -> String {
        if VoiceOverLabels.cleaned(fetched) != nil {
            return fetched
        }
        // Pusty opis: zostaje skrót albo tytuł (kontrakt, `get_details`).
        switch source {
        case .search:
            return summary ?? UIText.noDetails
        default:
            return summary ?? titleText
        }
    }

    private func failureText(_ message: String) -> String {
        if case .nowTv(let item) = source {
            return UIText.nowTvDetailsError(summary: item.summary, message: message)
        }
        if let summary {
            return "\(summary)\n\n\(UIText.errorDetails(message))"
        }
        return UIText.errorDetails(message)
    }

    nonisolated static func fetch(_ source: Source, backend: any Backend, forceRefresh: Bool) async throws -> String {
        switch source {
        case .schedule(let kind, let item):
            return try await backend.details(kind: kind, item: item, forceRefresh: forceRefresh).text
        case .category(let item):
            return try await backend.categoryDetails(item: item, forceRefresh: forceRefresh).text
        case .search(let item):
            return try await backend.searchDetails(item: item).text
        case .archive(let item):
            return item.detailsText ?? ""
        case .nowTv(let item):
            return try await backend.nowTvDetails(item: item, forceRefresh: forceRefresh).text
        }
    }
}
