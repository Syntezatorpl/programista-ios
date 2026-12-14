import Foundation

/// Teksty menu Dane (krok 10; `MainFrame` w `gui/main_frame.py`): ekran „Aktualizuj
/// dostawców” i „Wyczyść cache”. Desktop pokazuje wynik obu poleceń tylko na pasku stanu
/// (komunikat mostu, np. „Dostawcy są aktualni.”, „Wyczyszczono cache.”); nagłówki
/// i opisy poniżej są nowe.
public enum DataMenuText {
    /// Nowy: nagłówek sekcji stanu aktualizacji (odpowiednik paska stanu).
    public static let statusHeader = "Stan"
    /// Nowy: nagłówek listy paczek zaktualizowanych przez ostatnią aktualizację.
    public static let updatedHeader = "Zaktualizowane paczki"
    /// Nowy: nagłówek listy błędów ładowania paczek (`load_errors`).
    public static let loadErrorsHeader = "Błędy ładowania paczek"
    /// Nowy: nagłówek listy zainstalowanych paczek dostawców.
    public static let packsHeader = "Paczki dostawców"
    /// Nowy: opis ekranu „Wyczyść cache” (zakres jak `MainFrame._on_clear_cache`
    /// i `clear_cache` mostu).
    public static let clearCacheDescription =
        "Usuwa pobrane ramówki i lokalny indeks wyszukiwania. Ulubione, ustawienia i paczki dostawców zostają."

    /// Nowy: wiersz zaktualizowanej paczki, np. „Telewizja: wersja 0.1.46”.
    public static func updatedRow(_ update: ProviderUpdate) -> String {
        "\(UIText.packKindLabel(update.kind)): wersja \(update.version)"
    }

    /// Nowy: wiersz błędu ładowania paczki, np. „Radio: Brak modułu.”.
    public static func loadErrorRow(kind: ContentKind, message: String) -> String {
        let text = VoiceOverLabels.cleaned(message) ?? UIText.unknownError
        return "\(UIText.packKindLabel(kind)): \(text)"
    }
}
