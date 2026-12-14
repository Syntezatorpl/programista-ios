import Foundation
import Testing

@testable import ProgramistaKit

@Suite("Przypomnienia: klucze programów")
struct ReminderKeyTests {
    @Test func titleNormalization() {
        #expect(ReminderNormalization.title("  Wiadomości. ") == "wiadomości")
        #expect(ReminderNormalization.title("Kawa  czy\therbata?") == "kawa czy herbata?")
        #expect(ReminderNormalization.title("Teleexpress...") == "teleexpress")
        #expect(ReminderNormalization.stationName("TV: TVP 1") == "tvp 1")
        #expect(ReminderNormalization.stationName("TVP 1 (Telewizja)") == "tvp 1")
        #expect(ReminderNormalization.stationName("TVP 1 (TV z udogodnieniami)") == "tvp 1")
        #expect(ReminderNormalization.displayStationName("Radio: Polskie Radio Jedynka") == "Polskie Radio Jedynka")
    }

    /// Ten sam program z Telewizji, Ulubionych (pole `favorite`), wyszukiwania i „Teraz w TV”
    /// ma ten sam klucz; z udogodnień — ten sam klucz luźny.
    @Test func sameProgramFromEveryScreen() {
        let tv = tvCandidate(reminderItem("19:30"))

        let favoritesStation = Station(
            providerId: "favorites", sourceId: #"{"k":"tv","p":"teleman","s":"TVP-1"}"#, name: "TV: TVP 1",
            isFavorite: true, favorite: FavoriteEntry(kind: .tv, providerId: "teleman", sourceId: "TVP-1", name: "TVP 1")
        )
        let favoriteItem = reminderItem("19:30", station: Station(providerId: "favorites", sourceId: favoritesStation.sourceId, name: "TV: TVP 1"))
        let favorite = ReminderCandidates.forList([favoriteItem], source: .schedule(kind: .favorites, station: favoritesStation, day: day("2026-12-10")), zone: reminderZone)[0]
        #expect(favorite.stationKey == ReminderStationKey(kind: .tv, providerId: "teleman", sourceId: "TVP-1"))
        #expect(favorite.stationName == "TVP 1")
        #expect(favorite.source == .schedule(kind: .favorites))
        #expect(favorite.programKey == tv.programKey)

        let searchItem = reminderItem("19:30", "Wiadomości.", station: Station(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1 (Telewizja)"), kind: .tv, kindLabel: "Telewizja")
        let searchSource = SearchSource(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1 (Telewizja)", kind: .tv, kindLabel: "Telewizja")
        let search = ReminderCandidates.forList([searchItem], source: .search(searchId: "s1", source: searchSource, day: day("2026-12-10")), zone: reminderZone)[0]
        #expect(search.source == .search)
        #expect(!search.isVerified)
        #expect(search.stationName == "TVP 1")
        #expect(search.programKey == tv.programKey)

        let nowTv = ReminderCandidates.forNowTv(
            NowTvItem(source: Station(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1"), start: time("19:30"), end: time("20:05"),
                      title: "Wiadomości", isCurrent: false, status: "Za chwilę", summary: ""),
            now: warsaw("2026-12-10", "18:30"), zone: reminderZone
        )
        #expect(nowTv.programKey == tv.programKey)

        let category = ReminderCandidates.forList([reminderItem("19:30")], source: .category(categoryId: "popularne", station: tvp1, day: day("2026-12-10"), liveOnly: false), zone: reminderZone)[0]
        #expect(category.programKey == tv.programKey)
        #expect(category.source == .category(categoryId: "popularne"))

        let accessibilityStation = Station(providerId: "tvp", sourceId: "tvp1", name: "TVP 1")
        let accessibility = ReminderCandidates.forList(
            [reminderItem("19:30", station: accessibilityStation)],
            source: .schedule(kind: .tvAccessibility, station: accessibilityStation, day: day("2026-12-10")), zone: reminderZone
        )[0]
        #expect(accessibility.programKey != tv.programKey)
        #expect(accessibility.looseKey == tv.looseKey)
    }

    /// Ulubione bez pola `favorite` — klucz z identyfikatora wpisu.
    @Test func favoriteWithoutEntryFallsBackToIdentifier() {
        let station = Station(providerId: "favorites", sourceId: #"{"k":"radio","p":"polskieradio","s":"jedynka"}"#, name: "Radio: Polskie Radio Jedynka")
        let item = reminderItem("09:00", "Lato z radiem", station: station)
        let candidate = ReminderCandidates.forList([item], source: .schedule(kind: .favorites, station: station, day: day("2026-12-10")), zone: reminderZone)[0]
        #expect(candidate.stationKey == ReminderStationKey(kind: .radio, providerId: "polskieradio", sourceId: "jedynka"))
        #expect(candidate.stationName == "Polskie Radio Jedynka")
    }

    /// Wycinek transmisji na żywo przy kanale sportowym — źródło jak kategoria Sport.
    @Test func liveSliceUsesSportCategory() {
        let station = Station(providerId: "teleman", sourceId: "TVP-Sport", name: "TVP Sport")
        let candidate = ReminderCandidates.forList(
            [reminderItem("20:00", "Mecz", station: station)], source: .schedule(kind: .tv, station: station, day: day("2026-12-10")),
            showsLiveOnly: true, zone: reminderZone
        )[0]
        #expect(candidate.source == .category(categoryId: "sport"))
        let reminder = makeReminder(candidate)
        #expect(reminder.detailsSource == .category(item: reminderItem("20:00", "Mecz", station: station)))
    }

    /// Źródło szczegółów odpowiada `ProgramDetailsModel.Source` listy.
    @Test func detailsSourceForEveryOrigin() {
        let item = reminderItem("19:30")
        #expect(makeReminder(tvCandidate(item)).detailsSource == .schedule(kind: .tv, item: item))
        let nowTvItem = NowTvItem(source: Station(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1"), start: time("19:30"), end: nil,
                                  title: "Wiadomości", isCurrent: false, status: "Za chwilę", summary: "")
        let nowTv = makeReminder(ReminderCandidates.forNowTv(nowTvItem, now: warsaw("2026-12-10", "18:30"), zone: reminderZone))
        #expect(nowTv.detailsSource == .nowTv(item: nowTvItem))
    }
}
