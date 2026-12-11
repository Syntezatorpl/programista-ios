import ProgramistaKit
import SwiftUI

/// Wiersz stacji: jeden element dostępności z etykietą z pakietu („TVP 1, ulubiona”).
/// Ulubione (PLAN.md, sekcja 5: „Ulubione”) — drogi z `FavoriteActionsModifier`, wszystkie
/// z nazwą „Dodaj do ulubionych” albo „Usuń z ulubionych”. Stan „ulubiona” jest też napisem
/// na ekranie (nie tylko ikoną).
struct StationRowView<Route: Hashable>: View {
    let row: StationRow
    let route: Route
    /// Dodanie albo usunięcie z ulubionych; `nil`, gdy rodzaj ramówki nie ma ulubionych.
    let toggleFavorite: (() -> Void)?

    var body: some View {
        NavigationLink(value: route) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.station.name)
                if row.favoriteActionName != nil, row.station.isFavorite == true {
                    Text(UIText.favoriteState)
                        .font(.subheadline)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .accessibilityLabel(row.accessibilityLabel)
        .accessibilityIdentifier(ScheduleBrowserModel.focusID(row.id))
        .modifier(FavoriteActionsModifier(actionName: row.favoriteActionName, action: toggleFavorite))
    }
}

/// Akcja ulubionych na wierszu. Krok 21 (wariant `menu-i-akcja-przy-voiceover`,
/// `FavoriteActionsVariant.inApp`): przy działającym VoiceOver menu kontekstowe (stuknięcie
/// dwukrotne z przytrzymaniem) i jawna akcja nazwana — ona daje jedną pozycję na pokrętle
/// „Czynności”; bez VoiceOver menu kontekstowe i przesunięcie w bok.
///
/// Fakty z iPhone'a (iOS 27; dziennik, „Krok 21”): samo menu kontekstowe nie daje przy
/// VoiceOver żadnej pozycji na pokrętle (czwarty odsłuch, `ios-cm-31` — wniosek kroku 20, że
/// VoiceOver wystawia pozycje menu, był błędny); sama akcja nazwana — jedna pozycja
/// (Telewizja w `ios-cm-27`); przesunięcie w bok — dwie pozycje (Radio w `ios-cm-27`, kroki
/// 17–18), dlatego przy VoiceOver go nie ma. Krok 17 usunął akcję nazwaną obok przesunięcia
/// (wtedy z tą samą nazwą dwa razy); krok 19 — trzy warianty do odsłuchu.
///
/// Ten sam modyfikator jest na stacjach Telewizji i Radia (także „wg dni”), stacjach kategorii
/// i wierszach Ulubionych.
///
/// Krok 22 (piąty test, `ios-cm-32`): po akcji nazwanej z pokrętła VoiceOver trzymał starą nazwę
/// czynności („Dodaj do ulubionych” po dodaniu), aż fokus zszedł z wiersza i wrócił. Gdy wiersz
/// zmieni nazwę czynności, `RowActionsRefresher` prosi VoiceOver o ponowny fokus na tym samym
/// wierszu, a ogłoszenie wyniku pada po nim. Usunięcie wiersza (Ulubione) — bez zmian: fokus
/// przenosi ekran na sąsiada.
struct FavoriteActionsModifier: ViewModifier {
    let actionName: String?
    let action: (() -> Void)?
    @Environment(\.appTab) private var appTab
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(AppServices.self) private var services: AppServices?
    @State private var refresher = RowActionsRefresher()

    @ViewBuilder
    func body(content: Content) -> some View {
        if let actionName, let action {
            let voiceOver = FavoriteActionsVariant.voiceOverRunning(voiceOverEnabled)
            let ways = FavoriteActionsVariant.current(for: appTab).ways(voiceOver: voiceOver)
            let refresher = self.refresher
            content
                .modifier(FavoriteSwipeAction(isOn: ways.swipe, name: actionName, action: action))
                .modifier(FavoriteContextMenu(isOn: ways.contextMenu, name: actionName, action: {
                    refresher.otherWayPerformed()
                    action()
                }))
                .modifier(FavoriteNamedAction(isOn: ways.namedAction, name: actionName, action: {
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

/// Przesunięcie w bok z przyciskiem akcji.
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

/// Menu kontekstowe (przytrzymanie; z VoiceOver — stuknięcie dwukrotne i przytrzymanie; na
/// pokrętle „Czynności” VoiceOver jego pozycji nie wystawia). Krok 20: po czynności menu się
/// zamyka — ogłoszenie czeka, a fokus wraca na wiersz (`AppServices.rowMenuActionPerformed`).
private struct FavoriteContextMenu: ViewModifier {
    let isOn: Bool
    let name: String
    let action: () -> Void
    @Environment(AppServices.self) private var services: AppServices?

    @ViewBuilder
    func body(content: Content) -> some View {
        if isOn {
            content.contextMenu {
                Button(name) {
                    action()
                    services?.rowMenuActionPerformed()
                }
            }
        } else {
            content
        }
    }
}

/// Jawna akcja VoiceOver (pokrętło „Czynności”). Bez `rowMenuActionPerformed`: menu się nie
/// otwiera i fokus zostaje na wierszu. Krok 22: VoiceOver nie pobiera sam nowej nazwy czynności —
/// po zmianie wiersza `RowActionsRefresher` (w `FavoriteActionsModifier`) stawia na nim fokus od
/// nowa, a ogłoszenie czeka za ponownym odczytem wiersza. Gdy wiersz znika (usunięcie
/// w Ulubionych), fokus przenosi ekran (`FocusPlanner.listLoaded`), a ogłoszenie czeka na nowy fokus.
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

/// Wiersz programu: kolumny desktopu (Od, Tytuł, rodzaj, udogodnienia) jako tekst
/// na ekranie, a dla VoiceOver jedna etykieta z pakietu. Przy rozmiarach dostępności
/// Dynamic Type godzina stoi nad tytułem, żeby nic nie było obcinane na 375 pt.
///
/// Krok 16b: `reminderState` — linia „z przypomnieniem” (archiwum: zawsze `nil`).
struct ProgramRowView: View {
    let row: ProgramRow
    var reminderState: String? = nil
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            if !row.timeText.isEmpty {
                Text(row.timeText)
                    .font(.body.monospacedDigit())
                    .fontWeight(.semibold)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(row.titleText)
                if let subtitle = row.subtitleText {
                    Text(subtitle)
                        .font(.subheadline)
                }
                if let features = row.featuresText {
                    Text(features)
                        .font(.subheadline)
                }
                ReminderStateLine(text: reminderState)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}
