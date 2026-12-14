import Foundation

/// Teksty zakładki Ulubione (desktop: `FavoritesTab` w `gui/schedule_tabs.py`).
/// Teksty z desktopu są dosłowne; teksty nowe są oznaczone słowem „Nowy”.
public enum FavoritesText {
    /// Nowy: nagłówki sekcji listy — nazwy zakładek desktopu „Radio” i „Telewizja”.
    public static func sectionTitle(_ kind: FavoriteKind) -> String {
        kind == .radio ? UIText.tabTitle(.radio) : UIText.tabTitle(.tv)
    }

    /// Wiersz w trybie edycji przy VoiceOver — „Usuń, TVP 1”. Tak system czyta wiersz
    /// z systemowym przyciskiem usuwania (`onDelete`); przy VoiceOver tego przycisku nie ma
    /// (jego czynność „Usuń” dublowała „Usuń z ulubionych”), więc etykietę podaje aplikacja,
    /// żeby było słychać, że stuknięcie dwukrotne usuwa stację.
    public static func editModeRowLabel(_ stationLabel: String) -> String {
        "Usuń, \(stationLabel)"
    }

    /// Nowy: podpowiedź pod komunikatem pustej listy — jak dodać stację.
    public static let emptyHint =
        "Stacje dodasz w zakładkach Telewizja i Radio: przesuń wiersz stacji w bok albo użyj akcji Dodaj do ulubionych."
}
