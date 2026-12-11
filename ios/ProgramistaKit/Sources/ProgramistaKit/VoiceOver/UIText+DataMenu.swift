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

/// Wiersz paczki zaktualizowanej przez ostatnią aktualizację dostawców.
public struct ProviderUpdateRow: Identifiable, Hashable, Sendable {
    public let kind: ContentKind
    /// „Telewizja: wersja 0.1.46”.
    public let accessibilityLabel: String

    public var id: ContentKind { kind }

    public init(update: ProviderUpdate) {
        self.kind = update.kind
        self.accessibilityLabel = DataMenuText.updatedRow(update)
    }
}

/// Wiersz błędu ładowania paczki (`load_errors` wyniku `update_providers`).
public struct ProviderLoadErrorRow: Identifiable, Hashable, Sendable {
    public let kind: ContentKind
    /// „Radio: <komunikat>”.
    public let accessibilityLabel: String

    public var id: ContentKind { kind }

    public init(kind: ContentKind, message: String) {
        self.kind = kind
        self.accessibilityLabel = DataMenuText.loadErrorRow(kind: kind, message: message)
    }

    /// Wiersze w kolejności rodzajów paczek (Telewizja, udogodnienia, Radio, archiwum),
    /// nieznane rodzaje na końcu, alfabetycznie.
    public static func makeRows(_ errors: [String: String]) -> [ProviderLoadErrorRow] {
        let order = [ContentKind.tv, .tvAccessibility, .radio, .archive].map(\.rawValue)
        let keys = errors.keys.sorted { first, second in
            let firstIndex = order.firstIndex(of: first) ?? order.count
            let secondIndex = order.firstIndex(of: second) ?? order.count
            return firstIndex == secondIndex ? first < second : firstIndex < secondIndex
        }
        return keys.map { ProviderLoadErrorRow(kind: ContentKind(rawValue: $0), message: errors[$0] ?? "") }
    }
}
