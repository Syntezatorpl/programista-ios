import Foundation
import Testing

@testable import ProgramistaKit

/// Etykiety i ogłoszenia VoiceOver na dokładnych tekstach.
@Suite("VoiceOver: etykiety dni")
struct DayLabelTests {
    @Test func todayTomorrowYesterday() {
        let today = day("2026-12-07")
        #expect(DayLabels.label(for: day("2026-12-07"), today: today) == "Dziś, poniedziałek, 7 grudnia")
        #expect(DayLabels.label(for: day("2026-12-08"), today: today) == "Jutro, wtorek, 8 grudnia")
        #expect(DayLabels.label(for: day("2026-12-09"), today: today) == "środa, 9 grudnia")
        #expect(DayLabels.label(for: day("2026-12-06"), today: today) == "Wczoraj, niedziela, 6 grudnia")
    }

    @Test func yearOnlyWhenDifferentFromToday() {
        #expect(DayLabels.label(for: day("1995-03-01"), today: fixtureToday) == "środa, 1 marca 1995")
        #expect(DayLabels.label(for: day("2027-01-02"), today: day("2026-12-07")) == "sobota, 2 stycznia 2027")
        #expect(DayLabels.label(for: day("2027-01-01"), today: day("2026-12-31")) == "Jutro, piątek, 1 stycznia 2027")
        #expect(DayLabels.label(for: day("2026-01-01"), today: fixtureToday) == "czwartek, 1 stycznia")
    }

    @Test func allWeekdayNames() {
        let week = (0..<7).map { DayLabels.label(for: day("2026-12-14").adding(days: $0), today: fixtureToday) }
        #expect(week == [
            "poniedziałek, 14 grudnia", "wtorek, 15 grudnia", "środa, 16 grudnia", "czwartek, 17 grudnia",
            "piątek, 18 grudnia", "sobota, 19 grudnia", "niedziela, 20 grudnia",
        ])
    }

    @Test func allMonthNamesInGenitive() {
        let labels = (1...12).map { month in
            DayLabels.label(for: CalendarDay(year: 2026, month: month, day: 15)!, today: fixtureToday)
                .split(separator: " ").last.map(String.init) ?? ""
        }
        #expect(labels == [
            "stycznia", "lutego", "marca", "kwietnia", "maja", "czerwca",
            "lipca", "sierpnia", "września", "października", "listopada", "grudnia",
        ])
    }

    @Test func inlineLabels() {
        #expect(DayLabels.inlineLabel(for: fixtureToday, today: fixtureToday) == "dziś, wtorek, 8 grudnia")
        #expect(DayLabels.inlineLabel(for: day("2026-12-09"), today: fixtureToday) == "jutro, środa, 9 grudnia")
    }
}

@Suite("VoiceOver: odmiana liczebników")
struct PluralTests {
    @Test func programs() {
        #expect(PolishPlural.nominative(1, .program) == "1 program")
        #expect(PolishPlural.nominative(2, .program) == "2 programy")
        #expect(PolishPlural.nominative(4, .program) == "4 programy")
        #expect(PolishPlural.nominative(5, .program) == "5 programów")
        #expect(PolishPlural.nominative(12, .program) == "12 programów")
        #expect(PolishPlural.nominative(14, .program) == "14 programów")
        #expect(PolishPlural.nominative(21, .program) == "21 programów")
        #expect(PolishPlural.nominative(22, .program) == "22 programy")
        #expect(PolishPlural.nominative(0, .program) == "0 programów")
        #expect(PolishPlural.nominative(101, .program) == "101 programów")
        #expect(PolishPlural.nominative(112, .program) == "112 programów")
        #expect(PolishPlural.nominative(1004, .program) == "1004 programy")
    }

    @Test func feminineNounsHaveAccusativeSingular() {
        #expect(PolishPlural.nominative(1, .station) == "1 stacja")
        #expect(PolishPlural.accusative(1, .station) == "1 stację")
        #expect(PolishPlural.accusative(2, .station) == "2 stacje")
        #expect(PolishPlural.accusative(5, .station) == "5 stacji")
        #expect(PolishPlural.accusative(24, .station) == "24 stacje")
        #expect(PolishPlural.accusative(1, .category) == "1 kategorię")
        #expect(PolishPlural.nominative(3, .category) == "3 kategorie")
    }

    @Test func otherNouns() {
        #expect(PolishPlural.nominative(1, .day) == "1 dzień")
        #expect(PolishPlural.nominative(2, .day) == "2 dni")
        #expect(PolishPlural.nominative(14, .day) == "14 dni")
        #expect(PolishPlural.accusative(1, .result) == "1 wynik")
        #expect(PolishPlural.accusative(3, .result) == "3 wyniki")
        #expect(PolishPlural.accusative(100, .result) == "100 wyników")
        #expect(PolishPlural.accusative(104, .result) == "104 wyniki")
        #expect(PolishPlural.accusative(1, .year) == "1 rok")
        #expect(PolishPlural.accusative(2, .year) == "2 lata")
        #expect(PolishPlural.accusative(5, .year) == "5 lat")
        #expect(PolishPlural.nominative(12, .month) == "12 miesięcy")
        #expect(PolishPlural.nominative(3, .month) == "3 miesiące")
        #expect(PolishPlural.nominative(1, .provider) == "1 dostawca")
        #expect(PolishPlural.nominative(2, .provider) == "2 dostawcy")
        #expect(PolishPlural.nominative(22, .provider) == "22 dostawcy")
        #expect(PolishPlural.nominative(5, .provider) == "5 dostawców")
        #expect(PolishPlural.nominative(2, .file) == "2 pliki")
    }
}

@Suite("VoiceOver: etykiety wierszy")
struct RowLabelTests {
    @Test func programRowInPlanOrder() {
        let item = scheduleItem(features: [.audioDescription, .subtitles])
        #expect(VoiceOverLabels.programRow(item) == "19:30, Wiadomości, magazyn informacyjny, audiodeskrypcja, napisy")
    }

    @Test func programRowUsesFullFeatureNamesInProviderOrder() throws {
        let a11y: ScheduleResult = try fixtureResult("get_schedule--tv_accessibility.json")
        let label = VoiceOverLabels.programRow(a11y.items[0])
        #expect(label == "19:30, Wiadomości, program, napisy, język migowy")
        #expect(!label.contains("AD") && !label.contains("JM") && !label.contains(", N"))
        let all = scheduleItem(features: [.signLanguage, .audioDescription, .subtitles])
        #expect(VoiceOverLabels.programRow(all) == "19:30, Wiadomości, magazyn informacyjny, język migowy, audiodeskrypcja, napisy")
    }

    @Test func programRowsFromFixtures() throws {
        let tv: ScheduleResult = try fixtureResult("get_schedule--tv.json")
        #expect(tv.items.map(VoiceOverLabels.programRow) == [
            "06:00, Kawa czy herbata?, magazyn informacyjny",
            "19:30, Wiadomości, magazyn informacyjny",
            "20:05, Pogoda, magazyn informacyjny",
        ])
        let radio: ScheduleResult = try fixtureResult("get_schedule--radio.json")
        #expect(radio.items.map(VoiceOverLabels.programRow) == ["06:00, Sygnały dnia, magazyn", "09:00, Lato z radiem, audycja muzyczna"])
    }

    @Test func programRowEdgeCases() {
        #expect(VoiceOverLabels.programRow(scheduleItem(start: nil, title: "Zakończenie programu", subtitle: nil)) == "Zakończenie programu")
        #expect(VoiceOverLabels.programRow(scheduleItem(title: "  ", subtitle: nil)) == "19:30, bez tytułu")
        #expect(VoiceOverLabels.programRow(scheduleItem(title: "Serial", subtitle: "serial")) == "19:30, Serial")
        #expect(VoiceOverLabels.programRow(scheduleItem(title: "Film\nfabularny", subtitle: " ")) == "19:30, Film fabularny")
    }

    @Test func searchRowsWithKind() throws {
        let tv: SearchSchedule = try fixtureResult("search_schedule.json")
        #expect(VoiceOverLabels.searchResultRow(tv.items[0]) == "19:30, Wiadomości, magazyn informacyjny, Telewizja")
        let a11y: SearchSchedule = try fixtureResult("search_schedule--a11y.json")
        #expect(VoiceOverLabels.searchResultRow(a11y.items[0]) == "19:30, Wiadomości, TV z udogodnieniami, napisy, język migowy")
        let withoutLabel = scheduleItem(subtitle: nil, kind: .archive)
        #expect(VoiceOverLabels.searchResultRow(withoutLabel) == "19:30, Wiadomości, Archiwum")
    }

    @Test func archiveRowsWithTitleAndSubtitle() throws {
        let archive: ArchiveSchedule = try fixtureResult("archive_schedule.json")
        #expect(archive.items.map(VoiceOverLabels.archiveRow) == [
            "16:00, Teleranek — program dla dzieci",
            "19:30, Dziennik Telewizyjny",
            "20:00, Teatr Telewizji — spektakl",
            "Zakończenie programu",
            "bez tytułu",
        ])
    }

    @Test func nowTvRows() throws {
        let now: NowTvResult = try fixtureResult("now_tv.json")
        #expect(now.items.map { VoiceOverLabels.nowTvRow($0) } == [
            "od 19:30 do 20:05, TVP 1, Wiadomości, magazyn informacyjny",
            "od 19:30 do 20:05, Polsat, Wydarzenia, magazyn informacyjny",
            "od 20:05 do 21:40, TVP 2, Film na dobranoc",
        ])
        #expect(VoiceOverLabels.nowTvSectionHeader(current: true, count: 2) == "Teraz, 2 programy")
        #expect(VoiceOverLabels.nowTvSectionHeader(current: false, count: 1) == "Za chwilę, 1 program")
        #expect(VoiceOverLabels.nowTvSectionHeader(current: false, count: 5) == "Za chwilę, 5 programów")
    }

    @Test func timeRangesInWordsWithoutDashes() {
        #expect(VoiceOverLabels.timeRange(start: time("19:30"), end: time("20:00")) == "od 19:30 do 20:00")
        #expect(VoiceOverLabels.timeRange(start: time("19:30"), end: nil) == "od 19:30")
        #expect(VoiceOverLabels.timeRange(start: nil, end: time("01:15")) == "do 01:15")
        #expect(VoiceOverLabels.timeRange(start: nil, end: nil) == "")
        let range = VoiceOverLabels.timeRange(start: time("23:00"), end: time("01:15"))
        #expect(!range.contains("–") && !range.contains("-"))
    }

    @Test func stationsCategoriesYearsMonths() {
        #expect(VoiceOverLabels.stationRow(Stations.tvp1) == "TVP 1")
        var favorite = Stations.tvp1
        favorite.isFavorite = true
        #expect(VoiceOverLabels.stationRow(favorite) == "TVP 1, ulubiona")
        let inFavoritesTab = Station(providerId: "favorites", sourceId: "x", name: "TV: TVP 1", isFavorite: true)
        #expect(VoiceOverLabels.stationRow(inFavoritesTab, showsFavoriteState: false) == "TV: TVP 1")
        #expect(VoiceOverLabels.favoriteActionName(isFavorite: false) == "Dodaj do ulubionych")
        #expect(VoiceOverLabels.favoriteActionName(isFavorite: true) == "Usuń z ulubionych")
        #expect(VoiceOverLabels.categoryRow(name: "Sportowe", stationCount: 2) == "Sportowe, 2 stacje")
        #expect(VoiceOverLabels.categoryRow(name: "Inne", stationCount: 1) == "Inne, 1 stacja")
        #expect(VoiceOverLabels.categoryRow(name: "Filmowe", stationCount: 5) == "Filmowe, 5 stacji")
        #expect(VoiceOverLabels.dayRow(fixtureToday, today: fixtureToday) == "Dziś, wtorek, 8 grudnia")
        #expect(VoiceOverLabels.yearRow(1995) == "1995")
        #expect(VoiceOverLabels.monthRow(month: 3, name: "Marzec") == "Marzec")
        #expect(VoiceOverLabels.monthRow(month: 10) == "Październik")
        #expect(VoiceOverLabels.monthTitle(year: 1995, month: 3, name: "Marzec") == "Marzec 1995")
        #expect(VoiceOverLabels.scheduleTitle(stationName: "TVP 1", day: fixtureToday, today: fixtureToday) == "TVP 1, Dziś, wtorek, 8 grudnia")
    }

    @Test func providerRows() throws {
        let status: ProvidersStatus = try fixtureResult("providers_status.json")
        #expect(status.kinds.map(VoiceOverLabels.providerKindRow) == [
            "Telewizja: paczka 0.1.46, 1 dostawca",
            "Programy TV z udogodnieniami: paczka 0.1.46, 2 dostawcy",
            "Radio: paczka 0.1.46, 2 dostawcy",
            "Programy archiwalne: paczka 0.1.46, 1 dostawca",
        ])
        let builtin: InitResult = try fixtureResult("init.json")
        #expect(VoiceOverLabels.providerKindRow(builtin.providers.kinds[0]) == "Telewizja: dostawca wbudowany")
        var broken = builtin.providers.kinds[2]
        broken.loadError = "zła paczka"
        #expect(VoiceOverLabels.providerKindRow(broken) == "Radio: dostawca wbudowany. Błąd ładowania paczki: zła paczka")
    }

    @Test func analysisProgressValue() throws {
        let cancelled: A11yJobStatus = try fixtureResult("a11y_index_status--cancelled.json")
        #expect(VoiceOverLabels.analysisProgressValue(cancelled) == "22 procent, krok 4 z 18")
        let started: A11yJobStatus = try fixtureResult("a11y_index_start.json")
        #expect(VoiceOverLabels.analysisProgressValue(started) == "0 procent")
        let done: A11yJobStatus = try fixtureResult("a11y_index_status.json")
        #expect(VoiceOverLabels.analysisProgressValue(done) == "100 procent, krok 18 z 18")
    }

    @Test func featureAndKindNames() {
        #expect(AccessibilityFeature.all.map(VoiceOverLabels.featureName) == ["audiodeskrypcja", "język migowy", "napisy"])
        #expect(AccessibilityFeature.all.map(UIText.featureFilterLabel) == ["Audiodeskrypcja", "Język migowy", "Napisy"])
        #expect(ContentKind.all.map(UIText.contentKindLabel) == ["Telewizja", "Radio", "TV z udogodnieniami", "Archiwum"])
        #expect(ScheduleKind.all.map(UIText.tabTitle) == ["Telewizja", "Programy TV z udogodnieniami", "Radio", "Ulubione"])
        #expect(FeedbackFormModel.kinds.map(UIText.feedbackKindName) == ["Błąd", "Sugestia"])
    }

    /// Etykiety są zwięzłe dla brajla: bez emoji, bez symboli spoza tekstu.
    @Test func labelsContainNoEmojiOrSymbols() throws {
        var labels: [String] = []
        for file in ["get_schedule--tv.json", "get_schedule--radio.json", "get_schedule--tv_accessibility.json"] {
            let result: ScheduleResult = try fixtureResult(file)
            labels += result.items.map(VoiceOverLabels.programRow)
        }
        let now: NowTvResult = try fixtureResult("now_tv.json")
        labels += now.items.map { VoiceOverLabels.nowTvRow($0) }
        let archive: ArchiveSchedule = try fixtureResult("archive_schedule.json")
        labels += archive.items.map(VoiceOverLabels.archiveRow)
        for label in labels {
            for scalar in label.unicodeScalars {
                let allowed = scalar.value < 0x2000 || scalar == "—"
                #expect(allowed, "znak \(scalar) w „\(label)”")
                #expect(!scalar.properties.isEmojiPresentation, "emoji w „\(label)”")
            }
        }
    }
}

@Suite("VoiceOver: ogłoszenia")
struct AnnouncementTextTests {
    @Test func finishedWithCount() {
        #expect(AnnouncementTexts.loaded(1, .program, emptyText: UIText.noPrograms) == "Wczytano 1 program.")
        #expect(AnnouncementTexts.loaded(2, .program, emptyText: UIText.noPrograms) == "Wczytano 2 programy.")
        #expect(AnnouncementTexts.loaded(5, .program, emptyText: UIText.noPrograms) == "Wczytano 5 programów.")
        #expect(AnnouncementTexts.loaded(22, .program, emptyText: UIText.noPrograms) == "Wczytano 22 programy.")
        #expect(AnnouncementTexts.loaded(1, .station, emptyText: UIText.noStations) == "Wczytano 1 stację.")
        #expect(AnnouncementTexts.loaded(14, .day, emptyText: UIText.noDays) == "Wczytano 14 dni.")
        #expect(AnnouncementTexts.loaded(2, .year, emptyText: UIText.noData) == "Wczytano 2 lata.")
        #expect(AnnouncementTexts.loaded(0, .program, emptyText: UIText.noPrograms) == "Brak programów.")
    }

    @Test func startTexts() {
        #expect(AnnouncementTexts.loadingStations == "Ładowanie listy kanałów…")
        #expect(AnnouncementTexts.loadingDays == "Ładowanie listy dni…")
        #expect(AnnouncementTexts.loadingPrograms == "Pobieranie programów…")
        #expect(AnnouncementTexts.loadingDetails == "Ładowanie szczegółów…")
        #expect(AnnouncementTexts.loadingNowTv == "Pobieranie danych z Teleman.pl…")
        #expect(AnnouncementTexts.loadingCategories == "Ładowanie kategorii kanałów z Teleman.pl…")
        #expect(AnnouncementTexts.loadingLiveSport == "Pobieranie transmisji sportowych na żywo…")
        #expect(AnnouncementTexts.analyzing == "Analizowanie udogodnień…")
        #expect(AnnouncementTexts.searching == "Wyszukiwanie…")
        #expect(AnnouncementTexts.updatingProviders == "Aktualizowanie dostawców…")
        #expect(AnnouncementTexts.checkingProviders == "Sprawdzanie aktualizacji dostawców…")
        #expect(AnnouncementTexts.loadingArchiveDays(year: 1995, month: 3, monthName: "Marzec") == "Ładowanie dni: marzec 1995…")
        #expect(AnnouncementTexts.loadingArchiveStations(day: day("1995-03-01"), today: fixtureToday) == "Ładowanie stacji: środa, 1 marca 1995…")
        #expect(AnnouncementTexts.loadingArchiveStations(day: fixtureToday, today: fixtureToday) == "Ładowanie stacji: dziś, wtorek, 8 grudnia…")
    }

    @Test func errorsAndFavorites() {
        #expect(AnnouncementTexts.error("Brak połączenia.") == "Błąd: Brak połączenia.")
        #expect(UIText.searchError("Brak połączenia.") == "Błąd wyszukiwania: Brak połączenia.")
        #expect(UIText.providersUpdateError("x") == "Błąd aktualizacji dostawców: x")
        #expect(AnnouncementTexts.favoriteAdded("TVP 1") == "Dodano do ulubionych: TVP 1")
        #expect(AnnouncementTexts.favoriteRemoved("Radio: Polskie Radio Jedynka") == "Usunięto z ulubionych: Radio: Polskie Radio Jedynka")
        #expect(UIText.errorDetails("x") == "Błąd:\nx")
        #expect(UIText.nowTvErrorDetails("x") == "Błąd:\nx\n\nUżyj przycisku Odśwież, aby spróbować ponownie.")
    }

    @Test func searchFinishedTexts() throws {
        let online: SearchResults = try fixtureResult("search.json")
        let more: SearchResults = try fixtureResult("search_more.json")
        let local: SearchResults = try fixtureResult("search--local.json")
        let emptyQuery: SearchResults = try fixtureResult("search--empty-query.json")
        #expect(AnnouncementTexts.searchFinished(online) == "Znaleziono 100 wyników online. Dostępna jest następna strona.")
        #expect(AnnouncementTexts.searchFinished(more) == "Znaleziono 104 wyniki online.")
        #expect(AnnouncementTexts.searchFinished(local)
            == "Znaleziono 2 wyniki w pobranych danych. Nie udało się połączyć z serwerem wyszukiwania.")
        #expect(AnnouncementTexts.searchFinished(emptyQuery) == "Wpisz frazę i naciśnij Szukaj.")
        let noneOnline = SearchResults(searchId: "search-3", query: "xyz", mode: .online, count: 0, statusText: "Brak wyników (online).", sources: [], days: [])
        #expect(AnnouncementTexts.searchFinished(noneOnline) == "Brak wyników (online).")
        let noneLocal = SearchResults(
            searchId: "search-4", query: "xyz", mode: .local, count: 0,
            warning: "Brak klucza API.", statusText: "Brak wyników (w pobranych danych).", sources: [], days: []
        )
        #expect(AnnouncementTexts.searchFinished(noneLocal) == "Brak wyników (w pobranych danych). Brak klucza API.")
        let one = SearchResults(searchId: "search-5", query: "xyz", mode: .online, count: 1, statusText: "", sources: [], days: [])
        #expect(AnnouncementTexts.searchFinished(one) == "Znaleziono 1 wynik online.")
    }

    @Test func moreResultsAndAnalysisTexts() {
        #expect(AnnouncementTexts.moreResultsLoaded(added: 4, total: 104) == "Dodano 4 wyniki. Razem: 104.")
        #expect(AnnouncementTexts.moreResultsLoaded(added: 1, total: 101) == "Dodano 1 wynik. Razem: 101.")
        #expect(AnnouncementTexts.moreResultsLoaded(added: 0, total: 100) == "Brak kolejnych wyników. Razem: 100.")
        // Nowe wiersze bieżącego widoku albo ich brak.
        #expect(AnnouncementTexts.moreResultsLoaded(added: 100, total: 200, newRows: 1, byDay: false)
            == "Dodano 100 wyników. Razem: 200. Nowe stacje: 1.")
        #expect(AnnouncementTexts.moreResultsLoaded(added: 100, total: 200, newRows: 0, byDay: false)
            == "Dodano 100 wyników. Razem: 200. Bez nowych stacji, wyniki doszły do stacji z listy.")
        #expect(AnnouncementTexts.moreResultsLoaded(added: 62, total: 262, newRows: 6, byDay: true)
            == "Dodano 62 wyniki. Razem: 262. Nowe dni: 6.")
        #expect(AnnouncementTexts.moreResultsLoaded(added: 2, total: 102, newRows: 0, byDay: true)
            == "Dodano 2 wyniki. Razem: 102. Bez nowych dni, wyniki doszły do dni z listy.")
        #expect(AnnouncementTexts.moreResultsLoaded(added: 0, total: 100, newRows: 0, byDay: false) == "Brak kolejnych wyników. Razem: 100.")
        #expect(AnnouncementTexts.analysisFinished(stations: 3, days: 4) == "Analiza udogodnień zakończona: 3 stacje, 4 dni.")
        #expect(AnnouncementTexts.analysisFinished(stations: 1, days: 1) == "Analiza udogodnień zakończona: 1 stacja, 1 dzień.")
        #expect(AnnouncementTexts.analysisFinished(stations: 73, days: 30) == "Analiza udogodnień zakończona: 73 stacje, 30 dni.")
        #expect(AnnouncementTexts.analysisProgress(percent: 50) == "Analizowanie udogodnień: 50 procent.")
    }

    @Test func analysisMilestonesEveryQuarter() {
        #expect(AnnouncementPolicy.analysisMilestone(previousPercent: nil, currentPercent: 10) == nil)
        #expect(AnnouncementPolicy.analysisMilestone(previousPercent: nil, currentPercent: 25) == 25)
        #expect(AnnouncementPolicy.analysisMilestone(previousPercent: 25, currentPercent: 40) == nil)
        #expect(AnnouncementPolicy.analysisMilestone(previousPercent: 25, currentPercent: 55) == 50)
        #expect(AnnouncementPolicy.analysisMilestone(previousPercent: nil, currentPercent: 80) == 75)
        #expect(AnnouncementPolicy.analysisMilestone(previousPercent: 50, currentPercent: 99) == 75)
        #expect(AnnouncementPolicy.analysisMilestone(previousPercent: 75, currentPercent: 100) == nil)
        #expect(AnnouncementPolicy.analysisMilestone(previousPercent: nil, currentPercent: 100) == nil)
    }

    @Test func startDelayRule() {
        let policy = AnnouncementPolicy()
        #expect(policy.startDelay == .seconds(1))
    }

    @Test func prioritiesByKind() {
        #expect(Announcement.started("a").priority == .low)
        #expect(Announcement.progress("a").priority == .low)
        #expect(Announcement.finished("a").priority == .normal)
        #expect(Announcement.info("a").priority == .normal)
        #expect(Announcement.failed("a").priority == .high)
    }

    @Test func constantTextsFromDesktop() {
        #expect(UIText.liveOnlyToggle == "Pokaż tylko programy na żywo")
        #expect(UIText.liveOnlyDisabled == "Wyłączono filtr programów sportowych na żywo.")
        #expect(UIText.filtersSaveFailed == "Nie udało się zapisać filtrów.")
        #expect(UIText.searchFiltersSaveFailed == "Nie udało się zapisać filtrów wyszukiwania.")
        #expect(UIText.titleRequired == "Tytuł jest wymagany.")
        #expect(UIText.descriptionRequired == "Opis jest wymagany.")
        #expect(UIText.showMore == "Pokaż więcej")
        #expect(UIText.retry == "Spróbuj ponownie")
        #expect(UIText.resultsLabel(3) == "Wyniki: 3")
        // Pociągnij-aby-odświeżyć ma odpowiednik w przycisku i w menu (reguła dostępności 7).
        #expect(UIText.refresh == "Odśwież")
        #expect(UIText.forceRefresh == "Wymuś odświeżenie")
        #expect(UIText.updateProviders == "Aktualizuj dostawców")
        #expect(UIText.clearCache == "Wyczyść cache")
        #expect([UIText.byChannel, UIText.byDay, UIText.byCategory] == ["wg kanałów", "wg dni", "wg kategorii"])
        #expect(UIText.nowTvTitle == "Teraz w TV")
        #expect(UIText.liveOnlyHint == "Ogranicz kategorię Sport do transmisji oznaczonych jako na żywo w Teleman.pl")
        #expect(UIText.searchHint == "Wyszukiwanie online (jeśli dostępne) z fallbackiem na lokalny cache.")
        #expect(UIText.feedbackEmailField == "E-mail (opcjonalnie)")
        #expect(UIText.feedbackIncludeLog == "Dołącz log")
    }
}

/// Zakładki paska aplikacji i teksty szkieletu (menu „Więcej”, nagłówki list).
@Suite("Zakładki i teksty szkieletu")
struct ShellTextTests {
    @Test func tabTitlesAndLabels() {
        #expect(AppTab.allCases.map(\.title) == ["Telewizja", "Udogodnienia", "Radio", "Ulubione", "Szukaj"])
        #expect(AppTab.accessibility.accessibilityLabel == "Programy TV z udogodnieniami")
        #expect(AppTab.accessibility.userInputLabels == ["Udogodnienia", "Programy TV z udogodnieniami"])
        #expect(AppTab.radio.userInputLabels == ["Radio"])
        #expect(AppTab(launchValue: "Radio") == .radio)
        #expect(AppTab(launchValue: "nie-ma") == nil)
    }

    @Test func shellTextsHaveNoEmojiOrSlashes() {
        let texts = [
            ShellText.moreMenu, ShellText.dataSection, ShellText.helpSection, ShellText.refresh,
            ShellText.forceRefresh, ShellText.updateProviders, ShellText.clearCache, ShellText.feedback,
            ShellText.about, ShellText.archive,
        ] + AppTab.allCases.flatMap { [$0.title, $0.accessibilityLabel] }
        for text in texts {
            expectBrailleFriendly(text)
            #expect(!text.contains("/"), "ukośnik byłby czytany na głos: \(text)")
        }
        #expect(ShellText.feedback == "Zgłoś błąd lub sugestię")
    }
}
