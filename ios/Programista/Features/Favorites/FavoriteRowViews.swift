import ProgramistaKit
import SwiftUI

/// Wiersz ulubionej stacji: jeden element dostępności z samą nazwą stacji (krok 17: bez
/// prefiksu „TV: ” / „Radio: ”, rodzaj podaje nagłówek sekcji), przejście dalej (dni stacji
/// albo programy dnia) i usuwanie drogami z `FavoriteActionsModifier` — z nazwą „Usuń
/// z ulubionych”, jak przycisk desktopu: bez VoiceOver przesunięcie w bok i menu kontekstowe,
/// przy VoiceOver menu kontekstowe i akcja nazwana (jedna pozycja na pokrętle „Czynności”).
///
/// Tryb edycji (przycisk „Edytuj”): system łączy swój przycisk usuwania z wierszem w jeden
/// element („Usuń, TVP 1”), więc stuknięcie dwukrotne wiersza usuwa stację zamiast otwierać
/// ramówkę (krok 17, punkt 54 testu na telefonie). Ogłoszenie „Usunięto z ulubionych: …”
/// i fokus na sąsiednim wierszu — jak przy pozostałych drogach usuwania.
///
/// Krok 27: przy VoiceOver tryb edycji nie ma systemowego przycisku usuwania (jego czynność
/// „Usuń” dublowała „Usuń z ulubionych”; `FavoriteActionsVariant.systemDeleteInFavoritesEditMode`),
/// więc etykietę „Usuń, TVP 1” podaje wiersz (`FavoritesText.editModeRowLabel`).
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
            .modifier(FavoriteActionsModifier(actionName: FavoritesText.remove, action: remove))
    }

    private var isEditing: Bool { editMode?.wrappedValue.isEditing == true }

    private var label: String {
        guard isEditing, !FavoriteActionsVariant.systemDeleteInFavoritesEditMode(voiceOverEnabled: voiceOverEnabled) else {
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
            Text(FavoritesText.empty)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("emptyText")
                .accessibilityFocused(focus, equals: FavoriteRows.emptyFocusID)
            Text(FavoritesText.emptyHint)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("emptyHint")
        }
    }
}
