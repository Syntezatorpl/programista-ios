import Foundation
import Testing

@testable import ProgramistaKit

@MainActor
@Suite("Przypomnienia: modele ekranów")
struct ReminderScreenModelTests {
    @Test func sheetForNewReminder() async {
        let env = ReminderEnvironment(now: warsaw("2026-12-10", "18:00"))
        await env.service.start()
        let sheet = ReminderSheetModel(candidate: tvCandidate(reminderItem("19:30")), service: env.service)
        #expect(sheet.title == "Przypomnienie")
        #expect(sheet.headerLabel == "Wiadomości, TVP 1, dziś 19:30")
        #expect(sheet.draftLeadIndex == 3)
        #expect(sheet.leadValueText == "15 minut przed emisją")
        #expect(sheet.confirmTitle == "Ustaw przypomnienie")
        #expect(!sheet.showsRemove)
        #expect(sheet.summaryText == "Przypomnienie o 19:15.")
        sheet.repeats = true
        #expect(sheet.showsIntervalPicker)
        #expect(sheet.summaryText == "Przypomnienia o 19:15, 19:20, 19:25 i 19:30.")
        sheet.leadPosition = 4
        #expect(sheet.leadValueText == "30 minut przed emisją")
        sheet.leadPosition = 0
        #expect(!sheet.canRepeat)
        #expect(sheet.repeatDisabledHint == "Odstępy działają, gdy przypomnienie jest przed emisją.")
        #expect(sheet.summaryText == "Przypomnienie o 19:30.")
        sheet.leadPosition = 12
        sheet.repeats = false
        #expect(sheet.summaryText == "Program rozpocznie się za półtorej godziny. Pierwsze przypomnienie o 19:30.")
        sheet.leadPosition = 3
        let result = await sheet.confirm()
        #expect(result.status == .done)
        #expect(env.service.reminders[0].customTiming == ReminderTiming(leadMinutes: 15))
    }

    @Test func sheetForChange() async throws {
        let env = ReminderEnvironment(now: warsaw("2026-12-10", "18:00"))
        await env.service.start()
        let id = try #require(await env.service.add(tvCandidate(reminderItem("19:30")), timing: ReminderTiming(leadMinutes: 30, intervalMinutes: 10)).reminderID)
        let sheet = try #require(ReminderSheetModel(reminderID: id, service: env.service))
        #expect(sheet.confirmTitle == "Zapisz")
        #expect(sheet.showsRemove)
        #expect(sheet.draftLeadMinutes == 30)
        #expect(sheet.repeats)
        #expect(sheet.intervalMinutes == 10)
        #expect(sheet.intervalValueText == "10 minut")
        sheet.intervalMinutes = 5
        #expect(await sheet.confirm().announcement == "Edytowano przypomnienie: Wiadomości, 30 minut przed, potem co 5 minut.")
        #expect(await sheet.remove().announcement == "Usunięto przypomnienie: Wiadomości.")
        #expect(ReminderSheetModel(reminderID: id, service: env.service) == nil)
    }

    @Test func remindersListSectionsAndRows() async throws {
        let env = ReminderEnvironment(now: warsaw("2026-12-10", "18:00"))
        await env.service.start()
        let list = RemindersListModel(service: env.service)
        #expect(list.isEmpty)
        #expect(list.emptyText == "Nie ustawiono żadnych przypomnień. Przypomnienie ustawisz z czynności programu albo w jego szczegółach.")
        _ = await env.service.add(tvCandidate(reminderItem("19:30")), timing: ReminderTiming(leadMinutes: 15, intervalMinutes: 5))
        _ = await env.service.quickAdd(tvCandidate(reminderItem("09:00", "Kawa", day: "2026-12-11")))
        let sections = list.sections
        #expect(sections.map(\.header) == ["Dziś, czwartek, 10 grudnia", "Jutro, piątek, 11 grudnia"])
        #expect(sections[0].rows[0].accessibilityLabel == "19:30, Wiadomości, TVP 1, 15 minut przed, potem co 5 minut")
        #expect(sections[1].rows[0].accessibilityLabel == "09:00, Kawa, TVP 1, 15 minut przed")
        #expect(sections[0].rows[0].options.map(\.name) == ["Usuń przypomnienie", "Edytuj przypomnienie…"])
        #expect(list.settingsRowTitle == "Ustawienia powiadomień")
        #expect(list.settingsRowValue == "15 minut przed emisją")
        #expect(list.removeAllQuestion == "Usunąć wszystkie przypomnienia (2)?")
        #expect(list.removeAllTitle == "Usuń wszystkie przypomnienia")
        let ids = list.rowIDs
        #expect(list.focusAfterRemoving(ids[0], from: ids) == ids[1])
        #expect(list.focusAfterRemoving(ids[1], from: ids) == ids[0])
        #expect(list.focusAfterRemoving(ids[0], from: [ids[0]]) == nil)
    }

    @Test func notificationSettingsModel() async {
        let env = ReminderEnvironment(authorization: .notDetermined, answer: .authorized)
        await env.service.start()
        let settings = NotificationSettingsModel(service: env.service)
        #expect(settings.statusText == "Powiadomienia: brak zgody")
        #expect(settings.statusAction == .requestAuthorization)
        #expect(settings.statusActionTitle == "Zezwól na powiadomienia")
        #expect(settings.leadValueText == "15 minut przed emisją")
        #expect(settings.summaryText == "Jedno przypomnienie 15 minut przed emisją.")
        await settings.requestAuthorization()
        #expect(settings.statusText == "Powiadomienia: włączone")
        #expect(settings.statusAction == nil)
        settings.leadPosition = 12
        #expect(settings.leadValueText == "dzień przed emisją")
        await settings.commitLead()
        await settings.setRepeats(true)
        #expect(settings.summaryText == "Pierwsze przypomnienie dzień przed emisją, potem co 5 minut w ostatnich 40 minutach, razem 10. Ostatnie w chwili rozpoczęcia.")
        await settings.setInterval(60)
        #expect(settings.intervalValueText == "godzinę")
        #expect(env.service.settings == ReminderSettings(leadMinutes: 1440, repeats: true, intervalMinutes: 60))
        await env.scheduler.setAuthorization(.denied)
        await settings.refresh()
        #expect(settings.statusText == "Powiadomienia: wyłączone w Ustawieniach. Przypomnienia nie będą się pojawiać.")
        #expect(settings.statusActionTitle == "Otwórz Ustawienia")
        #expect(RemindersListModel(service: env.service).settingsRowValue == "powiadomienia wyłączone")
        settings.leadPosition = 0
        #expect(!settings.canRepeat)
        #expect(settings.repeatDisabledHint == "Odstępy działają, gdy przypomnienie jest przed emisją.")
    }

    /// Widoki wiążą suwak przez `$model.leadPosition` (`Bindable`), więc wspólna pozycja suwaka
    /// musi być zapisywalna przez ścieżkę klucza w obu modelach.
    @Test func leadPositionIsWritableThroughKeyPath() async throws {
        let env = ReminderEnvironment()
        await env.service.start()
        let sheetPosition: ReferenceWritableKeyPath<ReminderSheetModel, Double> = \.leadPosition
        let settingsPosition: ReferenceWritableKeyPath<NotificationSettingsModel, Double> = \.leadPosition
        let sheet = ReminderSheetModel(candidate: tvCandidate(reminderItem("19:30")), service: env.service)
        sheet[keyPath: sheetPosition] = 40
        #expect(sheet.draftLeadIndex == ReminderScale.maximumLeadIndex)
        let settings = NotificationSettingsModel(service: env.service)
        settings[keyPath: settingsPosition] = -3
        #expect(settings.draftLeadIndex == 0)
    }
}
