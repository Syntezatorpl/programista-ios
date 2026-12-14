import XCTest

/// Menu Dane i Pomoc na atrapie: „Aktualizuj dostawców”, „Wyczyść cache”, formularz „Zgłoś
/// błąd lub sugestię” z walidacją, „O programie” z licencją, polityką prywatności i podglądem
/// logu. Dla każdego ekranu transkrypt i audyt; ekrany kluczowe także przy największym Dynamic
/// Type i w trybie ciemnym. Stany, które różnią się od innego ekranu tylko treścią (wynik
/// „Wyczyść cache” — lista stacji jak `tv-wg-kanalow`, formularz po „Wyślij”), mają sam transkrypt.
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
        session.wait(session.element(Row.tvp1), "stacja TVP 1")
        session.openFromMenu("Aktualizuj dostawców")
        let status = session.element("updateStatus")
        session.wait(status, "stan aktualizacji")
        session.waitForLabel(status, "label == %@", "Dostawcy są aktualni.")
        session.wait(session.element("paczka:tv"), "paczka Telewizja")
        session.checkScreen("aktualizuj-dostawcow-wynik")
        session.goBack()
        session.wait(session.element(Row.tvp1), "powrót do Telewizji")
    }

    @MainActor
    func test02_clearCache() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element(Row.tvp1), "stacja TVP 1")
        // Jak na desktopie: bez pytania i bez osobnego ekranu; wynik w ogłoszeniu,
        // lista stacji wczytuje się ponownie po cichu (z pominięciem cache).
        session.openFromMenu("Wyczyść cache")
        session.wait(session.element(Row.tvp1), "stacja TVP 1 po wyczyszczeniu")
        session.checkTranscript("wyczysc-cache-wynik")
    }

    @MainActor
    func test03_feedbackValidationAndPrepare() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element(Row.tvp1), "stacja TVP 1")
        session.openFromMenu("Zgłoś błąd lub sugestię")
        session.wait(session.element("feedbackIntro"), "opis formularza")
        session.checkScreen("zglos-blad-formularz")

        // Bez tytułu: „Tytuł jest wymagany.” (jak okno błędu desktopu).
        session.scrollAndTap("feedbackSend", "Wyślij")
        let message = session.element("validationMessage")
        session.wait(message, "komunikat walidacji")
        session.waitForLabel(message, "label == %@", "Tytuł jest wymagany.")
        session.checkTranscript("zglos-blad-brak-tytulu")

        // Z tytułem, bez opisu: „Opis jest wymagany.”.
        let title = session.scrollTo("feedbackTitle", "pole Tytuł")
        title.tap()
        // Return w polu jednowierszowym chowa klawiaturę. Przy otwartej klawiaturze formularz
        // wraca do edytowanego pola po każdym przewinięciu i „Wyślij” jest nieosiągalny.
        title.typeText("Brak ramówki\n")
        session.scrollAndTap("feedbackSend", "Wyślij")
        session.waitForLabel(message, "label == %@", "Opis jest wymagany.")
        session.checkTranscript("zglos-blad-brak-opisu")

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
        session.checkTranscript("zglos-blad-gotowe")
    }

    @MainActor
    func test04_aboutWithLicensePrivacyAndLog() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element(Row.tvp1), "stacja TVP 1")
        session.openFromMenu("O programie")
        session.wait(session.element("screenHeading"), "nazwa aplikacji")
        session.wait(session.element("wersja:python"), "wersja Pythona z diagnostyki")
        session.checkScreen("o-programie")

        session.scrollAndTap("licenseRow", "licencja MIT")
        session.wait(session.labeled("MIT License"), "tekst licencji")
        session.checkScreen("o-programie-licencja")
        session.goBack()

        session.scrollAndTap("showLog", "Pokaż log")
        // 30 s: na symulatorze x86_64 komunikat pojawia się czasem po ponad 15 s.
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
        session.scrollTo(Row.tvp1, "stacja TVP 1")

        session.openFromMenu("Zgłoś błąd lub sugestię")
        session.wait(session.element("feedbackIntro"), "opis formularza")
        session.screenshot("zglos-blad-formularz-\(suffix)")
        session.audit("zglos-blad-formularz-\(suffix)")
        session.goBack()

        session.openFromMenu("O programie")
        session.wait(session.element("screenHeading"), "nazwa aplikacji")
        session.screenshot("o-programie-\(suffix)")
        session.audit("o-programie-\(suffix)")

        // Zrzut polityki prywatności z nagłówkiem „Dane zapisywane na urządzeniu” — podstawa
        // wyjątku „obcięty tekst” tego nagłówka (AuditExceptions+Pomoc.swift). Przy największym
        // tekście „O programie” ma 18 stron: 10 przewinięć to około 79%.
        let privacy = session.scrollTo("privacyRow", "Polityka prywatności", maxSwipes: 20)
        if privacy.exists {
            privacy.tap()
        }
        session.wait(session.labeled("Kto odpowiada za aplikację"), "pierwsza sekcja polityki")
        session.scrollTo(
            session.labeled("Dane zapisywane na urządzeniu"), "nagłówek „Dane zapisywane na urządzeniu”",
            maxSwipes: 15, velocity: .slow
        )
        // Przy największym tekście nagłówek ma kilka wierszy, a przewijanie kończy się, gdy widać
        // pierwszy — reszta jest wtedy pod paskiem zakładek.
        session.dragContentUp(by: 300)
        session.screenshot("o-programie-prywatnosc-\(suffix)")
        session.goBack()
        session.goBack()

        session.openFromMenu("Aktualizuj dostawców")
        session.wait(session.element("updateStatus"), "stan aktualizacji")
        session.screenshot("aktualizuj-dostawcow-\(suffix)")
        session.audit("aktualizuj-dostawcow-\(suffix)")
    }
}
