import Foundation

/// Etykiety VoiceOver wierszy list (PLAN.md, 6.1, punkty 2 i 9): jeden element na
/// wiersz, pełna polska etykieta, zwięźle (monitory brajlowskie), bez emoji,
/// bez skrótów AD/JM/N i bez myślników w zakresach czasu.
public enum VoiceOverLabels {
    /// Pełna nazwa udogodnienia, jak `ACCESSIBILITY_FEATURE_LABELS` rdzenia.
    public static func featureName(_ feature: AccessibilityFeature) -> String {
        switch feature {
        case .audioDescription: return "audiodeskrypcja"
        case .signLanguage: return "język migowy"
        case .subtitles: return "napisy"
        default: return feature.rawValue
        }
    }

    /// „audiodeskrypcja, napisy” (kolejność dostawcy, jak `_format_accessibility`).
    public static func featureList(_ features: [AccessibilityFeature]) -> String {
        features.map(featureName).joined(separator: ", ")
    }

    /// Zakres czasu słowami: „od 19:30 do 20:00”, „od 19:30”, „do 20:00” albo pusty tekst.
    public static func timeRange(start: ClockTime?, end: ClockTime?) -> String {
        switch (start, end) {
        case let (start?, end?): return "od \(start.text) do \(end.text)"
        case let (start?, nil): return "od \(start.text)"
        case let (nil, end?): return "do \(end.text)"
        case (nil, nil): return ""
        }
    }

    /// Wiersz programu: godzina, tytuł, rodzaj, udogodnienia — np.
    /// „19:30, Wiadomości, magazyn informacyjny, audiodeskrypcja, napisy”.
    /// Bez godziny początku (desktop: pusta kolumna „Od”) zaczyna się od tytułu.
    public static func programRow(_ item: ScheduleItem) -> String {
        var parts: [String] = []
        if let start = item.start {
            parts.append(start.text)
        }
        let title = displayTitle(item.title)
        parts.append(title)
        if let subtitle = cleaned(item.subtitle), subtitle.lowercased() != title.lowercased() {
            parts.append(subtitle)
        }
        parts.append(contentsOf: item.accessibility.map(featureName))
        return parts.joined(separator: ", ")
    }

    /// Wiersz wyniku wyszukiwania: godzina, tytuł, rodzaj, typ, udogodnienia — np.
    /// „19:30, Wiadomości, magazyn informacyjny, Telewizja”.
    public static func searchResultRow(_ item: ScheduleItem) -> String {
        var parts: [String] = []
        if let start = item.start {
            parts.append(start.text)
        }
        let title = displayTitle(item.title)
        parts.append(title)
        if let subtitle = cleaned(item.subtitle), subtitle.lowercased() != title.lowercased() {
            parts.append(subtitle)
        }
        if let kind = cleaned(item.kindLabel) ?? item.kind.map(UIText.contentKindLabel) {
            parts.append(kind)
        }
        parts.append(contentsOf: item.accessibility.map(featureName))
        return parts.joined(separator: ", ")
    }

    /// Wiersz archiwum: godzina i „tytuł — podtytuł” (kolumna „Tytuł” desktopu).
    public static func archiveRow(_ item: ScheduleItem) -> String {
        var parts: [String] = []
        if let start = item.start {
            parts.append(start.text)
        }
        parts.append(displayTitle(cleaned(item.displayTitle) ?? item.title))
        return parts.joined(separator: ", ")
    }

    /// Wiersz „Teraz w TV”: czas, stacja, tytuł, rodzaj — np.
    /// „od 19:30 do 20:05, TVP 1, Wiadomości, magazyn informacyjny”. Status („Teraz”,
    /// „Za chwilę”) niesie nagłówek sekcji; `includeStatus` dodaje go na początku.
    public static func nowTvRow(_ item: NowTvItem, includeStatus: Bool = false) -> String {
        var parts: [String] = []
        if includeStatus {
            parts.append(item.isCurrent ? UIText.nowSection : UIText.upcomingSection)
        }
        let range = timeRange(start: item.start, end: item.end)
        if !range.isEmpty {
            parts.append(range)
        }
        parts.append(item.source.name)
        let title = displayTitle(item.title)
        parts.append(title)
        if let subtitle = cleaned(item.subtitle), subtitle.lowercased() != title.lowercased() {
            parts.append(subtitle)
        }
        return parts.joined(separator: ", ")
    }

    /// Nagłówek sekcji „Teraz w TV” z licznikiem: „Teraz, 2 programy”, „Za chwilę, 1 program”.
    public static func nowTvSectionHeader(current: Bool, count: Int) -> String {
        let title = current ? UIText.nowSection : UIText.upcomingSection
        return "\(title), \(PolishPlural.nominative(count, .program))"
    }

    /// Wiersz stacji: „TVP 1” albo „TVP 1, ulubiona”. `name` — nazwa do pokazania, gdy inna
    /// niż `station.name` (Ulubione bez prefiksu, krok 17).
    public static func stationRow(_ station: Station, showsFavoriteState: Bool = true, name: String? = nil) -> String {
        let shown = name ?? station.name
        if showsFavoriteState, station.isFavorite == true {
            return "\(shown), \(UIText.favoriteState)"
        }
        return shown
    }

    /// Nazwa akcji niestandardowej VoiceOver na wierszu stacji.
    public static func favoriteActionName(isFavorite: Bool) -> String {
        isFavorite ? UIText.removeFavorite : UIText.addFavorite
    }

    /// Wiersz kategorii: „Sportowe, 2 stacje”.
    public static func categoryRow(name: String, stationCount: Int) -> String {
        "\(name), \(PolishPlural.nominative(stationCount, .station))"
    }

    /// Wiersz dnia: „Dziś, poniedziałek, 7 grudnia”.
    public static func dayRow(_ day: CalendarDay, today: CalendarDay) -> String {
        DayLabels.label(for: day, today: today)
    }

    /// Wiersz roku archiwum: „1995”.
    public static func yearRow(_ year: Int) -> String {
        String(year)
    }

    /// Wiersz miesiąca archiwum: nazwa z mostu („Marzec”), a bez niej z własnej tabeli.
    public static func monthRow(month: Int, name: String? = nil) -> String {
        cleaned(name) ?? PolishNames.monthNominative(month)
    }

    /// Tytuł ekranu miesiąca: „Marzec 1995”.
    public static func monthTitle(year: Int, month: Int, name: String? = nil) -> String {
        "\(monthRow(month: month, name: name)) \(year)"
    }

    /// Wiersz stacji z wynikami wyszukiwania: nazwa (z dopiskiem typu, gdy most go dodał).
    public static func searchSourceRow(_ source: SearchSource) -> String {
        // Krok 20: z liczbą wyników („Radio Kielce, 82 wyniki”) — po „Pokaż więcej” liczba
        // rośnie także wtedy, gdy nie doszła żadna nowa stacja.
        guard let count = source.count else { return source.name }
        return source.name + ", " + PolishPlural.nominative(count, .result)
    }

    /// Wiersz stanu paczki dostawców, np. „Telewizja: paczka 0.1.46, 1 dostawca”
    /// albo „Radio: dostawca wbudowany”, z błędem ładowania na końcu.
    public static func providerKindRow(_ status: ProviderKindStatus) -> String {
        let name = UIText.packKindLabel(status.kind)
        var text: String
        if status.source == .pack {
            let version = status.activeVersion ?? "nieznana wersja"
            text = "\(name): paczka \(version), \(PolishPlural.nominative(status.providerCount, .provider))"
        } else {
            text = "\(name): dostawca wbudowany"
        }
        if let error = cleaned(status.loadError) {
            text += ". Błąd ładowania paczki: \(error)"
        }
        return text
    }

    /// Wartość paska postępu analizy udogodnień: „22 procent, krok 4 z 18”.
    public static func analysisProgressValue(_ status: A11yJobStatus) -> String {
        let percent = max(0, min(100, status.percent ?? 0))
        if let done = status.done, let total = status.total, total > 0 {
            return "\(percent) procent, krok \(done) z \(total)"
        }
        return "\(percent) procent"
    }

    /// Tytuł listy programów: „TVP 1, Dziś, wtorek, 8 grudnia”.
    public static func scheduleTitle(stationName: String, day: CalendarDay, today: CalendarDay) -> String {
        "\(stationName), \(DayLabels.label(for: day, today: today))"
    }

    static func displayTitle(_ title: String) -> String {
        cleaned(title) ?? UIText.untitled
    }

    /// Tekst bez skrajnych białych znaków, z wierszami złączonymi spacją; pusty → `nil`.
    static func cleaned(_ text: String?) -> String? {
        guard let text else { return nil }
        let joined = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        let trimmed = joined.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : trimmed
    }
}
