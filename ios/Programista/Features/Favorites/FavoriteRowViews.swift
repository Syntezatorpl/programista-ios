import ProgramistaKit
import SwiftUI

/// Wiersz ulubionej stacji: jeden element dostępności z samą nazwą stacji (bez prefiksu
/// „TV: ” / „Radio: ”, rodzaj podaje nagłówek sekcji), przejście dalej (dni stacji albo
/// programy dnia) i usuwanie drogami z `FavoriteActionsModifier` — z nazwą „Usuń
/// z ulubionych”, jak przycisk desktopu.
///
/// Tryb edycji (przycisk „Edytuj”): stuknięcie dwukrotne wiersza usuwa stację zamiast otwierać
/// ramówkę. Bez VoiceOver system łączy swój przycisk usuwania z wierszem w jeden element
/// („Usuń, TVP 1”). Przy VoiceOver systemowego usuwania nie ma (`RowActionWays`), więc etykietę
/// „Usuń, TVP 1” podaje wiersz (`FavoritesText.editModeRowLabel`). Ogłoszenie „Usunięto
/// z ulubionych: …” i fokus na sąsiednim wierszu — jak przy pozostałych drogach usuwania.
struct FavoriteStationRow<Route: Hashable>: View {
    let row: StationRow
    let route: Route
    let remove: () -> Void
    @Environment(\.editMode) private var editMode
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    var body: some View {
        content
            .accessibilityLabel(label)
            .accessibilityIdentifier(FavoriteRows.focusID(row.station))
            .modifier(FavoriteActionsModifier(actionName: UIText.removeFavorite, action: remove))
    }

    private var isEditing: Bool { editMode?.wrappedValue.isEditing == true }

    private var label: String {
        guard isEditing, !RowActionWays(voiceOverEnabled: voiceOverEnabled).systemDeleteInEditMode else {
            return row.accessibilityLabel
        }
        return FavoritesText.editModeRowLabel(row.accessibilityLabel)
    }

    @ViewBuilder
    private var content: some View {
        if isEditing {
            Button(action: remove) {
                Text(row.name)
                    .foregroundStyle(Color(uiColor: .label))
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            NavigationLink(value: route) {
                Text(row.name)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
        }
    }
}

/// Pusta lista ulubionych: komunikat (na nim staje fokus po usunięciu ostatniej stacji)
/// i podpowiedź, jak dodać stację.
struct FavoritesEmptySection: View {
    let focus: AccessibilityFocusState<String?>.Binding

    var body: some View {
        Section {
            Text(UIText.noFavorites)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("emptyText")
                .accessibilityFocused(focus, equals: FavoriteRows.emptyFocusID)
            Text(FavoritesText.emptyHint)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("emptyHint")
        }
    }
}
