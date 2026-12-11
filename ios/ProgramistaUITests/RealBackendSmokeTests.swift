import XCTest

/// Aplikacja z prawdziwym zapleczem Pythona (bez atrapy): Telewizja i Radio w obu
/// widokach na żywych danych. Dane zależą od serwisów, więc bez transkryptów; błąd
/// serwisu ma być czytelnym komunikatem w treści ekranu, a nie awarią aplikacji.
final class RealBackendSmokeTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test01_televisionAndRadioWithPython() {
        let session = AppSession(mock: false, tab: "telewizja")
        let launched = Date()
        session.launch()

        let anyStation = session.app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "stacja:")).firstMatch
        let anyDay = session.app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "dzien:")).firstMatch
        let error = session.element("errorText")

        let tvLoaded = anyStation.waitForExistence(timeout: 150)
        print(String(format: "PROGRAMISTA-METRYKA ui_tv_stacje_s=%.3f", Date().timeIntervalSince(launched)))
        if !tvLoaded {
            XCTFail("Brak stacji TV z Pythona; błąd na ekranie: \(error.exists ? error.label : "brak")")
            print(session.app.debugDescription)
            return
        }
        print("PROGRAMISTA-UI-TV pierwsza stacja: \(anyStation.label)")

        session.chooseViewMode("wg dni")
        if session.wait(anyDay, "dni TV z Pythona", timeout: 60) {
            print("PROGRAMISTA-UI-TV pierwszy dzień: \(anyDay.label)")
            XCTAssertTrue(anyDay.label.hasPrefix("Dziś, "), anyDay.label)
            anyDay.tap()
            if session.wait(anyStation, "stacje dnia z Pythona", timeout: 60) {
                print("PROGRAMISTA-UI-TV stacje dnia: pierwsza \(anyStation.label)")
            }
            session.goBack()
        }

        session.selectTab("Radio", index: 2)
        let radioStarted = Date()
        if session.wait(anyStation, "stacje radiowe z Pythona", timeout: 90) {
            print(String(format: "PROGRAMISTA-METRYKA ui_radio_stacje_s=%.3f", Date().timeIntervalSince(radioStarted)))
            print("PROGRAMISTA-UI-RADIO pierwsza stacja: \(anyStation.label)")
            anyStation.tap()
            let dayOrError = session.app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@ OR identifier == %@", "dzien:", "errorText")).firstMatch
            if session.wait(dayOrError, "dni stacji radiowej albo komunikat błędu serwisu", timeout: 60) {
                print("PROGRAMISTA-UI-RADIO dni stacji: \(dayOrError.identifier) „\(dayOrError.label)”")
            }
        }
        session.screenshot("prawdziwy-python-radio")
    }
}
