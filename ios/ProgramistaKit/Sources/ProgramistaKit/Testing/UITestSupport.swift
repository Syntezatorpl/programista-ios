import Foundation

/// Ustawienia aplikacji uruchomionej przez test interfejsu (zmienne środowiska
/// `launchEnvironment`; ustawia je wyłącznie test). Atrapę, jej wariant i kanał wymiany
/// aplikacja obsługuje tylko w konfiguracji Debug; zakładkę i wygląd czyta w każdej.
///
/// - `PROGRAMISTA_UI_ATRAPA=1` — zaplecze z przykładowych odpowiedzi (`UITestTransport`)
///   zamiast Pythona: powtarzalne dane, bez sieci.
/// - `PROGRAMISTA_UI_SCENARIUSZ` — wariant atrapy (`UITestScenario`, tylko Debug).
/// - `PROGRAMISTA_UI_ZAKLADKA` — zakładka na starcie (`AppTab.rawValue`).
/// - `PROGRAMISTA_UI_WYGLAD=ciemny` — tryb ciemny.
/// - `PROGRAMISTA_UI_TEKST=najwiekszy` — największy rozmiar Dynamic Type (z argumentem
///   `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`).
/// - `PROGRAMISTA_UI_KANAL` — katalog wymiany z testem (transkrypty, akcje VoiceOver).
public struct UITestLaunchOptions: Hashable, Sendable {
    public enum Appearance: String, Sendable {
        case light = "jasny"
        case dark = "ciemny"
    }

    public enum TextSize: String, Sendable {
        case standard = "domyslny"
        case largest = "najwiekszy"

        public var title: String {
            switch self {
            case .standard: return "domyślny"
            case .largest: return "największy (AX5)"
            }
        }
    }

    public static let mockKey = "PROGRAMISTA_UI_ATRAPA"
    public static let scenarioKey = "PROGRAMISTA_UI_SCENARIUSZ"
    public static let tabKey = "PROGRAMISTA_UI_ZAKLADKA"
    public static let appearanceKey = "PROGRAMISTA_UI_WYGLAD"
    public static let textSizeKey = "PROGRAMISTA_UI_TEKST"
    public static let channelKey = "PROGRAMISTA_UI_KANAL"

    public var usesMock: Bool
    #if DEBUG
    public var scenario: UITestScenario
    #endif
    public var initialTab: AppTab?
    public var appearance: Appearance?
    public var textSize: TextSize
    public var channelDirectory: String?

    public init(environment: [String: String]) {
        usesMock = environment[Self.mockKey] == "1"
        #if DEBUG
        scenario = environment[Self.scenarioKey].flatMap(UITestScenario.init(rawValue:)) ?? .standard
        #endif
        initialTab = environment[Self.tabKey].flatMap(AppTab.init(launchValue:))
        appearance = environment[Self.appearanceKey].flatMap(Appearance.init(rawValue:))
        textSize = environment[Self.textSizeKey].flatMap(TextSize.init(rawValue:)) ?? .standard
        channelDirectory = environment[Self.channelKey].flatMap { $0.isEmpty ? nil : $0 }
    }

    #if DEBUG
    /// Czy aplikacja działa pod kontrolą testu interfejsu.
    public var isUITest: Bool { usesMock || channelDirectory != nil }

    /// Opis ustawień w nagłówku transkryptu.
    public var transcriptSettings: [String] {
        ["tekst: \(textSize.title)", "wygląd: \((appearance ?? .light) == .dark ? "ciemny" : "jasny")"]
    }
    #endif
}

#if DEBUG

/// Zlecenie testu interfejsu dla aplikacji (plik `zadanie-<n>.json` w katalogu wymiany).
/// Aplikacja odpowiada plikiem `wynik-<n>.txt`.
public struct UITestRequest: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable {
        /// Zapis transkryptu dostępności bieżącego ekranu (z przewinięciem list).
        case transcript = "transkrypt"
        /// Wykonanie akcji niestandardowej VoiceOver na elemencie o danej etykiecie.
        case customAction = "akcja"
        /// Diagnostyka: klasy i etykiety elementów paska zakładek i nawigacji (do logu testu).
        case diagnostics = "diagnostyka"
        /// Surowe dane dostępności kontrolek o identyfikatorach z pola `element` (oddzielonych
        /// przecinkami) — klasa, bity cech, elementy w środku (do logu testu).
        case controls = "kontrolki"
        /// Aktywacja elementu o identyfikatorze z pola `element` tak, jak robi to VoiceOver
        /// przy stuknięciu dwukrotnym (`accessibilityActivate`); wynik i punkt aktywacji.
        case activate = "aktywuj"
        /// Akcje niestandardowe wiersza o identyfikatorze z pola `element` i jego przodków
        /// (kontenery dostępności, komórka listy, widok kolekcji) z liczbą akcji o nazwie
        /// z pola `akcja`.
        case rowActions = "akcje-wiersza"
        /// Oczekujące powiadomienia przypomnień (centrum atrapy albo systemu) — identyfikator,
        /// chwila czasu polskiego, tytuł, treść, kategoria; na końcu stan zgody.
        case notificationPlan = "plan-powiadomien"
        /// Reakcja na powiadomienie przypomnienia, jak stuknięcie albo czynność w samym
        /// powiadomieniu (`didReceive`). Pole `element`: `pierwsze` (pierwsze przypomnienie z
        /// listy), `usuniete` (przypomnienie, którego już nie ma), `straznik` albo identyfikator
        /// powiadomienia; pole `akcja`: `otworz` albo `stop` („Nie przypominaj więcej”).
        case notificationResponse = "powiadomienie"
        /// Dostosowanie elementu o identyfikatorze z pola `element` jak ruch jednym palcem
        /// VoiceOver (`accessibilityIncrement`, a przy `akcja` = `minus` —
        /// `accessibilityDecrement`); XCUITest na iOS nie ma `increment()` ani `decrement()`.
        case adjust = "dostosuj"
        /// Próba limitu oczekujących powiadomień i adaptera na prawdziwym centrum powiadomień
        /// w procesie aplikacji — po zgodzie z okna systemu, bo bez zgody system nie
        /// zatrzymuje żadnego żądania.
        case notificationProbe = "proba-powiadomien"
    }

    public var id: Int
    public var kind: Kind
    /// Nazwa ekranu (transkrypt).
    public var screen: String?
    /// Etykieta elementu (akcja): zgodna dokładnie albo jej początek.
    public var element: String?
    /// Nazwa akcji niestandardowej.
    public var action: String?

    public init(id: Int, kind: Kind, screen: String? = nil, element: String? = nil, action: String? = nil) {
        self.id = id
        self.kind = kind
        self.screen = screen
        self.element = element
        self.action = action
    }

    enum CodingKeys: String, CodingKey {
        case id
        case kind = "rodzaj"
        case screen = "ekran"
        case element
        case action = "akcja"
    }

    public static func requestFileName(id: Int) -> String { "zadanie-\(id).json" }
    public static func resultFileName(id: Int) -> String { "wynik-\(id).txt" }
    /// Prefiks wyniku udanej akcji niestandardowej.
    public static let actionPerformed = "WYKONANO"
    /// Prefiks wyniku nieudanego zlecenia.
    public static let failed = "BŁĄD"
}
#endif
