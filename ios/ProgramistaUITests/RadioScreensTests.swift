import XCTest

/// Zakładka Radio na atrapie (krok 7): oba widoki i wszystkie poziomy nawigacji,
/// ulubione przyciskiem przesunięcia (dla VoiceOver akcja niestandardowa). Transkrypt
/// i audyt każdego ekranu.
final class RadioScreensTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test01_byChannelDownToDetails() {
        let session = AppSession(tab: "radio")
        session.launch()
        let jedynka = session.element("stacja:polskieradio/jedynka")
        session.wait(jedynka, "Polskie Radio Jedynka")
        session.checkScreen("radio-wg-kanalow")

        session.performSwipeAction("Dodaj do ulubionych", on: "stacja:polskieradio/jedynka", "Polskie Radio Jedynka")
        session.waitForLabel(jedynka, "label == %@", "Polskie Radio Jedynka, ulubiona")
        session.performSwipeAction("Usuń z ulubionych", on: "stacja:polskieradio/jedynka", "Polskie Radio Jedynka, ulubiona")
        session.waitForLabel(jedynka, "label == %@", "Polskie Radio Jedynka")

        session.tap("stacja:polskieradio/jedynka", "Polskie Radio Jedynka")
        session.wait(session.element("dzien:2026-12-08"), "dzień dzisiejszy Jedynki")
        session.checkScreen("radio-stacja-dni")

        session.tap("dzien:2026-12-08", "dzień dzisiejszy")
        session.wait(session.element("program:06:00|Sygnały dnia|0"), "pierwsza audycja")
        session.checkScreen("radio-programy")

        session.tap("program:06:00|Sygnały dnia|0", "pierwsza audycja")
        let text = session.element("detailsText")
        session.wait(text, "opis audycji")
        session.waitForLabel(text, "label CONTAINS %@", "Pełny opis audycji")
        session.checkScreen("radio-szczegoly")
    }

    @MainActor
    func test02_byDay() {
        let session = AppSession(tab: "radio")
        session.launch()
        session.wait(session.element("stacja:polskieradio/jedynka"), "Polskie Radio Jedynka")
        session.chooseViewMode("wg dni")
        session.wait(session.element("dzien:2026-12-10"), "trzeci dzień radia")
        session.checkScreen("radio-wg-dni")

        session.tap("dzien:2026-12-10", "czwartek, 10 grudnia")
        session.wait(session.element("stacja:polskieradio/dwojka"), "Dwójka w dniu")
        session.checkScreen("radio-dzien-stacje")
    }
}
