import Foundation

/// Stałe teksty interfejsu. Tam, gdzie istnieją w wersji desktop
/// (`src/tvguide_app/gui/`, `docs/ios/bridge-api.md`, „Teksty interfejsu”), są przeniesione
/// dosłownie; teksty nowe (oznaczone „nowy”) powstały dla iOS, bo desktop pokazuje
/// w tym miejscu tylko kolumnę, ikonę albo „Gotowe.”.
public enum UIText {
    // MARK: wspólne
    public static let loadingDetails = "Ładowanie szczegółów…"
    public static let errorHeading = "Błąd:"
    public static let done = "Gotowe."
    public static let unknownError = "Nieznany błąd."
    /// PLAN.md, sekcja 5: błędy w treści ekranu z przyciskiem „Spróbuj ponownie”.
    public static let retry = "Spróbuj ponownie"
    public static let refresh = "Odśwież"
    public static let forceRefresh = "Wymuś odświeżenie"
    public static let updateProviders = "Aktualizuj dostawców"
    public static let clearCache = "Wyczyść cache"
    public static let addFavorite = "Dodaj do ulubionych"
    public static let removeFavorite = "Usuń z ulubionych"
    public static let stationFilter = "Filtr stacji"
    public static let stationFilterPrompt = "Wpisz nazwę…"
    public static let viewMode = "Widok:"
    public static let byChannel = "wg kanałów"
    public static let byDay = "wg dni"
    public static let byCategory = "wg kategorii"
    public static let programsHeading = "Programy:"
    public static let detailsHeading = "Szczegóły:"
    public static let noDetails = "Brak szczegółów."
    /// Nowy: pusta ramówka (desktop pokazuje pustą listę).
    public static let noPrograms = "Brak programów."
    /// Nowy.
    public static let noStations = "Brak stacji."
    /// Nowy.
    public static let noDays = "Brak dni."
    /// Nowy.
    public static let noFavorites = "Brak ulubionych stacji."
    /// Nowy: pozycja bez tytułu (etykieta VoiceOver nie może być pusta).
    public static let untitled = "bez tytułu"
    /// Nowy: stan „ulubiona” w etykiecie stacji.
    public static let favoriteState = "ulubiona"

    /// Szczegóły po błędzie, jak `_on_error` desktopu.
    public static func errorDetails(_ message: String) -> String {
        "Błąd:\n\(message)"
    }

    /// Nazwy zakładek z wersji desktop.
    public static func tabTitle(_ kind: ScheduleKind) -> String {
        switch kind {
        case .tv: return "Telewizja"
        case .tvAccessibility: return "Programy TV z udogodnieniami"
        case .radio: return "Radio"
        case .favorites: return "Ulubione"
        default: return kind.rawValue
        }
    }

    public static let searchTabTitle = "Wyszukiwanie"
    public static let archiveTabTitle = "Programy archiwalne"

    /// Etykiety typów (pola wyboru „Typy”, kolumna „Typ”).
    public static func contentKindLabel(_ kind: ContentKind) -> String {
        switch kind {
        case .tv: return "Telewizja"
        case .radio: return "Radio"
        case .tvAccessibility: return "TV z udogodnieniami"
        case .archive: return "Archiwum"
        default: return kind.rawValue
        }
    }

    /// Nazwy rodzajów paczek dostawców — nazwy zakładek desktopu.
    public static func packKindLabel(_ kind: ContentKind) -> String {
        switch kind {
        case .tv: return "Telewizja"
        case .tvAccessibility: return "Programy TV z udogodnieniami"
        case .radio: return "Radio"
        case .archive: return "Programy archiwalne"
        default: return kind.rawValue
        }
    }

    // MARK: Teraz w TV (`gui/now_tv_dialog.py`)
    public static let nowTvTitle = "Teraz w TV"
    public static let nowTvDescription = "Programy emitowane teraz oraz rozpoczynające się w ciągu najbliższych dwóch godzin."
    public static let nowTvLoadingStatus = "Pobieranie danych z Teleman.pl…"
    public static let nowTvLoadingDetails = "Pobieranie programów. To może potrwać kilka sekund."
    public static let nowTvFailedStatus = "Nie udało się pobrać danych."
    public static let nowTvRefreshHint = "Pobierz ponownie aktualne dane z Teleman.pl"
    public static let nowSection = "Teraz"
    public static let upcomingSection = "Za chwilę"
    public static let programDetailsHeading = "Szczegóły programu:"
    public static let loadingExtraDescription = "Ładowanie dodatkowego opisu…"

    public static func nowTvErrorDetails(_ message: String) -> String {
        "Błąd:\n\(message)\n\nUżyj przycisku Odśwież, aby spróbować ponownie."
    }

    public static func nowTvDetailsLoading(summary: String) -> String {
        "\(summary)\n\n\(loadingExtraDescription)"
    }

    public static func nowTvDetailsError(summary: String, message: String) -> String {
        "\(summary)\n\nNie udało się pobrać dodatkowego opisu: \(message)"
    }

    // MARK: widok „wg kategorii” (`TvTab`)
    public static let loadingCategories = "Ładowanie kategorii kanałów z Teleman.pl…"
    public static let noCategories = "Brak kategorii kanałów."
    public static let chooseCategory = "Rozwiń kategorię i wybierz kanał."
    public static let chooseDay = "Rozwiń kanał i wybierz dzień."
    public static let liveOnlyToggle = "Pokaż tylko programy na żywo"
    public static let liveOnlyHint = "Ogranicz kategorię Sport do transmisji oznaczonych jako na żywo w Teleman.pl"
    public static let loadingLiveSport = "Pobieranie transmisji sportowych na żywo…"
    public static let loadingLiveSportDetails = "Pobieranie transmisji sportowych na żywo z Teleman.pl…"
    public static let liveOnlyDisabled = "Wyłączono filtr programów sportowych na żywo."
    /// Desktop: komunikat pustego wycinka listy transmisji (`TvTab._load_schedule`).
    public static let noLiveForChannelAndDay = "Brak transmisji na żywo dla wybranego kanału i dnia."

    // MARK: kanały sportowe (krok 18, rozszerzenie względem desktopu)
    /// Nowy, na wzór podpowiedzi pola wyboru w kategorii Sport: podpowiedź przełącznika przy kanale.
    public static let liveOnlyChannelHint = "Ogranicz kanał do transmisji oznaczonych jako na żywo w Teleman.pl"
    /// Nowy, na wzór `noLiveForChannelAndDay`: kanał bez transmisji na żywo na liście Teleman.pl.
    public static let noLiveForChannel = "Brak transmisji na żywo dla wybranego kanału."
    /// Nowy: wśród znalezionych programów kanału nie ma transmisji na żywo (Szukaj).
    public static let noLiveSearchResults = "Brak transmisji na żywo wśród wyników tego kanału."
    /// Nowy: jak wyżej, dla kanału i dnia.
    public static let noLiveSearchResultsForDay = "Brak transmisji na żywo wśród wyników tego kanału i dnia."

    /// Desktop (pasek stanu po pobraniu listy transmisji): „Pobrano transmisje na żywo: 3.”.
    /// Przy kanale liczba dotyczy transmisji widocznych na ekranie (kanał, dzień, wyniki).
    public static func liveBroadcastsFetched(_ count: Int) -> String {
        "Pobrano transmisje na żywo: \(count)."
    }

    // MARK: wcześniejsze programy (krok 20, rozszerzenie spoza wersji desktop)

    /// Przycisk na górze dzisiejszej listy programów.
    public static let showEarlierPrograms = "Pokaż wcześniejsze programy"
    /// Ogłoszenie startu (z opóźnieniem) i wiersz postępu.
    public static let loadingEarlierPrograms = "Pobieranie wcześniejszych programów…"
    /// Koniec: liczba programów dołożonych nad dotychczasowymi.
    public static func earlierProgramsLoaded(_ count: Int) -> String {
        "Wczytano wcześniejsze programy: \(count)."
    }
    /// Koniec, gdy dostawca nie ma wcześniejszych programów (np. tuż po początku doby).
    public static let noEarlierPrograms = "Brak wcześniejszych programów."

    // MARK: wcześniejsze dni (krok 28, rozszerzenie spoza wersji desktop)

    /// Przycisk na początku listy dni (`EarlierDays`).
    public static let showEarlierDays = "Pokaż wcześniejsze dni"
    /// Ogłoszenie startu (z opóźnieniem) i wiersz postępu.
    public static let loadingEarlierDays = "Pobieranie wcześniejszych dni…"
    /// Koniec: liczba minionych dni dołożonych nad dotychczasowymi.
    public static func earlierDaysLoaded(_ count: Int) -> String {
        "Wczytano wcześniejsze dni: \(count)."
    }
    /// Koniec, gdy minionych dni nie ma (np. w udogodnieniach żaden nie spełnia filtrów).
    public static let noEarlierDays = "Brak wcześniejszych dni."

    // MARK: udogodnienia (`TvAccessibilityTab`)
    public static let featuresHeading = "Udogodnienia:"
    public static let filtersSaveFailed = "Nie udało się zapisać filtrów."
    public static let analyzing = "Analizowanie udogodnień…"
    public static let noProgramsForFilters = "Brak programów spełniających wybrane udogodnienia."
    /// Nowy: przycisk przerwania analizy (zadanie w tle, PLAN.md: postęp i anulowanie).
    public static let cancelAnalysis = "Przerwij analizę"
    /// Nowy: uruchomienie analizy z ekranu błędu `a11y_index_not_ready`.
    public static let startAnalysis = "Analizuj udogodnienia"

    /// Pola wyboru filtrów: „Audiodeskrypcja”, „Język migowy”, „Napisy”.
    public static func featureFilterLabel(_ feature: AccessibilityFeature) -> String {
        switch feature {
        case .audioDescription: return "Audiodeskrypcja"
        case .signLanguage: return "Język migowy"
        case .subtitles: return "Napisy"
        default: return feature.rawValue
        }
    }

    // MARK: wyszukiwanie (`gui/search_tab.py`)
    public static let searchFieldLabel = "Szukaj:"
    public static let searchButton = "Szukaj"
    public static let kindsGroup = "Typy"
    public static let searchHint = "Wyszukiwanie online (jeśli dostępne) z fallbackiem na lokalny cache."
    public static let showMore = "Pokaż więcej"
    public static let searching = "Wyszukiwanie…"
    public static let searchFiltersSaveFailed = "Nie udało się zapisać filtrów wyszukiwania."
    public static let enterQuery = "Wpisz frazę i naciśnij Szukaj."
    public static let noResultsOnline = "Brak wyników (online)."
    public static let noResultsLocal = "Brak wyników (w pobranych danych)."

    public static func searchError(_ message: String) -> String {
        "Błąd wyszukiwania: \(message)"
    }

    public static func resultsLabel(_ count: Int) -> String {
        "Wyniki: \(count)"
    }

    // MARK: archiwum (`ArchiveTab`)
    public static let archiveHint = "Wybierz: Rok → Miesiąc → Dzień → Stacja"
    public static let loading = "Ładowanie…"
    public static let noData = "Brak danych."
    public static let descriptionHeading = "Opis:"

    // MARK: dane i dostawcy (`gui/main_frame.py`)
    public static let updatingProviders = "Aktualizowanie dostawców…"
    public static let checkingProviders = "Sprawdzanie aktualizacji dostawców…"

    public static func providersUpdateError(_ message: String) -> String {
        "Błąd aktualizacji dostawców: \(message)"
    }

    // MARK: zgłoszenie (`gui/feedback_dialog.py`)
    /// Adaptacja: zgłoszenie trafia do osoby utrzymującej port, nie do autora
    /// (desktop: „Zgłoszenie do autora”; menu: „Zgłoś błąd / sugestię…”).
    public static let feedbackTitle = "Zgłoś błąd lub sugestię"
    public static let feedbackKindLabel = "Kategoria"
    public static let feedbackTitleField = "Tytuł"
    public static let feedbackDescriptionField = "Opis"
    public static let feedbackEmailField = "E-mail (opcjonalnie)"
    public static let feedbackIncludeLog = "Dołącz log"
    public static let feedbackSend = "Wyślij"
    public static let feedbackCancel = "Anuluj"
    public static let titleRequired = "Tytuł jest wymagany."
    public static let descriptionRequired = "Opis jest wymagany."

    public static func feedbackKindName(_ kind: FeedbackKind) -> String {
        switch kind {
        case .bug: return "Błąd"
        case .suggestion: return "Sugestia"
        default: return kind.rawValue
        }
    }
}
