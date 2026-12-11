import Foundation

/// Ogłoszenie VoiceOver o stanie operacji (PLAN.md, 6.1, punkt 5). Aplikacja publikuje
/// je w kolejce mowy, bez przenoszenia fokusu (`UIAccessibility.post(.announcement)`
/// z `accessibilitySpeechQueueAnnouncement`) i z priorytetem z `priority`.
public struct Announcement: Hashable, Sendable, CustomStringConvertible {
    public enum Kind: Hashable, Sendable {
        case started
        case finished
        case failed
        case progress
        case info
    }

    public enum Priority: Hashable, Sendable {
        /// Start i postęp — mogą przepaść, gdy użytkownik zacznie coś robić.
        case low
        case normal
        /// Błędy.
        case high
    }

    public let text: String
    public let kind: Kind
    public let priority: Priority

    public init(text: String, kind: Kind, priority: Priority) {
        self.text = text
        self.kind = kind
        self.priority = priority
    }

    public static func started(_ text: String) -> Announcement {
        Announcement(text: text, kind: .started, priority: .low)
    }

    public static func finished(_ text: String) -> Announcement {
        Announcement(text: text, kind: .finished, priority: .normal)
    }

    public static func failed(_ text: String) -> Announcement {
        Announcement(text: text, kind: .failed, priority: .high)
    }

    public static func progress(_ text: String) -> Announcement {
        Announcement(text: text, kind: .progress, priority: .low)
    }

    public static func info(_ text: String) -> Announcement {
        Announcement(text: text, kind: .info, priority: .normal)
    }

    public var description: String { text }
}

/// Reguła opóźnienia ogłoszenia startu: start jest ogłaszany dopiero wtedy, gdy
/// operacja trwa dłużej niż `startDelay`, żeby nie zagadywać przy szybkich odpowiedziach
/// (większość odczytów z cache trwa kilka milisekund, zimne listy — sekundy).
public struct AnnouncementPolicy: Hashable, Sendable {
    public var startDelay: Duration

    public init(startDelay: Duration = AnnouncementPolicy.defaultStartDelay) {
        self.startDelay = startDelay
    }

    public static let defaultStartDelay: Duration = .seconds(1)

    /// Czy ogłosić start operacji, która trwa już `elapsed`.
    public func shouldAnnounceStart(elapsed: Duration, isStillRunning: Bool) -> Bool {
        isStillRunning && elapsed >= startDelay
    }

    /// Kamienie milowe postępu analizy udogodnień, które warto ogłosić (co 25 procent).
    /// Dokładny postęp jest wartością paska postępu; ogłoszenia są rzadkie (najwyżej trzy
    /// na analizę), bo analiza na zimno trwa kilkadziesiąt sekund.
    public static func analysisMilestone(previousPercent: Int?, currentPercent: Int) -> Int? {
        let previousStep = max(0, previousPercent ?? 0) / 25
        let currentStep = max(0, min(currentPercent, 100)) / 25
        guard currentStep > previousStep, currentStep >= 1, currentStep <= 3 else {
            return nil
        }
        return currentStep * 25
    }
}

/// Teksty ogłoszeń. Teksty z desktopu są dosłowne; „nowy” — dla iOS.
public enum AnnouncementTexts {
    // MARK: start (ogłaszany z opóźnieniem)

    /// Adaptacja „Ładowanie listy kanałów/dni…” (ukośnik byłby czytany na głos).
    public static let loadingStations = "Ładowanie listy kanałów…"
    public static let loadingDays = "Ładowanie listy dni…"
    /// Adaptacja „Pobieranie: <stacja> <data>…” — stacja i dzień są już w tytule ekranu.
    public static let loadingPrograms = "Pobieranie programów…"
    public static let loadingDetails = UIText.loadingDetails
    public static let loadingNowTv = UIText.nowTvLoadingStatus
    public static let loadingCategories = UIText.loadingCategories
    public static let loadingLiveSport = UIText.loadingLiveSport
    public static let analyzing = UIText.analyzing
    public static let searching = UIText.searching
    /// Nowy.
    public static let loadingMoreResults = "Pobieranie kolejnych wyników…"
    public static let loading = UIText.loading
    public static let updatingProviders = UIText.updatingProviders
    public static let checkingProviders = UIText.checkingProviders
    /// Nowy.
    public static let preparingFeedback = "Przygotowywanie zgłoszenia…"

    /// Adaptacja „Ładowanie dni: 1995-03…”: „Ładowanie dni: marzec 1995…”.
    public static func loadingArchiveDays(year: Int, month: Int, monthName: String? = nil) -> String {
        let name = PolishNames.lowercasingFirst(VoiceOverLabels.monthRow(month: month, name: monthName))
        return "Ładowanie dni: \(name) \(year)…"
    }

    /// Adaptacja „Ładowanie stacji: 1995-03-01…”: „Ładowanie stacji: środa, 1 marca 1995…”.
    public static func loadingArchiveStations(day: CalendarDay, today: CalendarDay) -> String {
        "Ładowanie stacji: \(DayLabels.inlineLabel(for: day, today: today))…"
    }

    // MARK: zakończenie z liczbą wyników

    /// „Wczytano 1 program.”, „Wczytano 2 stacje.”, „Wczytano 5 programów.”;
    /// przy zerze — tekst pustej listy, np. „Brak programów.”.
    public static func loaded(_ count: Int, _ noun: CountedNoun, emptyText: String) -> String {
        count == 0 ? emptyText : "Wczytano \(PolishPlural.accusative(count, noun))."
    }

    /// Nowy: koniec analizy z liczbą stacji i dni z list zakładki.
    public static func analysisFinished(stations: Int, days: Int) -> String {
        "Analiza udogodnień zakończona: \(PolishPlural.nominative(stations, .station)), \(PolishPlural.nominative(days, .day))."
    }

    /// Nowy: kamień milowy postępu analizy.
    public static func analysisProgress(percent: Int) -> String {
        "Analizowanie udogodnień: \(percent) procent."
    }

    /// Koniec wyszukiwania. Teksty „Brak wyników…” i „Wpisz frazę…” z desktopu;
    /// liczba wyników zdaniem zamiast „Wyniki (online): 200 • następna strona”.
    public static func searchFinished(_ results: SearchResults) -> String {
        guard let mode = results.mode else {
            return UIText.enterQuery
        }
        let warning = VoiceOverLabels.cleaned(results.warning).map { " \($0)" } ?? ""
        if results.count == 0 {
            return (mode == .online ? UIText.noResultsOnline : UIText.noResultsLocal) + warning
        }
        let found = "Znaleziono \(PolishPlural.accusative(results.count, .result))"
        if mode == .online {
            return found + " online." + (results.canLoadMore ? " Dostępna jest następna strona." : "")
        }
        return found + " w pobranych danych." + warning
    }

    /// Nowy: koniec „Pokaż więcej”. Krok 20: z liczbą nowych wierszy bieżącego widoku
    /// (stacji albo dni) — kolejna strona trafia często do wierszy już na liście, a lista się
    /// nie wydłuża („Dodano 100 wyników. Razem: 200. Bez nowych stacji, wyniki doszły do stacji
    /// z listy.”).
    public static func moreResultsLoaded(added: Int, total: Int, newRows: Int? = nil, byDay: Bool = false) -> String {
        if added <= 0 {
            return "Brak kolejnych wyników. Razem: \(total)."
        }
        let base = "Dodano \(PolishPlural.accusative(added, .result)). Razem: \(total)."
        guard let newRows else { return base }
        if newRows > 0 {
            return base + (byDay ? " Nowe dni: \(newRows)." : " Nowe stacje: \(newRows).")
        }
        return base + (byDay
            ? " Bez nowych dni, wyniki doszły do dni z listy."
            : " Bez nowych stacji, wyniki doszły do stacji z listy.")
    }

    /// Nowy: koniec pobierania pełnego opisu (ogłaszany tylko po ogłoszonym starcie).
    public static let detailsLoaded = "Wczytano szczegóły."
    /// Nowy.
    public static let feedbackReady = "Zgłoszenie gotowe do wysłania."

    // MARK: błędy

    /// „Błąd: <komunikat>” (desktop: „Błąd:” w panelu szczegółów).
    public static func error(_ message: String) -> String {
        "Błąd: \(message)"
    }

    // MARK: ulubione (`_toggle_favorite`, `_remove_selected_favorite`)

    public static func favoriteAdded(_ name: String) -> String {
        "Dodano do ulubionych: \(name)"
    }

    public static func favoriteRemoved(_ name: String) -> String {
        "Usunięto z ulubionych: \(name)"
    }
}

/// Odbiorca ogłoszeń. Aplikacja (krok 7) publikuje je przez `UIAccessibility`;
/// testy i podglądy zapisują je w `RecordingAnnouncer`.
@MainActor
public protocol Announcer: AnyObject {
    func announce(_ announcement: Announcement)
}

/// Zapisuje ogłoszenia (testy, podglądy).
@MainActor
public final class RecordingAnnouncer: Announcer {
    public private(set) var announcements: [Announcement] = []

    public init() {}

    public func announce(_ announcement: Announcement) {
        announcements.append(announcement)
    }

    public var texts: [String] { announcements.map(\.text) }

    public func removeAll() {
        announcements.removeAll()
    }
}
