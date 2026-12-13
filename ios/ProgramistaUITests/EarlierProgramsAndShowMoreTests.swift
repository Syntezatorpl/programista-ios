import XCTest

/// Krok 20 — trzeci test na iPhonie (2026-12-10).
///
/// Część E (Szukaj, „Pokaż więcej”): druga strona wyników dokłada 20 nowych stacji
/// (atrapa `szukaj-nowe-stacje`) — ogłoszenie mówi, ile stacji doszło, wiersze mają liczbę
/// wyników, a nowe wiersze na końcu dłuższej niż ekran listy są osiągalne przewijaniem
/// (jak przesunięcie trzema palcami) i dają się otworzyć.
///
/// Część F (sugestia właściciela, rozszerzenie spoza wersji desktop): „Pokaż wcześniejsze
/// programy” na dzisiejszej liście TVP 1 (atrapa `wczesniejsze-programy` — dzień ucięty jak na
/// Teleman.pl): przycisk na górze listy, po użyciu wcześniejszy program nad dotychczasowymi,
/// ogłoszenie z liczbą, przycisk znika, stan zostaje po „Odśwież”; program, który trwa — bez
/// opcji przypomnienia.
final class EarlierProgramsAndShowMoreTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test01_showMoreAddsReachableStations() {
        let session = AppSession(tab: "szukaj", scenario: "szukaj-nowe-stacje")
        session.launch()
        session.searchFor("wiadomości")
        let info = session.element("wynik:tv/teleman/TVP-Info")
        session.scrollTo("wynik:tv/teleman/TVP-Info", "TVP Info")
        session.waitForLabel(info, "label == %@", "TVP Info, 96 wyników")
        // Krok 28 (przebieg na Macu): wolne przewijanie. W pełnych przebiegach na symulatorze x86_64
        // (lokalny Mac z Intelem, 2026-12-13, 36 minut po starcie testów, i GitHub 48849052129)
        // test nie znalazł „Pokaż więcej”: hierarchia z chwili błędu pokazuje listę na samej górze
        // (0%), a przycisk tuż pod widocznym obszarem — zwykłe przewinięcia minęły go. Osobno test
        // przechodzi także bez tej zmiany; wolne przewinięcie zmniejsza ryzyko przeskoczenia.
        session.scrollBackTo("showMoreButton", "Pokaż więcej", velocity: .slow).tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: session.element("showMoreButton"))
        XCTWaiter().wait(for: [gone], timeout: 10)
        let lines = session.transcriptLines("krok20-szukaj-nowe-stacje", containing: ["Dodano", "Kanał 01", "Kanał 20"])
        print("PROGRAMISTA-SZUKAJ po „Pokaż więcej”: \(lines)")
        XCTAssertTrue(lines.contains("- Dodano 24 wyniki. Razem: 124. Nowe stacje: 20."), "ogłoszenie z liczbą nowych stacji: \(lines)")
        XCTAssertTrue(lines.contains { $0.contains("Kanał 20, 1 wynik — przycisk") }, "ostatnia nowa stacja w transkrypcie (osiągalna dla VoiceOver)")
        // Nowe wiersze na końcu długiej listy: przewinięcie do ostatniego i otwarcie.
        let last = session.scrollTo("wynik:tv/teleman/Kanal-20", "Kanał 20 — ostatnia nowa stacja", maxSwipes: 20)
        XCTAssertTrue(last.isHittable, "Kanał 20 na ekranie po przewinięciu")
        session.waitForLabel(info, "label == %@", "TVP Info, 100 wyników")
        last.tap()
        XCTAssertTrue(session.element("dzien:2026-12-08").waitForExistence(timeout: 10), "dni nowej stacji")
    }

    @MainActor
    func test02_earlierProgramsOnTodaysList() {
        let session = AppSession(tab: "telewizja", scenario: "wczesniejsze-programy")
        session.launch()
        session.tap("stacja:teleman/TVP-1", "stacja TVP 1")
        session.tap("dzien:2026-12-08", "dzień dzisiejszy TVP 1")
        let button = session.element("earlierProgramsButton")
        guard session.wait(button, "„Pokaż wcześniejsze programy”") else { return }
        XCTAssertEqual(button.label, "Pokaż wcześniejsze programy")
        let kawa = session.element("program:06:00|Kawa czy herbata?|0")
        XCTAssertFalse(kawa.exists, "ucięta lista zaczyna się od Wiadomości")
        XCTAssertLessThan(button.frame.minY, session.element(AppSession.wiadomosciRow).frame.minY, "przycisk nad programami")
        session.checkScreen("tv-programy-wczesniejsze")

        button.tap()
        session.wait(kawa, "wcześniejszy program „Kawa czy herbata?”")
        session.waitUntilGone(button, "przycisk po użyciu")
        XCTAssertLessThan(kawa.frame.minY, session.element(AppSession.wiadomosciRow).frame.minY, "wcześniejszy program nad dotychczasowymi")
        let lines = session.transcriptLines("krok20-po-wczesniejszych", containing: ["Wczytano wcześniejsze programy"])
        XCTAssertTrue(lines.contains("- Wczytano wcześniejsze programy: 1."), "ogłoszenie z liczbą: \(lines)")
        // „Odśwież” w pasku: wcześniejsze programy zostają.
        session.tap("refreshButton", "Odśwież")
        XCTAssertTrue(kawa.waitForExistence(timeout: 10), "wcześniejszy program po „Odśwież”")
        XCTAssertFalse(button.waitForExistence(timeout: 3), "po „Odśwież” bez przycisku")

        // Na końcu (przytrzymanie wiersza bez menu kontekstowego może otworzyć szczegóły —
        // przebieg 28): program, który trwa (06:00–19:30, „teraz” 19:00) — bez opcji przypomnienia.
        kawa.press(forDuration: 1.2)
        XCTAssertFalse(session.button("Przypomnij 15 minut przed").waitForExistence(timeout: 3), "program trwa — bez opcji")
    }
}
