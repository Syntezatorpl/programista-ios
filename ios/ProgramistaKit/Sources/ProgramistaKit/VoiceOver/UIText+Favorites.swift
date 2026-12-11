import Foundation

/// Krok 8: teksty zakładki Ulubione (desktop: `FavoritesTab` w `gui/schedule_tabs.py`).
/// Teksty z desktopu są dosłowne; teksty nowe są oznaczone słowem „Nowy”.
public enum FavoritesText {
    /// Desktop: przycisk „Usuń z ulubionych” nad drzewem zakładki. Tę nazwę ma przycisk
    /// przesunięcia w bok (VoiceOver wystawia go jako akcję niestandardową) i pozycja menu
    /// kontekstowego. Krok 17: bez przycisku nad listą (działał na wierszu ostatnio
    /// wskazanym fokusem, więc mógł usunąć nie tę stację — punkt 52 testu na telefonie).
    public static let remove = UIText.removeFavorite

    /// Nowy: nagłówki sekcji listy — nazwy zakładek desktopu „Radio” i „Telewizja”
    /// (PLAN.md, sekcja 5: „dodatkowo podział na sekcje”).
    public static func sectionTitle(_ kind: FavoriteKind) -> String {
        kind == .radio ? UIText.tabTitle(.radio) : UIText.tabTitle(.tv)
    }

    /// Krok 27: wiersz w trybie edycji przy VoiceOver — „Usuń, TVP 1”. Tak system czyta wiersz
    /// z systemowym przyciskiem usuwania (`onDelete`); przy VoiceOver tego przycisku nie ma
    /// (jego czynność „Usuń” dublowała „Usuń z ulubionych”), więc etykietę podaje aplikacja,
    /// żeby było słychać, że stuknięcie dwukrotne usuwa stację.
    public static func editModeRowLabel(_ stationLabel: String) -> String {
        "Usuń, \(stationLabel)"
    }

    /// Pusta lista (krok 5: „Brak ulubionych stacji.”).
    public static let empty = UIText.noFavorites

    /// Nowy: podpowiedź pod komunikatem pustej listy — jak dodać stację.
    public static let emptyHint =
        "Stacje dodasz w zakładkach Telewizja i Radio: przesuń wiersz stacji w bok albo użyj akcji Dodaj do ulubionych."
}
