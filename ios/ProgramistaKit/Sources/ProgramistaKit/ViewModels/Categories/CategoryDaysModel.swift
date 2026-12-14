import Foundation
import Observation

/// Dni stacji w kategorii (trzeci poziom): dni Teleman, a w Sporcie z filtrem na żywo —
/// dni transmisji stacji. Dane przychodzą z listą kategorii, więc ekran niczego nie wczytuje.
@MainActor
@Observable
public final class CategoryDaysModel {
    public let categoryID: String
    public let station: Station
    public let screens: CategoryScreensModel
    public var selectedDay: CalendarDay?
    /// Krok 28: lista zawiera minione dni (do opuszczenia ekranu, także po „Odśwież”).
    public private(set) var showsPastDays = false

    init(categoryID: String, station: Station, screens: CategoryScreensModel) {
        self.categoryID = categoryID
        self.station = station
        self.screens = screens
    }

    /// Tytuł ekranu: nazwa stacji.
    public var title: String { station.name }

    public var dayRows: [DayRow] {
        guard let category = screens.category(id: categoryID) else { return [] }
        let categories = screens.categories
        guard showsPastDays else { return categories.dayRows(for: station, in: category) }
        let days = EarlierDays.merged(
            categories.days(for: station, in: category), earlier: categories.earlierDays(for: station, in: category)
        )
        return days.map { DayRow(day: $0, today: categories.today) }
    }

    /// Krok 28: minione dni Teleman.pl, których lista jeszcze nie ma.
    private var earlierDays: [CalendarDay] {
        guard let category = screens.category(id: categoryID) else { return [] }
        return screens.categories.earlierDays(for: station, in: category)
    }

    /// Krok 28: przycisk „Pokaż wcześniejsze dni” na początku listy dni (jest co dołożyć, bez
    /// filtra na żywo). Dni przychodzą z listą kategorii, więc przycisk niczego nie wczytuje.
    public var showsEarlierDaysButton: Bool {
        !showsPastDays && !earlierDays.isEmpty
    }

    /// „Pokaż wcześniejsze dni” (`EarlierDays`): minione dni Teleman.pl nad dotychczasowymi,
    /// ogłoszenie z ich liczbą, fokus na najbliższym minionym dniu.
    public func loadEarlierDays() {
        guard showsEarlierDaysButton else { return }
        let previousFirst = dayRows.first?.day
        let count = earlierDays.count
        showsPastDays = true
        selectedDay = EarlierDays.focusDay(previousFirst: previousFirst, days: dayRows.map(\.day))
        screens.context.announce(.finished(EarlierDays.resultText(count)))
    }

    public var rowFocusIDs: [String] {
        EarlierDays.focusIDs(dayRows.map { ScheduleBrowserModel.focusID($0.day) }, showsButton: showsEarlierDaysButton)
    }

    /// Fokus: otwierany dzień, a bez niego pierwszy.
    public var preferredFocusRowID: String? {
        let rows = dayRows
        if let selectedDay, rows.contains(where: { $0.day == selectedDay }) {
            return ScheduleBrowserModel.focusID(selectedDay)
        }
        return rows.first.map { ScheduleBrowserModel.focusID($0.day) }
    }

    public var focusSettleToken: String {
        "\(screens.categories.state.phase)|\(showsPastDays)|" + rowFocusIDs.joined(separator: ",")
    }

    /// Programy stacji w dniu (`category_schedule`; w Sporcie z filtrem — tylko na żywo).
    public func makeProgramList(day: CalendarDay) -> ProgramListModel {
        if let category = screens.category(id: categoryID) {
            return screens.categories.makeProgramList(category: category, station: station, day: day)
        }
        return ProgramListModel(
            source: .category(categoryId: categoryID, station: station, day: day, liveOnly: false),
            context: screens.context
        )
    }
}
