import Foundation
import Testing

@testable import ProgramistaKit

@Suite("Przypomnienia: plik przypomnienia.json")
struct ReminderStoreTests {
    private func sampleFile() -> ReminderFile {
        let candidate = tvCandidate(reminderItem("19:30", subtitle: "magazyn informacyjny"))
        var custom = makeReminder(candidate, timing: ReminderTiming(leadMinutes: 30, intervalMinutes: 5))
        custom.check = ReminderCheck(date: warsaw("2026-12-10", "09:00"), result: .timeChanged(from: time("19:25")))
        let nowTv = ReminderCandidates.forNowTv(
            NowTvItem(source: Station(providerId: "teleman", sourceId: "TVP-2", name: "TVP 2"), start: time("20:05"), end: nil,
                      title: "Film", isCurrent: false, status: "Za chwilę", summary: "Status: Rozpocznie się za chwilę"),
            now: warsaw("2026-12-10", "19:00"), zone: reminderZone
        )
        let noInterval = makeReminder(tvCandidate(reminderItem("21:00", "Sport")), timing: ReminderTiming(leadMinutes: 10))
        return ReminderFile(
            settings: ReminderSettings(leadMinutes: 30, repeats: true, intervalMinutes: 10, deniedAlertShown: true),
            reminders: [custom, makeReminder(nowTv), noInterval]
        )
    }

    @Test func saveAndLoadRoundTrip() throws {
        let store = ReminderStore(directory: reminderTemporaryDirectory())
        let file = sampleFile()
        try store.save(file)
        let loaded = store.load(zone: reminderZone)
        #expect(!loaded.isReadOnly)
        #expect(loaded.problem == nil)
        #expect(loaded.file == file)
        #expect(loaded.file.reminders[1].program == file.reminders[1].program)
        #expect(loaded.file.reminders[2].customTiming == ReminderTiming(leadMinutes: 10))
    }

    /// Klucze i wartości z projektu: `wersja`, `ustawienia`, `przypomnienia`, `poczatek` z przesunięciem,
    /// brak `wyprzedzenie_min` przy czasie domyślnym, `odstep_min: null` bez odstępów.
    @Test func jsonFormat() throws {
        let store = ReminderStore(directory: reminderTemporaryDirectory())
        var file = sampleFile()
        file.reminders.append(makeReminder(tvCandidate(reminderItem("22:00", "Domyślny"))))
        try store.save(file)
        let json = try JSONValue(data: Data(contentsOf: store.fileURL))
        #expect(json["wersja"] == JSONValue.number(1))
        #expect(json["ustawienia"]?["wyprzedzenie_min"] == JSONValue.number(30))
        #expect(json["ustawienia"]?["odstepy"] == JSONValue.bool(true))
        #expect(json["ustawienia"]?["odstep_min"] == JSONValue.number(10))
        #expect(json["ustawienia"]?["zapytano_o_zgode"] == JSONValue.bool(true))
        guard case .array(let reminders)? = json["przypomnienia"] else {
            Issue.record("brak listy przypomnień")
            return
        }
        #expect(reminders.count == 4)
        let first = reminders[0]
        #expect(first["poczatek"] == JSONValue.string("2026-12-10T19:30:00+01:00"))
        #expect(first["dzien"] == JSONValue.string("2026-12-10"))
        #expect(first["start"] == JSONValue.string("19:30"))
        #expect(first["klucz_stacji"]?["rodzaj"] == JSONValue.string("tv"))
        #expect(first["klucz_stacji"]?["provider_id"] == JSONValue.string("teleman"))
        #expect(first["klucz_stacji"]?["source_id"] == JSONValue.string("TVP-1"))
        #expect(first["zrodlo"]?["typ"] == JSONValue.string("schedule"))
        #expect(first["zrodlo"]?["rodzaj"] == JSONValue.string("tv"))
        #expect(first["wyprzedzenie_min"] == JSONValue.number(30))
        #expect(first["odstep_min"] == JSONValue.number(5))
        #expect(first["uzgodnienie"]?["wynik"] == JSONValue.string("zmieniona_godzina"))
        #expect(first["uzgodnienie"]?["poprzednia_godzina"] == JSONValue.string("19:25"))
        #expect(first["pozycja"]?["details_ref"] == JSONValue.null)
        #expect(reminders[1]["zrodlo"]?["typ"] == JSONValue.string("now_tv"))
        #expect(reminders[1]["pozycja"]?["is_current"] == JSONValue.bool(false))
        #expect(reminders[2]["odstep_min"] == JSONValue.null)
        #expect(reminders[3]["wyprzedzenie_min"] == nil)
        #expect(reminders[3]["odstep_min"] == nil)
    }

    @Test func missingFileGivesEmptyList() {
        let loaded = ReminderStore(directory: reminderTemporaryDirectory()).load()
        #expect(loaded.file.reminders.isEmpty)
        #expect(loaded.file.settings == ReminderSettings())
        #expect(loaded.problem == nil)
    }

    /// Czytnik pomija nieznane pola (nowsze pola w tej samej wersji).
    @Test func unknownFieldsAreIgnored() throws {
        let store = ReminderStore(directory: reminderTemporaryDirectory())
        try store.save(sampleFile())
        guard case .object(var root) = try JSONValue(data: Data(contentsOf: store.fileURL)),
              case .array(var reminders)? = root["przypomnienia"], case .object(var first) = reminders[0]
        else {
            Issue.record("zły kształt pliku")
            return
        }
        first["nowe_pole"] = .string("x")
        reminders[0] = .object(first)
        root["przypomnienia"] = .array(reminders)
        root["inne"] = .number(5)
        try JSONValue.object(root).data().write(to: store.fileURL)
        let loaded = store.load(zone: reminderZone)
        #expect(loaded.problem == nil)
        #expect(loaded.file.reminders.count == 3)
    }

    /// Migracja: krok z wersji 1 do 2 zmienia znaczenie pola; wynik ma bieżącą wersję.
    @Test func migrationRunsSteps() throws {
        let directory = reminderTemporaryDirectory()
        try ReminderStore(directory: directory).save(sampleFile())
        let migrations = ReminderMigrations(currentVersion: 2, steps: [
            1: { json in
                // Przykład: w wersji 2 wyprzedzenie w ustawieniach zapisane w sekundach i z powrotem.
                guard case .object(var root) = json, case .object(var settings)? = root["ustawienia"] else { return json }
                settings["wyprzedzenie_min"] = .number(45)
                root["ustawienia"] = .object(settings)
                return .object(root)
            },
        ])
        let store = ReminderStore(directory: directory, migrations: migrations)
        let loaded = store.load(zone: reminderZone)
        #expect(!loaded.isReadOnly)
        #expect(loaded.file.version == 2)
        #expect(loaded.file.settings.leadMinutes == 45)
        // Brak kroku migracji — plik nieczytelny (kopia zapasowa).
        let broken = ReminderStore(directory: directory, migrations: ReminderMigrations(currentVersion: 3)).load(zone: reminderZone)
        #expect(broken.problem == ReminderText.fileUnreadable)
    }

    /// Plik z nowszą wersją — tylko do odczytu.
    @Test func newerVersionIsReadOnly() throws {
        let store = ReminderStore(directory: reminderTemporaryDirectory())
        var file = sampleFile()
        file.version = 7
        try store.save(file)
        let loaded = store.load(zone: reminderZone)
        #expect(loaded.isReadOnly)
        #expect(loaded.file.version == 7)
        #expect(loaded.file.reminders.count == 3)
    }

    /// Plik nieczytelny: kopia `przypomnienia-uszkodzone-<data>.json`, pusta lista, komunikat.
    @Test func corruptedFileIsBackedUp() throws {
        let directory = reminderTemporaryDirectory()
        let store = ReminderStore(directory: directory)
        try Data("{ to nie jest JSON".utf8).write(to: store.fileURL)
        let loaded = store.load(now: warsaw("2026-12-10", "19:30"), zone: reminderZone)
        #expect(loaded.file.reminders.isEmpty)
        #expect(loaded.problem == "Nie udało się odczytać zapisanych przypomnień. Zachowano kopię pliku.")
        let backup = try #require(loaded.backupURL)
        #expect(backup.lastPathComponent == "przypomnienia-uszkodzone-2026-12-10-193000.json")
        #expect(try Data(contentsOf: backup) == Data("{ to nie jest JSON".utf8))
    }

    /// Sprzątanie: 6 godzin po rozpoczęciu programu.
    @Test func expiredRemindersAreRemoved() {
        let reminder = makeReminder(tvCandidate(reminderItem("19:30")))
        #expect(ReminderStore.removingExpired([reminder], now: warsaw("2026-12-11", "01:29")).count == 1)
        #expect(ReminderStore.removingExpired([reminder], now: warsaw("2026-12-11", "01:30")).isEmpty)
    }

    @Test func settingsWithMissingFields() throws {
        let settings = try JSONDecoder().decode(ReminderSettings.self, from: Data(#"{"wyprzedzenie_min": 60}"#.utf8))
        #expect(settings == ReminderSettings(leadMinutes: 60))
    }
}
