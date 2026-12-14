import XCTest

/// Menu Dane i Pomoc na atrapie (krok 10): „Aktualizuj dostawców”, „Wyczyść cache”,
/// formularz „Zgłoś błąd lub sugestię” z walidacją, „O programie” z licencją, polityką
/// prywatności i podglądem logu. Dla każdego ekranu transkrypt i audyt; ekrany kluczowe
/// także przy największym Dynamic Type i w trybie ciemnym.
///
/// Atrapa: sprawdzenie dostawców (także ręczne) odpowiada „Dostawcy są aktualni.”;
/// ścieżki plików z przykładowych odpowiedzi nie istnieją na symulatorze, więc podgląd
/// logu pokazuje błąd odczytu, a formularz po przygotowaniu zgłoszenia nie otwiera
/// arkusza udostępniania (arkusz sprawdza lista kontrolna na telefonie).
final class DataHelpScreensTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test01_updateProviders() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element("stacja:teleman/TVP-1"), "stacja TVP 1")
        openFromMenu(session, "Aktualizuj dostawców")
        let status = session.element("updateStatus")
        session.wait(status, "stan aktualizacji")
        session.waitForLabel(status, "label == %@", "Dostawcy są aktualni.")
        session.wait(session.element("paczka:tv"), "paczka Telewizja")
        session.checkScreen("aktualizuj-dostawcow-wynik")
        session.goBack()
        session.wait(session.element("stacja:teleman/TVP-1"), "powrót do Telewizji")
    }

    @MainActor
    func test02_clearCache() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element("stacja:teleman/TVP-1"), "stacja TVP 1")
        // Jak na desktopie: bez pytania i bez osobnego ekranu; wynik w ogłoszeniu,
        // lista stacji wczytuje się ponownie po cichu (z pominięciem cache).
        session.tap("moreMenu", "menu Więcej")
        let item = session.button("Wyczyść cache")
        if session.wait(item, "pozycja Wyczyść cache") {
            item.tap()
        }
        session.wait(session.element("stacja:teleman/TVP-1"), "stacja TVP 1 po wyczyszczeniu")
        session.checkScreen("wyczysc-cache-wynik")
    }

    @MainActor
    func test03_feedbackValidationAndPrepare() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element("stacja:teleman/TVP-1"), "stacja TVP 1")
        openFromMenu(session, "Zgłoś błąd lub sugestię")
        session.wait(session.element("feedbackIntro"), "opis formularza")
        session.checkScreen("zglos-blad-formularz")

        // Bez tytułu: „Tytuł jest wymagany.” (jak okno błędu desktopu).
        session.scrollAndTap("feedbackSend", "Wyślij")
        let message = session.element("validationMessage")
        session.wait(message, "komunikat walidacji")
        session.waitForLabel(message, "label == %@", "Tytuł jest wymagany.")
        session.checkScreen("zglos-blad-brak-tytulu")

        // Z tytułem, bez opisu: „Opis jest wymagany.”.
        let title = session.scrollTo("feedbackTitle", "pole Tytuł")
        title.tap()
        // Return w polu jednowierszowym chowa klawiaturę. Przy otwartej klawiaturze formularz
        // wraca do edytowanego pola po każdym przewinięciu i „Wyślij” był nieosiągalny
        // (pierwszy przebieg na macOS: 10 przewinięć bez skutku).
        title.typeText("Brak ramówki\n")
        session.scrollAndTap("feedbackSend", "Wyślij")
        session.waitForLabel(message, "label == %@", "Opis jest wymagany.")
        session.checkScreen("zglos-blad-brak-opisu")

        // Komplet: zgłoszenie przygotowane („Zgłoszenie gotowe do wysłania.”).
        let description = session.scrollTo("feedbackDescription", "pole Opis")
        description.tap()
        description.typeText("Pusta lista programów.")
        // W polu wielowierszowym Return dodaje nową linię, więc klawiaturę chowa Return
        // w polu Tytuł (leży tuż nad polem Opis; tytuł się nie zmienia).
        let titleAgain = session.scrollBackTo("feedbackTitle", "pole Tytuł")
        if titleAgain.exists {
            titleAgain.tap()
            titleAgain.typeText("\n")
        }
        session.scrollAndTap("feedbackSend", "Wyślij")
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: message)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 10), .completed, "komunikat walidacji znika")
        session.checkScreen("zglos-blad-gotowe")
    }

    @MainActor
    func test04_aboutWithLicensePrivacyAndLog() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element("stacja:teleman/TVP-1"), "stacja TVP 1")
        openFromMenu(session, "O programie")
        session.wait(session.element("screenHeading"), "nazwa aplikacji")
        session.wait(session.element("wersja:python"), "wersja Pythona z diagnostyki")
        session.checkScreen("o-programie")

        session.scrollAndTap("licenseRow", "licencja MIT")
        session.wait(session.labeled("MIT License"), "tekst licencji")
        session.checkScreen("o-programie-licencja")
        session.goBack()

        session.scrollAndTap("showLog", "Pokaż log")
        // Krok 27: 30 s zamiast 15 — na maszynie macos-26-intel (symulator x86_64, przebieg
        // 48802955909) komunikat pojawił się po ponad 15 s (transkrypt o-programie-log zgodny
        // chwilę później); w 48793062788 zdążył.
        session.wait(session.element("errorText"), "błąd odczytu logu z atrapy", timeout: 30)
        session.checkScreen("o-programie-log")
        session.goBack()

        session.scrollAndTap("privacyRow", "Polityka prywatności")
        session.wait(session.labeled("Kto odpowiada za aplikację"), "pierwsza sekcja polityki")
        session.checkScreen("o-programie-prywatnosc")
        session.goBack()
    }

    @MainActor
    func test05_largestDynamicType() {
        walkKeyScreens(AppSession(tab: "telewizja", largestText: true), suffix: "ax5")
    }

    @MainActor
    func test06_darkMode() {
        walkKeyScreens(AppSession(tab: "telewizja", dark: true), suffix: "ciemny")
    }

    /// Formularz zgłoszenia, „O programie” i „Aktualizuj dostawców”: zrzut i audyt.
    @MainActor
    private func walkKeyScreens(_ session: AppSession, suffix: String) {
        session.launch()
        session.scrollTo("stacja:teleman/TVP-1", "stacja TVP 1")

        openFromMenu(session, "Zgłoś błąd lub sugestię")
        session.wait(session.element("feedbackIntro"), "opis formularza")
        session.screenshot("zglos-blad-formularz-\(suffix)")
        session.audit("zglos-blad-formularz-\(suffix)")
        session.goBack()

        openFromMenu(session, "O programie")
        session.wait(session.element("screenHeading"), "nazwa aplikacji")
        session.screenshot("o-programie-\(suffix)")
        session.audit("o-programie-\(suffix)")

        // Krok 28 (przebieg na Macu): zrzut polityki prywatności z nagłówkiem „Dane zapisywane na urządzeniu” —
        // podstawa wyjątku „obcięty tekst” tego nagłówka (AuditExceptions+Pomoc.swift).
        // Przy największym tekście „O programie” ma 18 stron: 10 przewinięć to około 79%.
        let privacy = session.scrollTo("privacyRow", "Polityka prywatności", maxSwipes: 20)
        if privacy.exists {
            privacy.tap()
        }
        session.wait(session.labeled("Kto odpowiada za aplikację"), "pierwsza sekcja polityki")
        let dataHeading = session.labeled("Dane zapisywane na urządzeniu")
        var swipes = 0
        while !(dataHeading.exists && dataHeading.isHittable), swipes < 15 {
            session.app.swipeUp(velocity: .slow)
            swipes += 1
        }
        session.wait(dataHeading, "nagłówek „Dane zapisywane na urządzeniu” (po \(swipes) przewinięciach)", timeout: 3)
        // Jeszcze 300 pt przeciągnięciem bez rozpędu: przy największym tekście nagłówek ma kilka
        // wierszy, a pętla kończy się, gdy widać pierwszy — reszta jest wtedy pod paskiem zakładek.
        let start = session.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -300)))
        session.screenshot("o-programie-prywatnosc-\(suffix)")
        session.goBack()
        session.goBack()

        openFromMenu(session, "Aktualizuj dostawców")
        session.wait(session.element("updateStatus"), "stan aktualizacji")
        session.screenshot("aktualizuj-dostawcow-\(suffix)")
        session.audit("aktualizuj-dostawcow-\(suffix)")
    }

    /// Menu „Więcej” → pozycja.
    @MainActor
    private func openFromMenu(_ session: AppSession, _ title: String) {
        session.tap("moreMenu", "menu Więcej")
        let item = session.button(title)
        // Przy największym tekście menu jest dłuższe niż ekran, a dolnych pozycji
        // („Zgłoś błąd lub sugestię”, „O programie”) nie ma, dopóki menu się nie przewinie.
        _ = item.waitForExistence(timeout: 3)
        var swipes = 0
        while !(item.exists && item.isHittable), swipes < 4 {
            session.app.swipeUp()
            swipes += 1
        }
        if session.wait(item, "pozycja „\(title)” (po \(swipes) przewinięciach menu)") {
            item.tap()
        }
    }
}
