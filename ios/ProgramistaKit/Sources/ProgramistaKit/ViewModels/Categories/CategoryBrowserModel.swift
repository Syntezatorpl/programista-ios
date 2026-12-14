import Foundation
import Observation

/// Widok „wg kategorii” zakładki Telewizja z przełącznikiem „Pokaż tylko programy
/// na żywo” w kategorii Sport (`TvTab` desktopu): kategoria → stacje → dni → programy.
@MainActor
@Observable
public final class CategoryBrowserModel {
    public private(set) var state: LoadState<TvCategories> = .idle
    public private(set) var today: CalendarDay

    private let context: ModelContext
    private let requests = RequestSequence()

    /// Stan przełącznika „Pokaż tylko programy na żywo”. Od kroku 18 to wspólny filtr
    /// aplikacji (`ModelContext.liveSportFilter`), ten sam co przy kanałach sportowych.
    public var liveOnly: Bool { context.liveSportFilter.isOn }
    /// Lista transmisji na żywo wspólnego filtra.
    public var liveSport: LoadState<LiveSport> { context.liveSportFilter.broadcasts }

    public init(context: ModelContext) {
        self.context = context
        self.today = context.today()
    }

    public var categories: [TvCategory] { state.value?.categories ?? [] }

    /// Czy w kategorii działa filtr na żywo (przełącznik widoczny tylko w niej).
    public func showsLiveToggle(for category: TvCategory) -> Bool {
        category.liveFilter
    }

    /// Czy kategoria pokazuje teraz tylko transmisje na żywo.
    public func isLiveActive(in category: TvCategory) -> Bool {
        category.liveFilter && liveOnly && liveSport.value != nil
    }

    /// Dni stacji: dni Teleman, a w Sporcie z filtrem — dni transmisji stacji.
    public func days(for station: Station, in category: TvCategory) -> [CalendarDay] {
        if isLiveActive(in: category) {
            if let live = liveSport.value?.sources.first(where: { $0.id == station.id }) {
                return live.days ?? []
            }
            return station.days ?? []
        }
        return state.value?.days ?? []
    }

    public func dayRows(for station: Station, in category: TvCategory) -> [DayRow] {
        days(for: station, in: category).map { DayRow(day: $0, today: today) }
    }

    /// Krok 28: minione dni stacji kategorii (dni Teleman.pl z `earlier_days`); w Sporcie
    /// z filtrem na żywo — żadnych (dni transmisji to wycinek listy transmisji).
    public func earlierDays(for station: Station, in category: TvCategory) -> [CalendarDay] {
        guard !isLiveActive(in: category) else { return [] }
        let days = Set(days(for: station, in: category))
        return (state.value?.earlierDays ?? []).filter { !days.contains($0) }
    }

    public func load(forceRefresh: Bool = false) async {
        let backend = context.backend
        let force = context.consumeForceRefresh(forceRefresh)
        guard let result = await context.load(
            \.state, of: self, requests: requests, startAnnouncement: AnnouncementTexts.loadingCategories, {
                try await backend.tvCategories(forceRefresh: force)
            }
        ) else {
            return
        }
        today = result.today
        if result.categories.isEmpty {
            let message = result.emptyMessage ?? UIText.noCategories
            state = .empty(message: message)
            context.announce(.finished(message))
        } else {
            state = .loaded(result)
            // Ta sama lista stacji kategorii Sport co reguła przełącznika przy kanałach.
            context.liveSportFilter.updateSportStations(from: result)
            context.announce(.finished(
                AnnouncementTexts.loaded(result.categories.count, .category, emptyText: UIText.noCategories)
            ))
        }
        // „Odśwież” w kategorii Sport z filtrem pobiera też listę transmisji.
        if liveOnly, force {
            await context.liveSportFilter.reload(forceRefresh: true, announcesResult: true)
        }
    }

    /// Przełącznik „Pokaż tylko programy na żywo”. Przy błędzie wraca do poprzedniego
    /// stanu, jak desktop (odznacza pole i przywraca listę). Ogłasza wynik mostu
    /// („Pobrano transmisje na żywo: 3.”) albo „Wyłączono filtr programów sportowych na żywo.”.
    public func setLiveOnly(_ enabled: Bool) async {
        await context.liveSportFilter.setOn(enabled, announcesResult: true)
    }

    public func makeProgramList(category: TvCategory, station: Station, day: CalendarDay) -> ProgramListModel {
        ProgramListModel(
            source: .category(categoryId: category.id, station: station, day: day, liveOnly: isLiveActive(in: category)),
            context: context
        )
    }
}
