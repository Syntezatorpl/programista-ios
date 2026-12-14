import Foundation
import Testing

@testable import ProgramistaKit

@Suite("Przypomnienia: teksty (sekcja 10)")
struct ReminderTextTests {
    /// Odmiana „za…” (sekcja 10.2) — każda forma z projektu.
    @Test func inDurationForms() {
        #expect(ReminderText.inDuration(minutes: 1) == "za minutę")
        #expect(ReminderText.inDuration(minutes: 2) == "za 2 minuty")
        #expect(ReminderText.inDuration(minutes: 5) == "za 5 minut")
        #expect(ReminderText.inDuration(minutes: 22) == "za 22 minuty")
        #expect(ReminderText.inDuration(minutes: 60) == "za godzinę")
        #expect(ReminderText.inDuration(minutes: 65) == "za godzinę i 5 minut")
        #expect(ReminderText.inDuration(minutes: 90) == "za półtorej godziny")
        #expect(ReminderText.inDuration(minutes: 120) == "za 2 godziny")
        #expect(ReminderText.inDuration(minutes: 360) == "za 6 godzin")
        #expect(ReminderText.inDuration(minutes: 1440) == "za dzień")
    }

    @Test func durationEdgeForms() {
        #expect(ReminderText.duration(minutes: 12) == "12 minut")
        #expect(ReminderText.duration(minutes: 21) == "21 minut")
        #expect(ReminderText.duration(minutes: 24) == "24 minuty")
        #expect(ReminderText.duration(minutes: 270) == "4 godziny i 30 minut")
        #expect(ReminderText.duration(minutes: 1380) == "23 godziny")
        #expect(ReminderText.duration(minutes: 1565) == "dzień, 2 godziny i 5 minut")
        #expect(ReminderText.duration(minutes: 2880) == "2 dni")
        #expect(ReminderText.duration(minutes: 0) == "")
        #expect(ReminderText.everyDuration(minutes: 1) == "co minutę")
        #expect(ReminderText.everyDuration(minutes: 60) == "co godzinę")
        #expect(ReminderText.lastPeriod(minutes: 40) == "w ostatnich 40 minutach")
        #expect(ReminderText.lastPeriod(minutes: 80) == "w ostatnich 80 minutach")
        #expect(ReminderText.lastPeriod(minutes: 240) == "w ostatnich 4 godzinach")
        #expect(ReminderText.listJoined(["19:15", "19:20", "19:25", "19:30"]) == "19:15, 19:20, 19:25 i 19:30")
    }

    /// Nazwa szybkiej opcji dla każdej pozycji skali (sekcja 4.2).
    @Test func quickActionForEveryScalePosition() {
        let expected = [
            "Przypomnij w chwili rozpoczęcia", "Przypomnij 5 minut przed", "Przypomnij 10 minut przed",
            "Przypomnij 15 minut przed", "Przypomnij 30 minut przed", "Przypomnij 45 minut przed",
            "Przypomnij godzinę przed", "Przypomnij półtorej godziny przed", "Przypomnij 2 godziny przed",
            "Przypomnij 3 godziny przed", "Przypomnij 6 godzin przed", "Przypomnij 12 godzin przed",
            "Przypomnij dzień przed",
        ]
        #expect(ReminderScale.leadMinutes.map(ReminderText.quickAction) == expected)
    }

    /// Wartość suwaka czytana jako czas (sekcja 5.2) — bez procentów.
    @Test func sliderValues() {
        #expect(ReminderText.leadValue(minutes: 15) == "15 minut przed emisją")
        #expect(ReminderText.leadValue(minutes: 30) == "30 minut przed emisją")
        #expect(ReminderText.leadValue(minutes: 5) == "5 minut przed emisją")
        #expect(ReminderText.leadValue(minutes: 60) == "godzinę przed emisją")
        #expect(ReminderText.leadValue(minutes: 90) == "półtorej godziny przed emisją")
        #expect(ReminderText.leadValue(minutes: 1440) == "dzień przed emisją")
        #expect(ReminderText.leadValue(minutes: 0) == "w chwili rozpoczęcia")
        #expect(ReminderIntervalChoice.all.map(\.label) == [
            "2 minuty", "5 minut", "10 minut", "15 minut", "30 minut", "godzinę",
        ])
    }

    /// Podsumowania słowne (sekcja 5.3) — przykłady z projektu.
    @Test func timingSummaries() {
        #expect(ReminderText.timingSummary(ReminderTiming(leadMinutes: 15)) == "Jedno przypomnienie 15 minut przed emisją.")
        #expect(ReminderText.timingSummary(ReminderTiming(leadMinutes: 15, intervalMinutes: 5))
            == "Pierwsze przypomnienie 15 minut przed emisją, potem co 5 minut, razem 4. Ostatnie w chwili rozpoczęcia.")
        #expect(ReminderText.timingSummary(ReminderTiming(leadMinutes: 1440, intervalMinutes: 5))
            == "Pierwsze przypomnienie dzień przed emisją, potem co 5 minut w ostatnich 40 minutach, razem 10. Ostatnie w chwili rozpoczęcia.")
        #expect(ReminderText.timingSummary(ReminderTiming(leadMinutes: 45, intervalMinutes: 10))
            == "Pierwsze przypomnienie 45 minut przed emisją, potem co 10 minut, razem 5. Ostatnie 5 minut przed emisją.")
        #expect(ReminderText.timingSummary(ReminderTiming(leadMinutes: 1440, intervalMinutes: 2))
            == "Pierwsze przypomnienie dzień przed emisją, potem co 2 minuty w ostatnich 16 minutach, razem 10. Ostatnie w chwili rozpoczęcia.")
        #expect(ReminderText.timingSummary(ReminderTiming(leadMinutes: 1440, intervalMinutes: 60))
            == "Pierwsze przypomnienie dzień przed emisją, potem co godzinę w ostatnich 8 godzinach, razem 10. Ostatnie w chwili rozpoczęcia.")
        #expect(ReminderText.timingSummary(ReminderTiming(leadMinutes: 10, intervalMinutes: 15)) == "Jedno przypomnienie 10 minut przed emisją.")
        #expect(ReminderText.timingSummary(ReminderTiming(leadMinutes: 0)) == "Jedno przypomnienie w chwili rozpoczęcia.")
    }

    /// Szczegóły programu (sekcja 10.1).
    @Test func detailsTexts() {
        #expect(ReminderText.detailsState(ReminderTiming(leadMinutes: 15), firstAt: time("19:15")) == "15 minut przed emisją, o 19:15.")
        #expect(ReminderText.detailsState(ReminderTiming(leadMinutes: 15, intervalMinutes: 5), firstAt: time("19:15"))
            == "15 minut przed emisją, o 19:15, potem co 5 minut.")
        #expect(ReminderText.detailsState(ReminderTiming(leadMinutes: 0), firstAt: time("19:30")) == "W chwili rozpoczęcia, o 19:30.")
        #expect(ReminderText.detailsState(ReminderTiming(leadMinutes: 1440), firstAt: time("19:30"), dayOffset: -1)
            == "Dzień przed emisją, o 19:30 poprzedniego dnia.")
        #expect(ReminderText.detailsNone == "Bez przypomnienia.")
        #expect(ReminderText.unavailable(.noStartTime) == "Przypomnienie niedostępne: brak godziny emisji.")
        #expect(ReminderText.unavailable(.onAir) == "Przypomnienie niedostępne: program jest emitowany teraz.")
        #expect(ReminderText.unavailable(.ended) == "Przypomnienie niedostępne: emisja już minęła.")
        #expect(ReminderText.unavailable(.startingSoon) == "Przypomnienie niedostępne: program rozpocznie się za chwilę.")
        #expect(ReminderText.unavailable(.archive) == nil)
    }

    /// Arkusz (sekcja 4.3): podsumowanie z godzinami.
    @Test func sheetSummaries() {
        let four = ["19:15", "19:20", "19:25", "19:30"].map { (time: time($0), dayOffset: 0) }
        #expect(ReminderText.scheduleSummary(times: four, leadPassed: false, minutesToStart: 60) == "Przypomnienia o 19:15, 19:20, 19:25 i 19:30.")
        #expect(ReminderText.scheduleSummary(times: [(time("19:15"), 0)], leadPassed: false, minutesToStart: 60) == "Przypomnienie o 19:15.")
        #expect(ReminderText.scheduleSummary(times: [(time("19:30"), 0)], leadPassed: true, minutesToStart: 7)
            == "Program rozpocznie się za 7 minut. Pierwsze przypomnienie o 19:30.")
        #expect(ReminderText.scheduleSummary(times: [(time("19:25"), 0), (time("19:30"), 0)], leadPassed: true, minutesToStart: 7)
            == "Program rozpocznie się za 7 minut. Przypomnienia o 19:25 i 19:30.")
        #expect(ReminderText.scheduleSummary(times: [(time("19:30"), -1), (time("19:25"), 0)], leadPassed: false, minutesToStart: 1500)
            == "Przypomnienia o 19:30 poprzedniego dnia i 19:25.")
    }

    /// Lista przypomnień i ustawienia (sekcje 8 i 10.1).
    @Test func listAndSettingsTexts() {
        #expect(ReminderText.removeAllQuestion(count: 5) == "Usunąć wszystkie przypomnienia (5)?")
        #expect(ReminderText.settingsRowValue(ReminderSettings(), authorization: .authorized) == "15 minut przed emisją")
        #expect(ReminderText.settingsRowValue(ReminderSettings(repeats: true), authorization: .notDetermined) == "15 minut przed emisją, co 5 minut")
        #expect(ReminderText.settingsRowValue(ReminderSettings(), authorization: .denied) == "powiadomienia wyłączone")
        #expect(ReminderText.rowTiming(ReminderTiming(leadMinutes: 15, intervalMinutes: 5)) == "15 minut przed, potem co 5 minut")
        #expect(ReminderText.rowTiming(ReminderTiming(leadMinutes: 0)) == "w chwili rozpoczęcia")
        #expect(ReminderText.annotationTimeChanged(from: time("19:25")) == "godzina zmieniona z 19:25")
        #expect(ReminderText.annotationOtherTitle("Sport") == "w ramówce jest teraz: Sport")
    }

    /// Treść powiadomień (sekcja 10.2).
    @Test func notificationTexts() {
        #expect(ReminderText.notificationBody(station: "TVP 1", start: time("19:30"), minutesBefore: 15, foreignZone: false)
            == "TVP 1, 19:30, rozpocznie się za 15 minut.")
        #expect(ReminderText.notificationBody(station: "TVP 1", start: time("19:30"), minutesBefore: 0, foreignZone: false)
            == "TVP 1, 19:30, rozpoczyna się teraz.")
        #expect(ReminderText.notificationBody(station: "TVP 1", start: time("19:30"), minutesBefore: 15, foreignZone: true)
            == "TVP 1, 19:30 czasu polskiego, rozpocznie się za 15 minut.")
    }

    /// Ogłoszenia (sekcje 4.6, 6.6, 8 i 10.3).
    @Test func announcementTexts() {
        #expect(ReminderText.added("Wiadomości", timing: ReminderTiming(leadMinutes: 15)) == "Ustawiono przypomnienie: Wiadomości, 15 minut przed.")
        #expect(ReminderText.added("Wiadomości", timing: ReminderTiming(leadMinutes: 15, intervalMinutes: 5))
            == "Ustawiono przypomnienie: Wiadomości, 15 minut przed, potem co 5 minut.")
        #expect(ReminderText.addedLate("Wiadomości", minutesToStart: 7) == "Ustawiono przypomnienie: Wiadomości. Program rozpocznie się za 7 minut.")
        #expect(ReminderText.removed("Wiadomości") == "Usunięto przypomnienie: Wiadomości.")
        #expect(ReminderText.changed("Wiadomości", timing: ReminderTiming(leadMinutes: 30)) == "Edytowano przypomnienie: Wiadomości, 30 minut przed.")
        #expect(ReminderText.changeReminder == "Edytuj przypomnienie…")
        #expect(ReminderText.addedNotificationsOff("Wiadomości") == "Ustawiono przypomnienie: Wiadomości. Powiadomienia są wyłączone w Ustawieniach.")
        #expect(ReminderText.removedMany(5) == "Usunięto przypomnienia: 5.")
        #expect(ReminderText.checked(5) == "Sprawdzono przypomnienia: 5.")
        #expect(ReminderText.timeChanged("Wiadomości", now: time("19:35")) == "Zmieniono godzinę przypomnienia: Wiadomości, teraz 19:35.")
        #expect(ReminderText.timesChanged(3) == "Zmieniono godziny przypomnień: 3.")
    }

    /// Etykiety VoiceOver (sekcje 4.3, 4.4 i 8).
    @Test func voiceOverLabels() {
        let item = scheduleItem(features: [.audioDescription])
        #expect(VoiceOverLabels.withReminderState(VoiceOverLabels.programRow(item), hasReminder: true)
            == "19:30, Wiadomości, magazyn informacyjny, audiodeskrypcja, z przypomnieniem")
        #expect(VoiceOverLabels.withReminderState(VoiceOverLabels.programRow(item), hasReminder: false) == VoiceOverLabels.programRow(item))
        #expect(VoiceOverLabels.withReminderState(VoiceOverLabels.searchResultRow(scheduleItem(kind: .tv)), hasReminder: true)
            == "19:30, Wiadomości, magazyn informacyjny, Telewizja, z przypomnieniem")
        let nowTv = NowTvItem(
            source: Station(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1"), start: time("19:30"), end: time("20:05"),
            title: "Wiadomości", subtitle: "magazyn informacyjny", isCurrent: false, status: "Za chwilę", summary: ""
        )
        #expect(VoiceOverLabels.withReminderState(VoiceOverLabels.nowTvRow(nowTv), hasReminder: true)
            == "od 19:30 do 20:05, TVP 1, Wiadomości, magazyn informacyjny, z przypomnieniem")
        let today = day("2026-12-10")
        #expect(VoiceOverLabels.reminderProgramHeader(title: "Wiadomości", stationName: "TVP 1", day: today, start: time("19:30"), today: today)
            == "Wiadomości, TVP 1, dziś 19:30")
        #expect(VoiceOverLabels.reminderProgramHeader(title: "Wiadomości", stationName: "TVP 1", day: today.adding(days: 1), start: time("19:30"), today: today)
            == "Wiadomości, TVP 1, jutro 19:30")
        #expect(VoiceOverLabels.reminderProgramHeader(title: "Wiadomości", stationName: "TVP 1", day: today.adding(days: 3), start: time("19:30"), today: today)
            == "Wiadomości, TVP 1, niedziela, 13 grudnia, 19:30")
        let reminder = makeReminder(tvCandidate(reminderItem("19:30")))
        #expect(VoiceOverLabels.reminderRow(reminder, timingText: "15 minut przed, potem co 5 minut", annotations: ["godzina zmieniona z 19:25"])
            == "19:30, Wiadomości, TVP 1, 15 minut przed, potem co 5 minut, godzina zmieniona z 19:25")
    }

    /// Wszystkie stałe i przykładowe teksty: bez emoji, do 160 znaków, bez cyfry „1” przed
    /// rzeczownikiem czasu („1 minutę”, „1 godzinę”).
    @Test func allTextsAreShortAndPlain() {
        let timing = ReminderTiming(leadMinutes: 1440, intervalMinutes: 5)
        var texts: [String] = [
            ReminderText.chooseTime, ReminderText.removeReminder, ReminderText.changeReminder, ReminderText.rowState,
            ReminderText.leadSliderLabel, ReminderText.leadFootnote, ReminderText.repeatToggle, ReminderText.intervalPicker,
            ReminderText.repeatDisabledHint, ReminderText.detailsHeading, ReminderText.detailsNone, ReminderText.sheetTitle,
            ReminderText.setReminder, ReminderText.save, ReminderText.cancel, ReminderText.remindersTitle,
            ReminderText.notificationSettings, ReminderText.removeAll, ReminderText.removeAllConfirm, ReminderText.emptyList,
            ReminderText.annotationMissing, ReminderText.annotationUnverified, ReminderText.consentHeading,
            ReminderText.timeHeading, ReminderText.repeatHeading, ReminderText.statusAuthorized,
            ReminderText.statusNotDetermined, ReminderText.statusDenied, ReminderText.allowNotifications,
            ReminderText.openSettings, ReminderText.deniedAlertTitle, ReminderText.deniedAlertMessage, ReminderText.notNow,
            ReminderText.saveFailed, ReminderText.scheduleFailed, ReminderText.fileUnreadable, ReminderText.alreadyRemoved,
            ReminderText.stopAction, ReminderText.hiddenPreviewPlaceholder, ReminderText.guardianTitle,
            ReminderText.guardianBody, ReminderText.checking, ReminderText.timingSummary(timing),
            ReminderText.removeAllQuestion(count: 120), ReminderText.addedNotificationsOff("Wiadomości"),
            ReminderText.notificationBody(station: "Polskie Radio Jedynka", start: time("19:30"), minutesBefore: 1435, foreignZone: true),
        ]
        texts += ReminderScale.leadMinutes.map(ReminderText.quickAction)
        texts += ReminderScale.leadMinutes.map(ReminderText.leadValue)
        texts += (1...1440).map(ReminderText.inDuration)
        texts += [ReminderOption.chooseTime, .remove, .change, .quickAdd(leadMinutes: 5)].map(\.name)
        for text in texts {
            #expect(text.count <= 160, "za długi: \(text)")
            #expect(!TranscriptText.containsEmoji(text), "emoji: \(text)")
            #expect(!text.contains(" 1 minutę"), "cyfra 1: \(text)")
            #expect(!text.contains(" 1 godzinę"), "cyfra 1: \(text)")
            #expect(!text.contains("Przypomnij 1 "), "cyfra 1: \(text)")
        }
        #expect(ReminderText.emptyList == "Nie ustawiono żadnych przypomnień. Przypomnienie ustawisz z czynności programu albo w jego szczegółach.")
        #expect(ReminderText.statusDenied == "Powiadomienia: wyłączone w Ustawieniach. Przypomnienia nie będą się pojawiać.")
        #expect(ReminderText.deniedAlertMessage == "Przypomnienie zapisano, ale pojawi się dopiero po włączeniu powiadomień dla Programisty w Ustawieniach.")
        #expect(ReminderText.guardianBody == "Otwórz Programistę, aby zaplanować kolejne przypomnienia.")
        #expect(ReminderText.fileUnreadable == "Nie udało się odczytać zapisanych przypomnień. Zachowano kopię pliku.")
        #expect(ReminderText.leadFootnote == "Zmiana dotyczy też ustawionych przypomnień, którym nie wybrano innego czasu.")
        #expect(ReminderText.repeatDisabledHint == "Odstępy działają, gdy przypomnienie jest przed emisją.")
    }
}
