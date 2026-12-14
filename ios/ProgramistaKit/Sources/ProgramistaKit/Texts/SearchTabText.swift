import Foundation

/// Teksty zakładki Wyszukiwanie spoza `UIText` (teksty desktopu z `gui/search_tab.py` są
/// w `UIText`); „nowy” — dla iOS.
public enum SearchTabText {
    /// Desktop: etykieta „Szukaj:” przed polem frazy (bez dwukropka, jak inne etykiety).
    /// Pole i przycisk obok mają tę samą nazwę, jak na desktopie; VoiceOver i brajl
    /// rozróżniają je rolą („pole tekstowe”, „przycisk”).
    public static let queryField = "Szukaj"
    /// Nowy: dodatkowa nazwa pola dla Sterowania głosem („Stuknij Fraza”), bo „Szukaj” to
    /// także przycisk i zakładka.
    public static let queryVoiceAlias = "Fraza"

    /// Identyfikator pola wyboru typu (testy interfejsu): `typ-tv`, `typ-radio`…
    public static func kindIdentifier(_ kind: ContentKind) -> String {
        "typ-\(kind.rawValue)"
    }
}
