import Foundation
import Observation

/// Stacje jednej kategorii (drugi poziom widoku „wg kategorii”). W kategorii Sport —
/// przełącznik „Pokaż tylko programy na żywo” (desktop: pole wyboru widoczne tylko
/// w kategorii Sport); jego zmianę ogłasza `CategoryBrowserModel`.
@MainActor
@Observable
public final class CategoryStationsModel {
    public let categoryID: String
    public let screens: CategoryScreensModel
    public var selectedStationID: StationID?
    private let initialName: String

    init(category: TvCategory, screens: CategoryScreensModel) {
        self.categoryID = category.id
        self.initialName = category.name
        self.screens = screens
    }

    public var category: TvCategory? { screens.category(id: categoryID) }

    /// Tytuł ekranu: nazwa kategorii („Sportowe”).
    public var title: String { category?.name ?? initialName }

    /// Przełącznik tylko w kategorii z filtrem na żywo (Sport).
    public var showsLiveToggle: Bool {
        guard let category else { return false }
        return screens.categories.showsLiveToggle(for: category)
    }

    public var liveOnly: Bool { screens.categories.liveOnly }

    /// Trwa pobieranie transmisji na żywo.
    public var isLoadingLive: Bool { showsLiveToggle && screens.categories.liveSport.isLoading }

    public func setLiveOnly(_ enabled: Bool) async {
        await screens.categories.setLiveOnly(enabled)
    }

    public func stationRows(filter: String) -> [StationRow] {
        guard let category else { return [] }
        return screens.stationRows(in: category, filter: filter)
    }

    public func emptyText() -> String {
        guard let category else { return UIText.noStations }
        return screens.emptyStationsText(in: category)
    }

    /// Identyfikatory do `FocusPlanner`: przełącznik (gdy jest) i wiersze stacji. Przełącznik
    /// jest na liście, żeby zmiana listy po jego przełączeniu nie przenosiła z niego fokusu.
    public func focusIDs(filter: String) -> [String] {
        let stations = stationRows(filter: filter).map { ScheduleBrowserModel.focusID($0.id) }
        return showsLiveToggle ? [CategoryScreensModel.liveToggleFocusID] + stations : stations
    }

    /// Fokus po wejściu i po zmianie listy: otwierana stacja, pierwsza stacja albo przełącznik.
    public func preferredFocusID(filter: String) -> String? {
        let rows = stationRows(filter: filter)
        if let selectedStationID, rows.contains(where: { $0.id == selectedStationID }) {
            return ScheduleBrowserModel.focusID(selectedStationID)
        }
        if let first = rows.first {
            return ScheduleBrowserModel.focusID(first.id)
        }
        return showsLiveToggle ? CategoryScreensModel.liveToggleFocusID : nil
    }

    public func focusSettleToken(filter: String) -> String {
        "\(screens.categories.state.phase)|\(screens.categories.liveSport.phase)|"
            + focusIDs(filter: filter).joined(separator: ",")
    }

    public func toggleFavorite(_ station: Station) async {
        await screens.toggleFavorite(station)
    }

    public func makeDays(station: Station) -> CategoryDaysModel {
        CategoryDaysModel(categoryID: categoryID, station: station, screens: screens)
    }
}
