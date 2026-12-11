import XCTest

/// „Teraz w TV” na atrapie (krok 8): sekcje „Teraz” i „Za chwilę” z nagłówkami z liczbą
/// programów, licznik z mostu, wejście w szczegóły, odświeżanie przyciskiem i pociągnięciem.
/// Dla każdego ekranu transkrypt i audyt; ekran listy także przy największym Dynamic Type
/// i w trybie ciemnym.
///
/// Nie ma tu stanu błędu i pustej listy: atrapa ma warianty tylko dla list stacji i dni
/// (`UITestScenario`, plik wspólny). Teksty i logikę tych stanów sprawdzają testy pakietu
/// (`TelevisionInterfaceTests`), a widok używa tych samych elementów co błąd listy
/// programów z kroku 7 (`errorText`, `retryButton`).
final class NowTvScreensTests: XCTestCase {
    static let wiadomosci = "teraz:teleman/TVP-1|19:30|Wiadomości|0"

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test01_sectionsAndDetails() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element("stacja:teleman/TVP-1"), "stacja TVP 1")
        session.tap("nowTvLink", "Teraz w TV")
        session.wait(session.element("teraz:naglowek-teraz"), "nagłówek Teraz")
        session.wait(session.element(Self.wiadomosci), "Wiadomości w TVP 1")
        session.wait(session.element("teraz:naglowek-za-chwile"), "nagłówek Za chwilę")
        let status = session.element("nowTvStatus")
        if session.wait(status, "licznik programów") {
            session.waitForLabel(status, "label == %@", "Załadowano programy: 3. Emitowane teraz: 2.")
        }
        session.checkScreen("teraz-w-tv")

        session.tap(Self.wiadomosci, "Wiadomości w TVP 1")
        let text = session.element("detailsText")
        session.wait(text, "opis programu")
        session.waitForLabel(text, "label CONTAINS %@", "Najważniejsze wydarzenia dnia.")
        session.checkScreen("teraz-w-tv-szczegoly")

        // Powrót: lista bez ponownego wczytania, wiersz nadal jest.
        session.goBack()
        session.wait(session.element(Self.wiadomosci), "lista po powrocie ze szczegółów")
    }

    @MainActor
    func test02_refreshButtonAndPullToRefresh() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.tap("nowTvLink", "Teraz w TV")
        let row = session.element(Self.wiadomosci)
        session.wait(row, "Wiadomości w TVP 1")

        session.tap("refreshButton", "przycisk Odśwież")
        session.wait(row, "lista po przycisku Odśwież")

        // Pociągnięcie w dół (odpowiednik przycisku Odśwież).
        session.element("nowTvDescription").swipeDown()
        session.wait(row, "lista po pociągnięciu w dół")
        let status = session.element("nowTvStatus")
        if session.wait(status, "licznik po odświeżeniu") {
            session.waitForLabel(status, "label == %@", "Załadowano programy: 3. Emitowane teraz: 2.")
        }
    }

    @MainActor
    func test03_largestDynamicType() {
        walkKeyScreen(AppSession(tab: "telewizja", largestText: true), suffix: "ax5")
    }

    @MainActor
    func test04_darkMode() {
        walkKeyScreen(AppSession(tab: "telewizja", dark: true), suffix: "ciemny")
    }

    @MainActor
    private func walkKeyScreen(_ session: AppSession, suffix: String) {
        session.launch()
        session.wait(session.element("viewModePicker"), "wybór widoku")
        session.scrollAndTap("nowTvLink", "Teraz w TV")
        session.wait(session.element("nowTvDescription"), "opis ekranu Teraz w TV")
        session.scrollTo(Self.wiadomosci, "Wiadomości w TVP 1")
        session.screenshot("teraz-w-tv-\(suffix)")
        session.audit("teraz-w-tv-\(suffix)")
    }
}
