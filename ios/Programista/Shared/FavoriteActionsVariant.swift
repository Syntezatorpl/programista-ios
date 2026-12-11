import ProgramistaKit
import SwiftUI

/// Drogi akcji wiersza: ulubione na wierszach stacji i opcje przypomnień na wierszach programów.
///
/// Historia (dziennik, „Krok 17”, „Krok 19”, „Krok 20”, „Krok 21”), fakty z iPhone'a SE 3
/// (iOS 27):
/// - krok 17 i 18 — przesunięcie w bok i menu kontekstowe: akcja dwa razy na pokrętle
///   „Czynności”;
/// - krok 19 — kompilacja do jednego odsłuchu z trzema wariantami na trzech zakładkach
///   (`ios-cm-27`, trzeci test): Telewizja (przy VoiceOver sama akcja nazwana) — jedna pozycja,
///   ale bez menu kontekstowego; Radio (samo przesunięcie) — dwie pozycje; Ulubione (menu
///   kontekstowe i systemowe `onDelete` poza trybem edycji) — jedna pozycja i działające menu;
/// - krok 20 — wniosek, że jedną pozycję w Ulubionych dawało menu kontekstowe, i wariant
///   `menu-przy-voiceover` w całej aplikacji (`ios-cm-31`);
/// - krok 21 — czwarty odsłuch (`ios-cm-31`, 2026-12-10): samo menu kontekstowe daje przy
///   VoiceOver **zero** pozycji na pokrętle (menu działa), więc wniosek kroku 20 był błędny —
///   pozycja w Ulubionych z `ios-cm-27` pochodziła najpewniej z `onDelete`. Wariant aplikacji:
///   `menu-i-akcja-przy-voiceover` — menu kontekstowe i jawne akcje nazwane razem.
///
/// Decyzja właściciela z trzeciego testu (wiążąca): każda akcja wiersza raz na pokrętle
/// „Czynności” i działające menu kontekstowe, w całej aplikacji.
///
/// Testy interfejsu mogą wymusić inny wariant zmienną środowiska `PROGRAMISTA_UI_WARIANT_AKCJE`
/// (ulubione) albo `PROGRAMISTA_UI_WARIANT_PRZYPOMNIENIA` (tylko konfiguracja Debug) — pozostałe
/// warianty zostają do porównań w diagnostyce (`RowActionsAndViewMenuTests`).
enum FavoriteActionsVariant: String, CaseIterable {
    /// Przesunięcie w bok i menu kontekstowe (kroki 17–18; na iPhonie dwie pozycje).
    case swipeAndContextMenu = "przesuniecie-i-menu"
    /// Samo przesunięcie w bok (Radio w kroku 19; na iPhonie dwie pozycje).
    case swipeOnly = "przesuniecie"
    /// Samo menu kontekstowe (Ulubione w kroku 19, razem z `onDelete` poza trybem edycji — jedna
    /// pozycja; bez `onDelete`, w `ios-cm-31` — zero pozycji, menu działa).
    case contextMenuOnly = "menu"
    /// Menu kontekstowe i jawna akcja VoiceOver (`accessibilityAction(named:)`), także bez
    /// VoiceOver (tylko do porównania).
    case contextMenuAndNamedAction = "menu-i-akcja"
    /// Sama jawna akcja VoiceOver (bez drogi bez VoiceOver — tylko do porównania).
    case namedActionOnly = "akcja"
    /// Przy działającym VoiceOver sama jawna akcja, bez VoiceOver — przesunięcie w bok i menu
    /// kontekstowe (Telewizja w kroku 19, przypomnienia w kroku 16b; na iPhonie jedna pozycja,
    /// ale przy VoiceOver bez menu kontekstowego).
    case namedActionWithVoiceOver = "akcja-przy-voiceover"
    /// Krok 20: przy działającym VoiceOver samo menu kontekstowe, bez VoiceOver menu kontekstowe
    /// i przesunięcie w bok. Czwarty odsłuch (`ios-cm-31`): menu działa, ale na pokrętle
    /// „Czynności” nie ma żadnej pozycji — VoiceOver nie wystawia pozycji menu kontekstowego.
    case contextMenuWithVoiceOver = "menu-przy-voiceover"
    /// Krok 21 — wariant aplikacji: przy działającym VoiceOver menu kontekstowe (stuknięcie
    /// dwukrotne z przytrzymaniem) i jawne akcje nazwane (pokrętło „Czynności”, każda akcja raz —
    /// jak w Telewizji z `ios-cm-27`); bez VoiceOver menu kontekstowe i przesunięcie w bok. Bez
    /// przesunięcia przy VoiceOver, bo przesunięcie samo dubluje pozycję na pokrętle.
    case contextMenuAndNamedActionWithVoiceOver = "menu-i-akcja-przy-voiceover"

    static let environmentKey = "PROGRAMISTA_UI_WARIANT_AKCJE"
    /// Test interfejsu: zachowanie jak przy działającym VoiceOver (symulator go nie ma).
    static let voiceOverKey = "PROGRAMISTA_UI_JAK_VOICEOVER"

    /// Wariant aplikacji — jeden dla ulubionych i przypomnień, na wszystkich zakładkach
    /// (także „wg dni”, stacje kategorii, Ulubione, „Teraz w TV”, wyniki Szukaj, ekran
    /// „Przypomnienia”).
    static let inApp: FavoriteActionsVariant = .contextMenuAndNamedActionWithVoiceOver

    /// Wariant dla wiersza w zakładce. Od kroku 20 ten sam na każdej zakładce (w kroku 19 każda
    /// zakładka miała inny — eksperyment do odsłuchu, zakończony).
    static func applied(for tab: AppTab?) -> FavoriteActionsVariant {
        inApp
    }

    /// Opcje przypomnień przy programach — ten sam wariant co ulubione (krok 16b miał tu
    /// `akcja-przy-voiceover`, krok 20 — `menu-przy-voiceover`).
    static let reminders: FavoriteActionsVariant = inApp

    /// Wariant dla wiersza: wymuszony przez test interfejsu albo wybrany dla zakładki.
    static func current(for tab: AppTab?) -> FavoriteActionsVariant {
        current(for: tab, feature: .favorites)
    }

    /// Wariant dla funkcji wiersza (ulubione na wierszach stacji, przypomnienia na wierszach
    /// programów): wymuszony przez test interfejsu (tylko Debug; osobna zmienna dla każdej
    /// funkcji) albo wybrany w aplikacji.
    static func current(for tab: AppTab?, feature: RowActionsFeature) -> FavoriteActionsVariant {
        #if DEBUG
        if let raw = environment[feature.environmentKey], let variant = FavoriteActionsVariant(rawValue: raw) {
            return variant
        }
        #endif
        switch feature {
        case .favorites: return applied(for: tab)
        case .reminders: return reminders
        }
    }

    /// Drogi akcji dla stanu VoiceOver.
    func ways(voiceOver: Bool) -> (swipe: Bool, contextMenu: Bool, namedAction: Bool) {
        switch self {
        case .swipeAndContextMenu: return (true, true, false)
        case .swipeOnly: return (true, false, false)
        case .contextMenuOnly: return (false, true, false)
        case .contextMenuAndNamedAction: return (false, true, true)
        case .namedActionOnly: return (false, false, true)
        case .namedActionWithVoiceOver: return voiceOver ? (false, false, true) : (true, true, false)
        case .contextMenuWithVoiceOver: return voiceOver ? (false, true, false) : (true, true, false)
        case .contextMenuAndNamedActionWithVoiceOver: return voiceOver ? (false, true, true) : (true, true, false)
        }
    }

    /// Krok 27: czy w trybie edycji Ulubionych jest systemowe usuwanie (`onDelete`: przycisk
    /// minus i czynność „Usuń”). Zgłoszenie właściciela z telefonu (2026-12-11): przy VoiceOver
    /// w trybie edycji pokrętło miało „Usuń z ulubionych”, „Aktywuj domyślną” i „Usuń” — trzy
    /// drogi do tej samej czynności. Zasada „jedna czynność — jedno źródło”: gdy wiersz ma akcję
    /// nazwaną „Usuń z ulubionych” (przy VoiceOver w wariancie aplikacji), systemowego usuwania
    /// nie ma; bez VoiceOver tryb edycji działa jak dotąd (przycisk minus, systemowe usuwanie).
    func systemDeleteInEditMode(voiceOver: Bool) -> Bool {
        !ways(voiceOver: voiceOver).namedAction
    }

    /// To samo dla zakładki Ulubione, ze stanu VoiceOver ze środowiska SwiftUI — jedno miejsce
    /// dla listy (`onDelete`) i wiersza (etykieta „Usuń, …”), żeby się nie rozjechały.
    static func systemDeleteInFavoritesEditMode(voiceOverEnabled: Bool) -> Bool {
        current(for: .favorites).systemDeleteInEditMode(voiceOver: voiceOverRunning(voiceOverEnabled))
    }

    /// Czy VoiceOver działa — ze środowiska SwiftUI, a w teście interfejsu (Debug) także
    /// wymuszone zmienną `PROGRAMISTA_UI_JAK_VOICEOVER=1`.
    static func voiceOverRunning(_ environmentValue: Bool) -> Bool {
        #if DEBUG
        if environment[voiceOverKey] == "1" {
            return true
        }
        #endif
        return environmentValue
    }

    private static let environment = ProcessInfo.processInfo.environment
}

/// Funkcja wiersza, której drogi akcji wybiera `FavoriteActionsVariant` (krok 16b: ten sam
/// mechanizm dla ulubionych i przypomnień, bez powielania logiki).
enum RowActionsFeature {
    /// „Dodaj do ulubionych”, „Usuń z ulubionych” na wierszach stacji (krok 19).
    case favorites
    /// Opcje przypomnienia na wierszach programów i listy przypomnień (krok 16b).
    case reminders

    /// Zmienna testu interfejsu wymuszająca wariant (tylko konfiguracja Debug).
    var environmentKey: String {
        switch self {
        case .favorites: return FavoriteActionsVariant.environmentKey
        case .reminders: return "PROGRAMISTA_UI_WARIANT_PRZYPOMNIENIA"
        }
    }
}
