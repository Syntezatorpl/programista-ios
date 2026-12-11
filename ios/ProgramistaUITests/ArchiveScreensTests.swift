import XCTest

/// Programy archiwalne na atrapie (krok 10): lata → miesiące → dni → stacje → programy →
/// szczegóły, otwierane z menu „Więcej”. Dla każdego ekranu transkrypt dostępności
/// i audyt; ekrany kluczowe także przy największym Dynamic Type i w trybie ciemnym
/// (zrzuty w artefakcie `zrzuty/`). Dane z przykładowych odpowiedzi: lata 1996 i 1995,
/// marzec 1995, 1 marca 1995, TVP 1.
final class ArchiveScreensTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test01_yearsDownToDetails() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        openArchive(session)
        session.checkScreen("archiwum-lata")

        session.tap("rok:1995", "rok 1995")
        session.wait(session.element("miesiac:1995-03"), "marzec 1995")
        session.checkScreen("archiwum-miesiace")

        session.tap("miesiac:1995-03", "marzec 1995")
        session.wait(session.element("dzien:1995-03-01"), "1 marca 1995")
        session.checkScreen("archiwum-dni")

        session.tap("dzien:1995-03-01", "1 marca 1995")
        session.wait(session.element("stacja:fandom-archive/TVP 1"), "TVP 1 w archiwum")
        session.checkScreen("archiwum-stacje")

        session.tap("stacja:fandom-archive/TVP 1", "TVP 1 w archiwum")
        session.wait(session.element("program:16:00|Teleranek|0"), "pierwszy program archiwalny")
        session.checkScreen("archiwum-programy")

        session.tap("program:16:00|Teleranek|0", "Teleranek")
        let text = session.element("detailsText")
        session.wait(text, "opis programu archiwalnego")
        session.waitForLabel(text, "label CONTAINS %@", "Teleranek")
        session.checkScreen("archiwum-szczegoly")

        // Powrót: lista programów, potem stacje i dni z pamięci modelu (bez ponownego
        // wczytania — transkrypt po powrocie nie ma nowych ogłoszeń).
        session.goBack()
        session.wait(session.element("program:16:00|Teleranek|0"), "lista programów po powrocie")
        session.goBack()
        session.wait(session.element("stacja:fandom-archive/TVP 1"), "stacje po powrocie")
        session.goBack()
        session.wait(session.element("dzien:1995-03-01"), "dni po powrocie")
    }

    @MainActor
    func test02_largestDynamicType() {
        walkKeyScreens(AppSession(tab: "telewizja", largestText: true), suffix: "ax5")
    }

    @MainActor
    func test03_darkMode() {
        walkKeyScreens(AppSession(tab: "telewizja", dark: true), suffix: "ciemny")
    }

    /// Lata i programy: zrzut i audyt. Przy AX5 wiersze bywają poniżej ekranu (lista
    /// leniwa), więc test do nich przewija.
    @MainActor
    private func walkKeyScreens(_ session: AppSession, suffix: String) {
        session.launch()
        openArchive(session)
        session.screenshot("archiwum-lata-\(suffix)")
        session.audit("archiwum-lata-\(suffix)")

        session.scrollAndTap("rok:1995", "rok 1995")
        session.scrollAndTap("miesiac:1995-03", "marzec 1995")
        session.scrollAndTap("dzien:1995-03-01", "1 marca 1995")
        session.scrollAndTap("stacja:fandom-archive/TVP 1", "TVP 1 w archiwum")
        session.scrollTo("program:16:00|Teleranek|0", "pierwszy program archiwalny")
        session.screenshot("archiwum-programy-\(suffix)")
        session.audit("archiwum-programy-\(suffix)")
    }

    /// Telewizja → menu „Więcej” → „Programy archiwalne” → lata.
    @MainActor
    private func openArchive(_ session: AppSession) {
        // Przy największym tekście wiersz TVP 1 leży za ekranem (lista leniwa).
        session.scrollTo("stacja:teleman/TVP-1", "stacja TVP 1")
        session.tap("moreMenu", "menu Więcej")
        let item = session.button("Programy archiwalne")
        if session.wait(item, "pozycja Programy archiwalne") {
            item.tap()
        }
        session.wait(session.element("archiveHint"), "podpowiedź archiwum")
        session.scrollTo("rok:1996", "rok 1996")
    }
}
