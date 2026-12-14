import Foundation
import Observation

/// Wiersz roku archiwum.
public struct ArchiveYearRow: Identifiable, Hashable, Sendable {
    public let year: Int
    public let accessibilityLabel: String

    public var id: Int { year }
}

/// Wiersz miesiąca archiwum.
public struct ArchiveMonthRow: Identifiable, Hashable, Sendable {
    public let key: ArchiveModel.MonthKey
    /// „Marzec”.
    public let accessibilityLabel: String
    /// Tytuł ekranu dni: „Marzec 1995”.
    public let title: String

    public var id: ArchiveModel.MonthKey { key }
}

/// Programy archiwalne (`ArchiveTab`): rok → miesiąc → dzień → stacja → programy,
/// z doładowywaniem kolejnych poziomów i pamięcią już wczytanych.
@MainActor
@Observable
public final class ArchiveModel {
    public struct MonthKey: Hashable, Sendable {
        public let year: Int
        public let month: Int

        public init(year: Int, month: Int) {
            self.year = year
            self.month = month
        }
    }

    public private(set) var years: LoadState<ArchiveYears> = .idle
    public private(set) var monthDays: [MonthKey: LoadState<[CalendarDay]>] = [:]
    public private(set) var dayStations: [CalendarDay: LoadState<[Station]>] = [:]
    public private(set) var today: CalendarDay

    private let context: ModelContext
    private let yearRequests = RequestSequence()
    @ObservationIgnored private var monthRequests: [MonthKey: RequestSequence] = [:]
    @ObservationIgnored private var dayRequests: [CalendarDay: RequestSequence] = [:]

    public init(context: ModelContext) {
        self.context = context
        self.today = context.today()
    }

    public var yearRows: [ArchiveYearRow] {
        (years.value?.years ?? []).map { ArchiveYearRow(year: $0, accessibilityLabel: VoiceOverLabels.yearRow($0)) }
    }

    public func monthRows(in year: Int) -> [ArchiveMonthRow] {
        let months = years.value?.months ?? (1...12).map { ArchiveMonth(month: $0, name: PolishNames.monthNominative($0)) }
        return months.map { month in
            ArchiveMonthRow(
                key: MonthKey(year: year, month: month.month),
                accessibilityLabel: VoiceOverLabels.monthRow(month: month.month, name: month.name),
                title: VoiceOverLabels.monthTitle(year: year, month: month.month, name: month.name)
            )
        }
    }

    public func days(in key: MonthKey) -> LoadState<[CalendarDay]> {
        monthDays[key] ?? .idle
    }

    public func dayRows(in key: MonthKey) -> [DayRow] {
        (monthDays[key]?.value ?? []).map { DayRow(day: $0, today: today) }
    }

    public func stations(on day: CalendarDay) -> LoadState<[Station]> {
        dayStations[day] ?? .idle
    }

    public func stationRows(on day: CalendarDay) -> [StationRow] {
        (dayStations[day]?.value ?? []).map { StationRow(station: $0, supportsFavorites: false) }
    }

    /// Tytuł ekranu stacji dnia: „środa, 1 marca 1995”.
    public func dayTitle(_ day: CalendarDay) -> String {
        DayLabels.label(for: day, today: today)
    }

    public func loadYears(forceRefresh: Bool = false) async {
        let backend = context.backend
        guard let result = await context.load(
            \.years, of: self, requests: yearRequests, startAnnouncement: AnnouncementTexts.loading, {
                try await backend.archiveYears()
            }
        ) else {
            return
        }
        today = context.today()
        years = result.years.isEmpty ? .empty(message: UIText.noData) : .loaded(result)
        context.announce(.finished(AnnouncementTexts.loaded(result.years.count, .year, emptyText: UIText.noData)))
    }

    /// Dni miesiąca; już wczytane nie są pobierane ponownie bez `forceRefresh`.
    public func loadDays(in key: MonthKey, forceRefresh: Bool = false) async {
        if !forceRefresh, let state = monthDays[key], state.phase == .loaded || state.phase == .empty {
            return
        }
        let sequence = monthRequests[key] ?? RequestSequence()
        monthRequests[key] = sequence
        let backend = context.backend
        let monthName = years.value?.months.first(where: { $0.month == key.month })?.name
        let start = AnnouncementTexts.loadingArchiveDays(year: key.year, month: key.month, monthName: monthName)
        guard let result = await context.load(\.[month: key], of: self, requests: sequence, startAnnouncement: start, {
            try await backend.archiveDaysInMonth(year: key.year, month: key.month, forceRefresh: forceRefresh)
        }) else {
            return
        }
        monthDays[key] = result.days.isEmpty ? .empty(message: UIText.noData) : .loaded(result.days)
        context.announce(.finished(AnnouncementTexts.loaded(result.days.count, .day, emptyText: UIText.noData)))
    }

    /// Stacje dnia; już wczytane nie są pobierane ponownie bez `forceRefresh`.
    public func loadStations(on day: CalendarDay, forceRefresh: Bool = false) async {
        if !forceRefresh, let state = dayStations[day], state.phase == .loaded || state.phase == .empty {
            return
        }
        let sequence = dayRequests[day] ?? RequestSequence()
        dayRequests[day] = sequence
        let backend = context.backend
        let start = AnnouncementTexts.loadingArchiveStations(day: day, today: today)
        guard let result = await context.load(\.[stationsOn: day], of: self, requests: sequence, startAnnouncement: start, {
            try await backend.archiveSourcesForDay(day: day, forceRefresh: forceRefresh)
        }) else {
            return
        }
        dayStations[day] = result.sources.isEmpty ? .empty(message: UIText.noData) : .loaded(result.sources)
        context.announce(.finished(AnnouncementTexts.loaded(result.sources.count, .station, emptyText: UIText.noData)))
    }

    public func makeProgramList(station: Station, day: CalendarDay) -> ProgramListModel {
        ProgramListModel(source: .archive(station: station, day: day), context: context)
    }

    /// Stan dni miesiąca (bez wpisu — bezczynny), do `ModelContext.load`.
    private subscript(month key: MonthKey) -> LoadState<[CalendarDay]> {
        get { monthDays[key] ?? .idle }
        set { monthDays[key] = newValue }
    }

    /// Stan stacji dnia (bez wpisu — bezczynny), do `ModelContext.load`.
    private subscript(stationsOn day: CalendarDay) -> LoadState<[Station]> {
        get { dayStations[day] ?? .idle }
        set { dayStations[day] = newValue }
    }
}
