import SwiftUI

extension View {
    /// Kontrolka z menu (`Menu` SwiftUI: „Więcej”, „Widok” i inne wybory z `ChoiceMenu`) bez
    /// publicznej cechy przycisku. `Menu` ma obok niej niepubliczną cechę przycisku z menu
    /// i VoiceOver czytałby „Więcej, przycisk, przycisk”; bez publicznej cechy mówi „przycisk” raz,
    /// a stuknięcie i stuknięcie dwukrotne VoiceOver nadal otwierają menu. Stosować przed
    /// `accessibilityIdentifier`, żeby identyfikator miał element wynikowy.
    func menuControlAccessibility() -> some View {
        accessibilityRemoveTraits(.isButton)
    }
}
