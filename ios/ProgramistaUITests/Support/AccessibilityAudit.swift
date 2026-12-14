import XCTest

/// Wyjątek od automatycznego audytu dostępności. Każdy musi mieć uzasadnienie
/// (CLAUDE.md, „Weryfikacja bez Maca”); wypisywany jest w logu przebiegu
/// (`PROGRAMISTA-AUDYT-WYJATEK id=[…]`) i opisany w `docs/ios/interfejs.md`. Podsumowanie
/// przebiegu liczy użycia każdego identyfikatora — wyjątek, który nie działa w kolejnych
/// pełnych przebiegach, można usunąć.
struct AuditException {
    /// Identyfikator w logu: grupa i etykieta albo krótki opis.
    let id: String
    /// Gdzie leży element, którego dotyczy uwaga.
    enum Region {
        /// Dowolne miejsce.
        case anywhere
        /// Systemowy pasek nawigacji (tytuł, przyciski, pole wyszukiwania).
        case navigationBar
        /// Element zachodzi na pływający pasek zakładek (iOS 26) albo leży do 40 pt nad nim
        /// (dolna strefa systemowego wygaszania treści; zrzut `udogodnienia-analiza-ciemny`
        /// pokazuje wygaszanie około 40 pt nad paskiem).
        case overTabBar
        /// Element pod paskiem nawigacji (przewinięty pod niego) albo do 24 pt poniżej
        /// jego dolnej krawędzi (górna strefa wygaszania treści).
        case belowNavigationBar
        /// Audyt nie wskazał elementu (brak elementu i ramy w uwadze).
        case noElement
    }

    /// Rodzaj uwagi audytu.
    let type: XCUIAccessibilityAuditType
    let region: Region
    /// Ekrany, których dotyczy (puste — wszystkie).
    var screens: [String] = []
    /// Etykieta elementu (dokładnie); `nil` — dowolny element.
    var elementLabel: String?
    /// Fragment krótkiego opisu uwagi (`compactDescription`), np. „partially unsupported”;
    /// `nil` — dowolny opis.
    var detail: String?
    let reason: String

    func matches(
        type issueType: XCUIAccessibilityAuditType, screen: String, label: String?, frame: CGRect?,
        description: String, bars: AuditBars
    ) -> Bool {
        guard issueType == type else { return false }
        if !screens.isEmpty, !screens.contains(screen) { return false }
        if let elementLabel, elementLabel != label { return false }
        if let detail, !description.contains(detail) { return false }
        switch region {
        case .anywhere:
            return true
        case .navigationBar:
            guard let frame, !bars.navigationBar.isNull else { return false }
            return bars.navigationBar.insetBy(dx: -1, dy: -1).contains(CGPoint(x: frame.midX, y: frame.midY))
        case .overTabBar:
            guard let frame, !bars.tabBar.isNull else { return false }
            return frame.maxY >= bars.tabBar.minY - 40
        case .belowNavigationBar:
            guard let frame, let top = bars.topEdge else { return false }
            return frame.minY <= top + 24
        case .noElement:
            return label == nil && frame == nil
        }
    }
}

/// Położenie systemowych pasków w chwili audytu.
struct AuditBars {
    let navigationBar: CGRect
    let tabBar: CGRect
    /// Dolna krawędź górnej części ekranu: pasek nawigacji albo pole wyszukiwania pod nim.
    let topEdge: CGFloat?
}

/// Lista wyjątków od audytu. Wyjątki ekranów jednej funkcji są w osobnych plikach
/// (`AuditExceptions+<Funkcja>.swift`, `extension AuditExceptions { static let … }`)
/// i dołączone do `all` — patrz docs/ios/interfejs.md.
enum AuditExceptions {
    static let shell: [AuditException] = [
        AuditException(
            id: "pasek-zakladek: kontrast",
            type: .contrast, region: .overTabBar,
            reason: "Wiersz przykryty pływającym paskiem zakładek iOS 26 albo leżący tuż nad nim, w dolnej strefie systemowego wygaszania treści (scroll edge effect): audyt mierzy kontrast tekstu na tle rozmycia. Ten sam wiersz wyżej na ekranie nie jest zgłaszany; VoiceOver przewija listę tak, żeby czytany wiersz był widoczny."
        ),
        AuditException(
            id: "pasek-zakladek: kontrast bez elementu",
            type: .contrast, region: .noElement,
            reason: "Uwaga o kontraście bez wskazanego elementu: pojawia się tylko na ekranach, których lista sięga pod pływający pasek zakładek (długie listy Telewizji, AX5), i dotyczy tekstu przykrytego rozmyciem paska, którego audyt nie umie przypisać do elementu. Uwagi o kontraście elementów aplikacji zawsze mają wskazany element i nie są tym wyjątkiem objęte."
        ),
        AuditException(
            id: "pod-paskiem-nawigacji: kontrast",
            type: .contrast, region: .belowNavigationBar,
            reason: "Element przewinięty pod pasek nawigacji albo leżący tuż pod nim, w górnej strefie systemowego wygaszania treści iOS 26 (scroll edge effect): audyt mierzy kontrast na tle przejścia. Ten sam nagłówek w środku ekranu (np. „Stacje” na ekranie Telewizji) audyt przechodzi bez uwag."
        ),
        AuditException(
            id: "pasek-nawigacji: kontrast",
            type: .contrast, region: .navigationBar,
            reason: "Przyciski i tytuł systemowego paska nawigacji (Liquid Glass): kolor tekstu dobiera iOS do treści przewijanej pod paskiem; aplikacja nie ustawia ich koloru."
        ),
        AuditException(
            id: "pasek-nawigacji: Dynamic Type",
            type: .dynamicType, region: .navigationBar,
            reason: "Systemowy pasek nawigacji (tytuł, przyciski „Odśwież” i „Więcej”) nie powiększa tekstu z Dynamic Type; przy dużym tekście iOS pokazuje element w powiększeniu (Large Content Viewer) po przytrzymaniu palca. VoiceOver czyta pełne nazwy. Te same polecenia są w menu „Więcej” i w treści ekranu (pociągnięcie w dół)."
        ),
        AuditException(
            id: "pasek-nawigacji: obcięty tytuł",
            type: .textClipped, region: .navigationBar,
            reason: "Tytuł w systemowym pasku nawigacji iOS skraca przy dużym tekście; VoiceOver czyta tytuł w całości, a przytrzymanie palca pokazuje go w powiększeniu (Large Content Viewer)."
        ),
        AuditException(
            id: "pasek-nawigacji: Wymaż tekst",
            type: .hitRegion, region: .navigationBar, elementLabel: "Wymaż tekst",
            reason: "Systemowy przycisk czyszczenia pola wyszukiwania (UISearchTextField); jego rozmiar ustala iOS. Filtr można też wyczyścić przyciskiem zamknięcia wyszukiwania albo klawiszem usuwania."
        ),
    ] + nearTabBar(
        "tv-blad-listy", "Spróbuj ponownie", screens: ["tv-blad-listy"], types: [.dynamicType],
        reason: "Ten sam przycisk (`RetryButton`, tekst z czcionką systemową) na ekranie błędu listy programów, wyżej na ekranie, przechodzi audyt Dynamic Type bez uwag. Tutaj leży nisko, więc przy powiększaniu tekstu przez audyt wchodzi pod pływający pasek zakładek i nie da się go zmierzyć w całości. Przy największym tekście lista przewija się normalnie."
    )

    static var all: [AuditException] {
        shell
            + favorites
            + nowTv
            + accessibilityTab
            + earlierDays
            + search
            + help
            + reminders
    }
}

/// Audyt ekranu z powtórzeniem: uwaga liczy się (test nie przechodzi) tylko wtedy, gdy jest
/// powtarzalna. Po uwadze nieobjętej wyjątkiem test czeka, aż ekran się ustabilizuje, i powtarza
/// audyt (najwyżej `maxRepeats` razy); błędem jest uwaga (rodzaj + element), która wraca
/// w każdej próbie. Pozostałe są wypisywane jako `PROGRAMISTA-AUDYT-NIEPOWTARZALNA`
/// i liczone w `PROGRAMISTA-AUDYT-WYNIK` (`niepowtarzalne=`), żeby było je widać.
///
/// Powód: uwagi Dynamic Type „partially unsupported” pojawiają się losowo, w każdym przebiegu
/// na innych elementach, które w innych audytach tego samego przebiegu przechodzą.
/// Nie ma wyjątków zbiorczych dla ekranów `-ax5`/`-ciemny` ani dla całego rodzaju uwag.
///
/// Rodzaje uwag zależą od wariantu ekranu (`types`): wariant ciemny różni się od jasnego tylko
/// kolorami, więc sprawdza tylko kontrast; wariant z największym tekstem — wszystko poza
/// kontrastem (kolory te same co w zwykłym rozmiarze). Zwykły wariant sprawdza wszystko.
@MainActor
enum AccessibilityAudit {
    /// Najwięcej powtórzeń audytu ekranu (razem najwyżej 3 próby).
    static let maxRepeats = 2
    /// Najdłuższe czekanie na ustabilizowanie ekranu przed powtórzeniem audytu.
    static let settleTimeout: TimeInterval = 8

    /// Rodzaje uwag audytu dla wariantu ekranu.
    static func types(dark: Bool, largestText: Bool) -> XCUIAccessibilityAuditType {
        if dark { return .contrast }
        if largestText { return XCUIAccessibilityAuditType.all.subtracting(.contrast) }
        return .all
    }

    static func run(
        app: XCUIApplication, screen: String, types: XCUIAccessibilityAuditType, file: StaticString, line: UInt
    ) {
        var findings: [String: AuditFinding] = [:]
        var order: [String] = []
        var repeating: Set<String>?
        var excused = 0
        var attempts = 0
        for attempt in 1...(1 + maxRepeats) {
            if attempt > 1 {
                waitForStableScreen(app, screen: screen)
            }
            guard let result = perform(
                app: app, screen: screen, types: types, logExceptions: attempt == 1, file: file, line: line
            ) else {
                break
            }
            attempts = attempt
            if attempt == 1 {
                excused = result.excused
            }
            for key in result.keys {
                if findings[key] == nil {
                    findings[key] = AuditFinding(summary: result.summaries[key] ?? key)
                    order.append(key)
                }
                findings[key]?.attempts += 1
            }
            let keys = Set(result.keys)
            let stillRepeating = repeating.map { $0.intersection(keys) } ?? keys
            repeating = stillRepeating
            if stillRepeating.isEmpty {
                break
            }
            print("PROGRAMISTA-AUDYT-POWTORKA ekran=\(screen) próba \(attempt): uwagi bez wyjątku \(keys.count), w każdej dotychczasowej próbie \(stillRepeating.count)")
        }
        let persistent = repeating ?? []
        for key in order {
            guard let finding = findings[key] else { continue }
            if persistent.contains(key) {
                print("PROGRAMISTA-AUDYT \(finding.summary) | w próbach: \(finding.attempts) z \(attempts)")
                XCTFail("Audyt dostępności „\(screen)”: uwaga powtarzalna (\(finding.attempts) z \(attempts) prób): \(finding.summary)", file: file, line: line)
            } else {
                print("PROGRAMISTA-AUDYT-NIEPOWTARZALNA \(finding.summary) | w próbach: \(finding.attempts) z \(attempts) — odrzucona, bo nie wróciła w każdej próbie")
            }
        }
        print("PROGRAMISTA-AUDYT-WYNIK ekran=\(screen) uwagi=\(persistent.count) wyjatki=\(excused) niepowtarzalne=\(order.count - persistent.count) proby=\(attempts)")
    }

    /// Jedna próba audytu. Wszystkie uwagi są obsłużone tutaj (procedura zwraca `true`),
    /// a o błędzie testu decyduje `run` po porównaniu prób. `nil` — audyt się nie wykonał.
    private static func perform(
        app: XCUIApplication, screen: String, types: XCUIAccessibilityAuditType, logExceptions: Bool,
        file: StaticString, line: UInt
    ) -> AuditAttempt? {
        let bars = currentBars(app)
        let collector = AuditCollector()
        do {
            try app.performAccessibilityAudit(for: types) { issue in
                // Element uwagi odczytany raz, jedną migawką: każda właściwość (`label`,
                // `frame`, `elementType`) osobno szuka elementu od nowa, a element, którego nie
                // ma w drzewie XCUITest, za każdym razem z dwiema powtórkami (około 2 s).
                let snapshot = issue.element.flatMap { try? $0.snapshot() }
                let label = snapshot?.label
                let frame = snapshot?.frame
                let description = "\(issue.compactDescription) | \(issue.detailedDescription)"
                let element = snapshot.map { "\($0.elementType.rawValue) „\($0.label)”" } ?? "-"
                let summary = "ekran=\(screen) typ=\(name(of: issue.auditType)) element=\(element) rama=\(frame.map { "\(Int($0.minX)),\(Int($0.minY)),\(Int($0.width))x\(Int($0.height))" } ?? "-")\(position(of: frame, type: issue.auditType, bars: bars)): \(description)"
                if let exception = AuditExceptions.all.first(where: {
                    $0.matches(
                        type: issue.auditType, screen: screen, label: label, frame: frame,
                        description: issue.compactDescription, bars: bars
                    )
                }) {
                    collector.excused += 1
                    if logExceptions {
                        print("PROGRAMISTA-AUDYT-WYJATEK id=[\(exception.id)] \(summary) | uzasadnienie: \(exception.reason)")
                    }
                    return true
                }
                // Ta sama uwaga w kolejnej próbie: ten sam rodzaj i ten sam element (rama może
                // się przesunąć o ułamek punktu).
                collector.add(key: "\(name(of: issue.auditType))|\(element)", summary: summary)
                return true
            }
        } catch {
            XCTFail("Audyt dostępności „\(screen)”: \(error)", file: file, line: line)
            return nil
        }
        return AuditAttempt(keys: collector.keys, summaries: collector.summaries, excused: collector.excused)
    }

    /// Dla uwag Dynamic Type i obciętego tekstu: odstęp dolnej krawędzi elementu od pływającego
    /// paska zakładek (ujemny — element pod paskiem). Uwagi zależą od położenia elementu
    /// (`AuditExceptions.systemTextStyleReason`).
    nonisolated private static func position(of frame: CGRect?, type: XCUIAccessibilityAuditType, bars: AuditBars) -> String {
        guard type == .dynamicType || type == .textClipped, let frame, !bars.tabBar.isNull else { return "" }
        return " do-paska-zakladek=\(Int(bars.tabBar.minY - frame.maxY))"
    }

    private static func currentBars(_ app: XCUIApplication) -> AuditBars {
        let navigationBar = app.navigationBars.firstMatch
        let tabBar = app.tabBars.firstMatch
        var navigationFrame = navigationBar.exists ? navigationBar.frame : CGRect.null
        let searchField = app.searchFields.firstMatch
        if searchField.exists, searchField.frame.minY < 200 {
            // Pole wyszukiwania pod paskiem (`.navigationBarDrawer`) należy do paska.
            navigationFrame = navigationFrame.union(searchField.frame)
        }
        let topEdge: CGFloat? = navigationFrame.isNull ? nil : navigationFrame.maxY
        return AuditBars(
            navigationBar: navigationFrame,
            tabBar: tabBar.exists ? tabBar.frame : .null,
            topEdge: topEdge
        )
    }

    /// Czeka, aż drzewo elementów aplikacji (z ramami) przestanie się zmieniać: audyt
    /// Dynamic Type sam zmienia rozmiar tekstu, a ekran układa się potem ponownie.
    private static func waitForStableScreen(_ app: XCUIApplication, screen: String) {
        let start = Date()
        RunLoop.current.run(until: start.addingTimeInterval(1))
        var previous = layoutSnapshot(app)
        while Date().timeIntervalSince(start) < settleTimeout {
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            let current = layoutSnapshot(app)
            if current == previous {
                print("PROGRAMISTA-AUDYT-POWTORKA ekran=\(screen) ekran stabilny po \(String(format: "%.1f", Date().timeIntervalSince(start))) s")
                return
            }
            previous = current
        }
        print("PROGRAMISTA-AUDYT-POWTORKA ekran=\(screen) ekran nie ustabilizował się w \(Int(settleTimeout)) s — audyt mimo to")
    }

    /// Drzewo elementów z ramami i etykietami, bez adresów obiektów (`0x…`): te są nowe
    /// w każdym zrzucie drzewa, więc bez ich usunięcia ekran nigdy nie byłby „stabilny”.
    private static func layoutSnapshot(_ app: XCUIApplication) -> String {
        app.debugDescription.replacingOccurrences(of: "0x[0-9a-fA-F]+", with: "", options: .regularExpression)
    }

    nonisolated static func name(of type: XCUIAccessibilityAuditType) -> String {
        switch type {
        case .contrast: return "kontrast"
        case .elementDetection: return "wykrywanie-elementow"
        case .hitRegion: return "obszar-dotyku"
        case .sufficientElementDescription: return "opis-elementu"
        case .dynamicType: return "dynamic-type"
        case .textClipped: return "obciety-tekst"
        case .trait: return "cechy"
        default: return "inny-\(type.rawValue)"
        }
    }
}

/// Uwaga nieobjęta wyjątkiem i liczba prób, w których wystąpiła.
private struct AuditFinding {
    let summary: String
    var attempts = 0
}

/// Wynik jednej próby audytu: klucze uwag (bez powtórzeń, w kolejności zgłoszenia).
private struct AuditAttempt {
    let keys: [String]
    let summaries: [String: String]
    let excused: Int
}

/// Zbieranie uwag w obiekcie: procedura obsługi audytu jest domknięciem uciekającym.
private final class AuditCollector: @unchecked Sendable {
    var keys: [String] = []
    var summaries: [String: String] = [:]
    var excused = 0

    func add(key: String, summary: String) {
        guard summaries[key] == nil else { return }
        keys.append(key)
        summaries[key] = summary
    }
}
