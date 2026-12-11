import Foundation

/// Cecha elementu dostępności (odpowiednik `UIAccessibilityTraits` bez UIKit, żeby zapis
/// transkryptu dało się testować na Linuksie). Aplikacja zamienia cechy UIKit na te wartości.
public enum TranscriptTrait: String, CaseIterable, Hashable, Sendable {
    case header
    case button
    /// Krok 18: niepubliczna cecha UIKit nr 40 (`1 << 40`), którą SwiftUI daje kontrolce
    /// `Menu` obok cechy przycisku — przycisk otwierający menu. Na iOS 27 VoiceOver czyta
    /// „Więcej” z obiema cechami jako „przycisk, przycisk” (punkt 11 testu na telefonie).
    case menuButton
    case link
    case searchField
    case textField
    case toggle
    case adjustable
    case image
    case tabBar
    case keyboardKey
    case summaryElement
    case updatesFrequently
    case allowsDirectInteraction
    case startsMediaSession
    case playsSound
    case causesPageTurn
    case staticText
    case selected
    case notEnabled

    /// Polska nazwa w transkrypcie; `nil` — cecha niewypowiadana (zwykły tekst).
    public var name: String? {
        switch self {
        case .header: return "nagłówek"
        case .button: return "przycisk"
        case .menuButton: return "przycisk z menu"
        case .link: return "łącze"
        case .searchField: return "pole wyszukiwania"
        case .textField: return "pole tekstowe"
        case .toggle: return "przełącznik"
        case .adjustable: return "regulowany"
        case .image: return "obrazek"
        case .tabBar: return "pasek kart"
        case .keyboardKey: return "klawisz"
        case .summaryElement: return "podsumowanie"
        case .updatesFrequently: return "często aktualizowany"
        case .allowsDirectInteraction: return "bezpośrednia interakcja"
        case .startsMediaSession: return "rozpoczyna multimedia"
        case .playsSound: return "odtwarza dźwięk"
        case .causesPageTurn: return "przewija stronę"
        case .staticText: return nil
        case .selected: return "wybrany"
        case .notEnabled: return "niedostępny"
        }
    }
}

/// Obszar ekranu, w którym leży element (dla czytelności transkryptu).
public enum TranscriptArea: String, Hashable, Sendable {
    case navigationBar
    case content
    case tabBar
    case other

    public var title: String {
        switch self {
        case .navigationBar: return "pasek nawigacji"
        case .content: return "treść"
        case .tabBar: return "pasek zakładek"
        case .other: return "inne"
        }
    }
}

/// Jeden element, na którym zatrzyma się VoiceOver.
public struct TranscriptElement: Hashable, Sendable {
    public var label: String
    public var value: String?
    public var hint: String?
    public var traits: [TranscriptTrait]
    public var customActions: [String]
    public var area: TranscriptArea

    public init(
        label: String, value: String? = nil, hint: String? = nil,
        traits: [TranscriptTrait] = [], customActions: [String] = [], area: TranscriptArea = .content
    ) {
        self.label = label
        self.value = value
        self.hint = hint
        self.traits = traits
        self.customActions = customActions
        self.area = area
    }

    /// Wiersz transkryptu, np. „TVP 1 — przycisk; akcje: Dodaj do ulubionych”.
    public var line: String {
        var text = Self.cleaned(label) ?? "(bez etykiety)"
        if let value = Self.cleaned(spokenValue) {
            text += ", wartość: \(value)"
        }
        let names = TranscriptTrait.allCases.filter { traits.contains($0) }.compactMap(\.name)
        if !names.isEmpty {
            text += " — " + names.joined(separator: ", ")
        }
        let actions = customActions.compactMap(Self.cleaned)
        if !actions.isEmpty {
            text += "; akcje: " + actions.joined(separator: ", ")
        }
        if let hint = Self.cleaned(hint) {
            text += "; podpowiedź: \(hint)"
        }
        return text
    }

    /// Wartość tak, jak ją mówi VoiceOver: przełącznik ma w UIKit wartość „1” albo „0”,
    /// a VoiceOver czyta „włączony” albo „wyłączony” (krok 11; wcześniej transkrypt
    /// pokazywał „wartość: 1”).
    var spokenValue: String? {
        guard traits.contains(.toggle), let value = Self.cleaned(value) else { return value }
        switch value {
        case "1": return "włączony"
        case "0": return "wyłączony"
        default: return value
        }
    }

    /// Uwagi do elementu: pusta etykieta, emoji, bardzo długa etykieta (brajl).
    public var warnings: [String] {
        var result: [String] = []
        if Self.cleaned(label) == nil {
            result.append("brak etykiety")
        }
        if TranscriptText.containsEmoji(label) || TranscriptText.containsEmoji(value ?? "") {
            result.append("emoji w etykiecie")
        }
        if label.count > TranscriptText.longLabelThreshold {
            result.append("etykieta dłuższa niż \(TranscriptText.longLabelThreshold) znaków")
        }
        return result
    }

    static func cleaned(_ text: String?) -> String? {
        guard let text else { return nil }
        let joined = text.split(whereSeparator: \.isNewline).joined(separator: " / ")
        let trimmed = joined.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// Transkrypt dostępności ekranu: to, co po kolei przeczyta VoiceOver przy przesuwaniu
/// palcem w prawo od początku ekranu (PLAN.md, 6.1, „Weryfikacja bez Maca i bez wzroku”).
public struct AccessibilityTranscript: Hashable, Sendable {
    public var screen: String
    /// Ustawienia, w których powstał zapis (np. „tekst: domyślny”, „wygląd: jasny”).
    public var settings: [String]
    public var elements: [TranscriptElement]
    /// Ogłoszenia zakończenia, błędu i informacji od poprzedniego zapisu (starty i postęp
    /// zależą od czasu, więc ich nie ma — sprawdzają je testy pakietu).
    public var announcements: [String]

    public init(screen: String, settings: [String], elements: [TranscriptElement], announcements: [String]) {
        self.screen = screen
        self.settings = settings
        self.elements = elements
        self.announcements = announcements
    }

    /// Tekst pliku transkryptu.
    public var rendered: String {
        var lines: [String] = []
        lines.append("Ekran: \(screen)")
        if !settings.isEmpty {
            lines.append("Ustawienia: \(settings.joined(separator: ", "))")
        }
        lines.append("Elementy w kolejności czytania: \(elements.count)")
        var area: TranscriptArea?
        for (index, element) in elements.enumerated() {
            if element.area != area {
                area = element.area
                lines.append("")
                lines.append("[\(element.area.title)]")
            }
            lines.append("\(index + 1). \(element.line)")
            for warning in element.warnings {
                lines.append("   UWAGA: \(warning)")
            }
        }
        lines.append("")
        if announcements.isEmpty {
            lines.append("Ogłoszenia: brak")
        } else {
            lines.append("Ogłoszenia:")
            lines.append(contentsOf: announcements.map { "- \($0)" })
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

public enum TranscriptText {
    /// Etykieta dłuższa niż tyle znaków zajmuje kilka linijek monitora brajlowskiego.
    public static let longLabelThreshold = 160

    public static func containsEmoji(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            scalar.properties.isEmojiPresentation
                || (scalar.properties.isEmoji && scalar.value > 0x238C && !(0x2190...0x21FF).contains(scalar.value))
        }
    }

    /// Porównanie dwóch transkryptów: wiersze z „-” (wzorzec) i „+” (nowy zapis) w miejscach
    /// różnic, z numerami wierszy; pusta lista — zapisy zgodne.
    public static func difference(expected: String, actual: String, limit: Int = 40) -> [String] {
        let old = normalizedLines(expected)
        let new = normalizedLines(actual)
        if old == new { return [] }
        // Najdłuższy wspólny podciąg wierszy (transkrypty mają najwyżej kilkaset wierszy).
        var table = Array(repeating: Array(repeating: 0, count: new.count + 1), count: old.count + 1)
        for i in stride(from: old.count - 1, through: 0, by: -1) {
            for j in stride(from: new.count - 1, through: 0, by: -1) {
                table[i][j] = old[i] == new[j] ? table[i + 1][j + 1] + 1 : max(table[i + 1][j], table[i][j + 1])
            }
        }
        var result: [String] = []
        var i = 0
        var j = 0
        while i < old.count || j < new.count {
            if i < old.count, j < new.count, old[i] == new[j] {
                i += 1
                j += 1
            } else if i < old.count, j == new.count || table[i + 1][j] >= table[i][j + 1] {
                result.append("- \(i + 1): \(old[i])")
                i += 1
            } else {
                result.append("+ \(j + 1): \(new[j])")
                j += 1
            }
            if result.count >= limit {
                result.append("… (dalsze różnice pominięte)")
                break
            }
        }
        return result
    }

    static func normalizedLines(_ text: String) -> [String] {
        var lines = text.replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression) }
        while lines.last == "" {
            lines.removeLast()
        }
        return lines
    }
}
