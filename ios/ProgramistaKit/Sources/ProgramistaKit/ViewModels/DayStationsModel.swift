import Foundation
import Observation

/// Stacje w danym dniu (widok „wg dni”: rozwinięcie dnia, `sources_for_day`).
@MainActor
@Observable
public final class DayStationsModel {
    public let kind: ScheduleKind
    public let day: CalendarDay
    public private(set) var stations: LoadState<[Station]> = .idle
    public private(set) var today: CalendarDay
    public var stationFilter = ""
    public var selectedStationID: StationID?

    private let context: ModelContext
    private let requests = RequestSequence()

    public init(kind: ScheduleKind, day: CalendarDay, context: ModelContext) {
        self.kind = kind
        self.day = day
        self.context = context
        self.today = context.today()
    }

    /// „Dziś, wtorek, 8 grudnia”.
    public var title: String { DayLabels.label(for: day, today: today) }

    public var supportsFavorites: Bool { kind.favoriteKind != nil }

    public var stationRows: [StationRow] {
        let all = stations.value ?? []
        let filtered = kind.favoriteKind != nil ? StationFilter.apply(stationFilter, to: all) : all
        return filtered.map { StationRow(station: $0, supportsFavorites: supportsFavorites) }
    }

    /// Fokus VoiceOver: wybrana stacja albo pierwsza (identyfikator jak `ScheduleBrowserModel.focusID(_:)`).
    public var preferredFocusRowID: String? {
        let rows = stationRows
        if let selectedStationID, rows.contains(where: { $0.id == selectedStationID }) {
            return ScheduleBrowserModel.focusID(selectedStationID)
        }
        return rows.first.map { ScheduleBrowserModel.focusID($0.id) }
    }

    public var rowFocusIDs: [String] {
        stationRows.map { ScheduleBrowserModel.focusID($0.id) }
    }

    /// Pierwsze wczytanie przy pojawieniu się ekranu (powrót na ekran nie wczytuje ponownie).
    public func loadIfNeeded() async {
        guard stations.phase == .idle else { return }
        await load()
    }

    public func load(forceRefresh: Bool = false) async {
        let backend = context.backend
        let kind = self.kind
        let day = self.day
        let force = context.consumeForceRefresh(forceRefresh)
        // Dzień miniony (z listy po „Pokaż wcześniejsze dni”) — stacje, których dostawca go ma.
        let pastDays = day < today
        guard let result = await context.load(
            \.stations, of: self, requests: requests, startAnnouncement: AnnouncementTexts.loadingStations, {
                try await backend.sourcesForDay(kind: kind, day: day, forceRefresh: force, pastDays: pastDays)
            }
        ) else {
            return
        }
        today = result.today
        apply(result.sources)
        context.announce(.finished(AnnouncementTexts.loaded(result.sources.count, .station, emptyText: UIText.noStations)))
    }

    public func toggleFavorite(_ station: Station) async {
        guard supportsFavorites else { return }
        guard let change = await FavoriteActions.toggle(station, kind: kind, context: context) else { return }
        apply((stations.value ?? []).markingFavorite(station.id, change.isFavorite))
    }

    public func makeProgramList(station: Station) -> ProgramListModel {
        ProgramListModel(source: .schedule(kind: kind, station: station, day: day), context: context)
    }

    private func apply(_ list: [Station]) {
        stations = list.isEmpty ? .empty(message: UIText.noStations) : .loaded(list)
        if let selectedStationID, !list.contains(where: { $0.id == selectedStationID }) {
            self.selectedStationID = nil
        }
    }
}
