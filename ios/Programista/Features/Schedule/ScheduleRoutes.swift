import ProgramistaKit
import SwiftUI

/// Poziomy nawigacji w głąb przeglądarki ramówek (zamiast drzewa z rozwijaniem z desktopu).
/// Każdy ekran rejestruje cel następnego poziomu.

/// „wg kanałów”: stacja → dni stacji.
struct StationRoute: Hashable {
    let station: Station
}

/// „wg dni”: dzień → stacje dnia.
struct DayRoute: Hashable {
    let day: CalendarDay
}

/// Stacja i dzień → programy.
struct ProgramsRoute: Hashable {
    let station: Station
    let day: CalendarDay
}

/// Program → szczegóły.
struct DetailsRoute: Hashable {
    let row: ProgramRow
}
