import Foundation

/// Teksty zakładki Wyszukiwanie (krok 9). Teksty desktopu (`gui/search_tab.py`) są
/// w `UIText` i są tu tylko zebrane; „nowy” — dla iOS.
public enum SearchTabText {
    /// Desktop: etykieta „Szukaj:” przed polem frazy (bez dwukropka, jak inne etykiety).
    /// Krok 11: brzmienie oryginału zamiast „Fraza” z kroku 9 (VoiceOver czytał wtedy
    /// podpowiedź „Wpisz frazę”). Pole i przycisk obok mają tę samą nazwę, jak na desktopie;
    /// VoiceOver i brajl rozróżniają je rolą („pole tekstowe”, „przycisk”).
    public static let queryField = "Szukaj"
    /// Nowy: dodatkowa nazwa pola dla Sterowania głosem („Stuknij Fraza”), bo „Szukaj” to
    /// także przycisk i zakładka.
    public static let queryVoiceAlias = "Fraza"
    public static let searchButton = UIText.searchButton
    public static let kindsHeader = UIText.kindsGroup
    public static let hint = UIText.searchHint
    public static let showMore = UIText.showMore
    public static let searching = UIText.searching
    public static let loadingMore = AnnouncementTexts.loadingMoreResults
    /// Nowy: nagłówek listy stacji z wynikami i dni z wynikami.
    public static let stationsHeader = ShellText.stationsHeader
    public static let daysHeader = ShellText.daysHeader

    /// Identyfikator pola wyboru typu (testy interfejsu): `typ-tv`, `typ-radio`…
    public static func kindIdentifier(_ kind: ContentKind) -> String {
        "typ-\(kind.rawValue)"
    }
}
