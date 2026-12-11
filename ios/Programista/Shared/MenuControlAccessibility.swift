import SwiftUI

/// Krok 18, część B — punkt 11 testu na telefonie (2026-12-09, iOS 27): VoiceOver czyta
/// „Widok: Wg kanałów, przycisk przycisk” i „Więcej Przycisk, Przycisk.”, a systemowy przycisk
/// z menu w aplikacji Pliki — „Więcej, przycisk.”. Obie kontrolki to zwykłe kontrolki SwiftUI
/// („Widok” — `Picker` w stylu `.menu`, „Więcej” — `Menu`), bez dodanych cech.
///
/// Warianty reprezentacji dostępności kontrolki z menu. Każdy zachowuje sterowanie SwiftUI
/// (stuknięcie i stuknięcie dwukrotne VoiceOver otwierają menu); `accessibilityElement(children:
/// .ignore)` z kroku 17 i `.combine` z kroku 18 odpadły — psuły otwieranie menu stuknięciem
/// (dziennik, „Krok 17”, punkt G, i „Krok 18”).
/// Który wariant jest na której kontrolce — `MenuControlKind.applied`; testy interfejsu mogą
/// wybrać inny zmiennymi środowiska (tylko konfiguracja Debug), żeby porównać warianty
/// w jednym przebiegu (`SportChannelScreensTests`).
enum MenuControlVariant: String, CaseIterable {
    /// Bez zmian.
    case standard = "standardowy"
    /// Bez publicznej cechy przycisku (`accessibilityRemoveTraits(.isButton)`): zostaje
    /// niepubliczna cecha przycisku z menu (nr 40), którą `Menu` SwiftUI ma obok cechy
    /// przycisku. Przebieg 17 (krok 18): na „Więcej” cechy 0x10000000001 → 0x10000000000,
    /// menu otwiera stuknięcie i aktywacja jak VoiceOver; na „Widok” bez skutku — w liście
    /// to platformowy `UIButton` z menu (`UIKitIconPreferringButton`), do którego ten
    /// modyfikator nie dociera.
    case withoutButtonTrait = "bez-cechy-przycisku"
    // Odrzucony w przebiegu 17: `accessibilityElement(children: .combine)` — na „Widok”
    // etykieta „Widok, wg kanałów, wg kanałów”, obie cechy (0x10000000001), rama całego
    // wiersza (343×74 pt), a stuknięcie w jej środek nie otwiera menu.
}

/// Kontrolka z menu, której dotyczy wariant.
enum MenuControlKind {
    /// „Widok” (wybór widoku w Telewizji, Radiu, udogodnieniach, Ulubionych i Szukaj).
    case viewPicker
    /// „Więcej” w pasku nawigacji każdego ekranu.
    case moreMenu
    /// Krok 20: pozostałe wybory z menu (`ChoiceMenu`) — „Odstęp” w arkuszu „Przypomnienie”
    /// i w „Ustawieniach powiadomień”, „Kategoria” i „Plik logu” w formularzu zgłoszenia.
    case choice

    /// Wariant w aplikacji. Krok 18: „Więcej” bez publicznej cechy przycisku — właściciel
    /// potwierdził na iPhonie „Więcej, przycisk” (2026-12-10). Krok 19: „Widok” jest już
    /// `Menu` SwiftUI (`ViewModeMenu`), więc ten sam wariant (dziennik, „Krok 19”).
    var applied: MenuControlVariant {
        switch self {
        case .viewPicker: return .withoutButtonTrait
        case .moreMenu: return .withoutButtonTrait
        case .choice: return .withoutButtonTrait
        }
    }

    /// Zmienna środowiska testu interfejsu z innym wariantem.
    var environmentKey: String {
        switch self {
        case .viewPicker: return "PROGRAMISTA_UI_WARIANT_WIDOK"
        case .moreMenu: return "PROGRAMISTA_UI_WARIANT_WIECEJ"
        case .choice: return "PROGRAMISTA_UI_WARIANT_WYBOR"
        }
    }

    var variant: MenuControlVariant {
        #if DEBUG
        if let raw = Self.environment[environmentKey], let variant = MenuControlVariant(rawValue: raw) {
            return variant
        }
        #endif
        return applied
    }

    private static let environment = ProcessInfo.processInfo.environment
}

private struct MenuControlAccessibility: ViewModifier {
    let kind: MenuControlKind

    @ViewBuilder
    func body(content: Content) -> some View {
        switch kind.variant {
        case .standard:
            content
        case .withoutButtonTrait:
            content.accessibilityRemoveTraits(.isButton)
        }
    }
}

extension View {
    /// Reprezentacja dostępności kontrolki z menu (krok 18, część B). Stosować przed
    /// `accessibilityIdentifier`, żeby identyfikator miał element wynikowy.
    func menuControlAccessibility(_ kind: MenuControlKind) -> some View {
        modifier(MenuControlAccessibility(kind: kind))
    }
}
