import ProgramistaKit
import SwiftUI

/// Poziomy nawigacji w głąb Programów archiwalnych (PLAN.md, sekcja 5: „Rok → miesiąc →
/// dzień → stacja → programy, z doładowywaniem → 1:1 (nawigacja w głąb)”).
///
/// Archiwum ma własne typy tras, także dla programów i szczegółów: menu „Więcej” otwiera
/// archiwum na dowolnym ekranie, np. nad listą programów Telewizji, która rejestruje cel
/// dla `DetailsRoute`. SwiftUI użyłby wtedy celu zarejestrowanego bliżej korzenia stosu,
/// czyli szczegółów z modelu Telewizji. Cele archiwum zależą tylko od wartości trasy
/// i modelu archiwum, więc nawet archiwum otwarte w stosie dwa razy działa poprawnie.

/// Rok → miesiące.
struct ArchiveYearRoute: Hashable {
    let year: Int
}

/// Miesiąc → dni miesiąca.
struct ArchiveMonthRoute: Hashable {
    let key: ArchiveModel.MonthKey
    /// Tytuł ekranu dni: „Marzec 1995”.
    let title: String
}

/// Dzień → stacje dnia.
struct ArchiveDayRoute: Hashable {
    let day: CalendarDay
}

/// Stacja i dzień → programy.
struct ArchiveProgramsRoute: Hashable {
    let station: Station
    let day: CalendarDay
}

/// Program → szczegóły (opis jest w pozycji archiwum, bez pobierania).
struct ArchiveDetailsRoute: Hashable {
    let row: ProgramRow
}

/// Wiersz roku albo miesiąca: jeden element z etykietą i przejściem dalej.
struct ArchiveLinkRow<Route: Hashable>: View {
    let text: String
    let route: Route
    let identifier: String

    var body: some View {
        NavigationLink(value: route) {
            LinkRowText(text: text)
        }
        .accessibilityIdentifier(identifier)
    }
}
