import ProgramistaKit
import SwiftUI

/// Wiersz stacji: jeden element dostępności z etykietą z pakietu („TVP 1, ulubiona”).
/// Ulubione drogami z `FavoriteActionsModifier`, z nazwą „Dodaj do ulubionych” albo „Usuń
/// z ulubionych”. Stan „ulubiona” jest też napisem na ekranie (nie tylko ikoną).
struct StationRowView<Route: Hashable>: View {
    let row: StationRow
    let route: Route
    /// Dodanie albo usunięcie z ulubionych; `nil`, gdy rodzaj ramówki nie ma ulubionych.
    let toggleFavorite: (() -> Void)?

    var body: some View {
        NavigationLink(value: route) {
            StationRowLabel(row: row)
        }
        .stationRowAccessibility(row, toggleFavorite: toggleFavorite)
    }
}

/// Treść wiersza stacji: nazwa i stan „ulubiona” napisem.
struct StationRowLabel: View {
    let row: StationRow

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(row.station.name)
            if row.favoriteActionName != nil, row.station.isFavorite == true {
                Text(UIText.favoriteState)
                    .font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}

extension View {
    /// Wiersz stacji jako element dostępności: etykieta z pakietu, identyfikator i ulubione.
    func stationRowAccessibility(_ row: StationRow, toggleFavorite: (() -> Void)?) -> some View {
        accessibilityLabel(row.accessibilityLabel)
            .accessibilityIdentifier(ScheduleBrowserModel.focusID(row.id))
            .modifier(FavoriteActionsModifier(actionName: row.favoriteActionName, action: toggleFavorite))
    }
}

/// Czynność ulubionych na wierszu, drogami z `RowActionWays`: menu kontekstowe, przy VoiceOver
/// akcja nazwana, bez VoiceOver przesunięcie w bok. Ten sam modyfikator jest na stacjach
/// Telewizji i Radia (także „wg dni”), stacjach kategorii i wierszach Ulubionych.
///
/// VoiceOver pobiera czynności elementu, gdy stawia na nim fokus, a akcja nazwana fokusu nie
/// zabiera — po niej wiersz podawałby starą nazwę („Dodaj do ulubionych” po dodaniu). Gdy nazwa
/// czynności się zmieni, `RowActionsRefresher` prosi VoiceOver o ponowny fokus na tym samym
/// wierszu, a ogłoszenie wyniku pada po nim. Gdy wiersz znika (usunięcie w Ulubionych), fokus
/// przenosi ekran na sąsiada.
struct FavoriteActionsModifier: ViewModifier {
    let actionName: String?
    let action: (() -> Void)?
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(AppServices.self) private var services: AppServices?
    @State private var refresher = RowActionsRefresher()

    @ViewBuilder
    func body(content: Content) -> some View {
        if let actionName, let action {
            let ways = RowActionWays(voiceOverEnabled: voiceOverEnabled)
            let refresher = self.refresher
            content
                .modifier(FavoriteSwipeAction(isOn: ways.swipe, name: actionName, action: action))
                .modifier(FavoriteContextMenu(name: actionName, action: {
                    refresher.otherWayPerformed()
                    action()
                }))
                .modifier(FavoriteNamedAction(isOn: ways.namedActions, name: actionName, action: {
                    refresher.namedActionPerformed(names: [actionName], opensOverlay: false)
                    action()
                }))
                .onChange(of: actionName) { _, name in
                    refresher.namesChanged(to: [name], services: services)
                }
        } else {
            content
        }
    }
}

/// Przesunięcie w bok z przyciskiem czynności.
private struct FavoriteSwipeAction: ViewModifier {
    let isOn: Bool
    let name: String
    let action: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if isOn {
            content.swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button(name, action: action)
            }
        } else {
            content
        }
    }
}

/// Menu kontekstowe. Po czynności menu się zamyka — ogłoszenie czeka, a fokus wraca na wiersz
/// (`AppServices.rowMenuActionPerformed`).
private struct FavoriteContextMenu: ViewModifier {
    let name: String
    let action: () -> Void
    @Environment(AppServices.self) private var services: AppServices?

    func body(content: Content) -> some View {
        content.contextMenu {
            Button(name) {
                action()
                services?.rowMenuActionPerformed()
            }
        }
    }
}

/// Akcja nazwana VoiceOver (pokrętło „Czynności”). Bez `rowMenuActionPerformed`: menu się nie
/// otwiera i fokus zostaje na wierszu.
private struct FavoriteNamedAction: ViewModifier {
    let isOn: Bool
    let name: String
    let action: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if isOn {
            content.accessibilityAction(named: Text(name), action)
        } else {
            content
        }
    }
}

/// Wiersz dnia: „Dziś, wtorek, 8 grudnia”.
struct DayRowView<Route: Hashable>: View {
    let row: DayRow
    let route: Route

    var body: some View {
        NavigationLink(value: route) {
            Text(row.accessibilityLabel)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .accessibilityIdentifier(ScheduleBrowserModel.focusID(row.day))
    }
}

/// Wiersz programu: kolumny desktopu (Od, Tytuł, rodzaj, w wynikach wyszukiwania także Typ,
/// udogodnienia) jako tekst na ekranie, a dla VoiceOver jedna etykieta z pakietu.
/// `reminderState` — linia „z przypomnieniem” (archiwum: zawsze `nil`).
struct ProgramRowView: View {
    let row: ProgramRow
    var reminderState: String? = nil

    var body: some View {
        TimeColumnRow(time: row.timeText) {
            Text(row.titleText)
            if let subtitle = row.subtitleText {
                Text(subtitle)
                    .font(.subheadline)
            }
            if let kind = row.kindText {
                Text(kind)
                    .font(.subheadline)
            }
            if let features = row.featuresText {
                Text(features)
                    .font(.subheadline)
            }
            ReminderStateLine(text: reminderState)
        }
    }
}
