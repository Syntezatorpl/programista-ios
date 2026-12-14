import Foundation
import Testing

@testable import ProgramistaKit

/// Zapis transkryptów dostępności (cechy, wartości, uwagi, porównanie z wzorcem) i kanał
/// wymiany z testem interfejsu (ustawienia uruchomienia, zlecenia).
@MainActor
@Suite("Transkrypty i kanał testów interfejsu")
struct TranscriptTests {
    @Test func transcriptRendering() {
        let transcript = AccessibilityTranscript(
            screen: "tv-kanaly",
            settings: UITestLaunchOptions(environment: [:]).transcriptSettings,
            elements: [
                TranscriptElement(label: "Telewizja", traits: [.header], area: .navigationBar),
                TranscriptElement(label: "Widok", value: "wg kanałów", traits: [.button]),
                TranscriptElement(label: "TVP 1, ulubiona", traits: [.button], customActions: ["Usuń z ulubionych"]),
                TranscriptElement(label: "Radio", traits: [.selected, .button], area: .tabBar),
                TranscriptElement(label: "", traits: [.image], area: .tabBar),
            ],
            announcements: ["Wczytano 5 stacji."]
        )
        #expect(transcript.rendered == """
        Ekran: tv-kanaly
        Ustawienia: tekst: domyślny, wygląd: jasny
        Elementy w kolejności czytania: 5

        [pasek nawigacji]
        1. Telewizja — nagłówek

        [treść]
        2. Widok, wartość: wg kanałów — przycisk
        3. TVP 1, ulubiona — przycisk; akcje: Usuń z ulubionych

        [pasek zakładek]
        4. Radio — przycisk, wybrany
        5. (bez etykiety) — obrazek
           UWAGA: brak etykiety

        Ogłoszenia:
        - Wczytano 5 stacji.

        """)
    }

    @Test func transcriptWarningsAndDifference() {
        #expect(TranscriptText.containsEmoji("Ulubione ⭐"))
        #expect(!TranscriptText.containsEmoji("Dziś, wtorek, 8 grudnia — 19:30… 1/2 #3 ©"))
        let long = TranscriptElement(label: String(repeating: "a", count: 200))
        #expect(long.warnings == ["etykieta dłuższa niż 160 znaków"])
        #expect(TranscriptElement(label: "Pogoda\nwieczorem").line == "Pogoda / wieczorem")
        // Przełącznik z wartością jak w VoiceOver, nie „1”/„0” z UIKit.
        #expect(TranscriptElement(label: "Napisy", value: "1", traits: [.button, .toggle]).line
            == "Napisy, wartość: włączony — przycisk, przełącznik")
        #expect(TranscriptElement(label: "Dołącz log", value: "0", traits: [.button, .toggle]).line
            == "Dołącz log, wartość: wyłączony — przycisk, przełącznik")
        #expect(TranscriptElement(label: "Licznik", value: "1").line == "Licznik, wartość: 1")

        #expect(TranscriptText.difference(expected: "a\nb\n", actual: "a\r\nb   \n\n").isEmpty)
        #expect(TranscriptText.difference(expected: "a\nb\nc", actual: "a\nx\nc") == ["- 2: b", "+ 2: x"])
        #expect(TranscriptText.difference(expected: "a", actual: "a\nb") == ["+ 2: b"])
        #expect(TranscriptText.difference(expected: "a\nb", actual: "b") == ["- 1: a"])
    }

    @Test func launchOptionsAndRequests() throws {
        let options = UITestLaunchOptions(environment: [
            "PROGRAMISTA_UI_ATRAPA": "1", "PROGRAMISTA_UI_SCENARIUSZ": "blad-listy",
            "PROGRAMISTA_UI_ZAKLADKA": "radio", "PROGRAMISTA_UI_WYGLAD": "ciemny",
            "PROGRAMISTA_UI_TEKST": "najwiekszy", "PROGRAMISTA_UI_KANAL": "/tmp/kanal",
        ])
        #expect(options.usesMock && options.isUITest)
        #expect(options.scenario == .stationsError)
        #expect(options.initialTab == .radio)
        #expect(options.appearance == .dark)
        #expect(options.textSize == .largest)
        #expect(options.channelDirectory == "/tmp/kanal")
        #expect(options.transcriptSettings == ["tekst: największy (AX5)", "wygląd: ciemny"])
        let none = UITestLaunchOptions(environment: [:])
        #expect(!none.isUITest && none.scenario == .standard && none.initialTab == nil)

        let request = UITestRequest(id: 3, kind: .customAction, element: "TVP 1", action: "Dodaj do ulubionych")
        let data = try JSONEncoder().encode(request)
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("\"rodzaj\":\"akcja\""))
        #expect(try JSONDecoder().decode(UITestRequest.self, from: data) == request)
        #expect(UITestRequest.requestFileName(id: 3) == "zadanie-3.json")
        #expect(UITestRequest.resultFileName(id: 3) == "wynik-3.txt")
    }
}

@Suite("Transkrypt: cecha przycisku z menu")
struct MenuButtonTranscriptTests {
    @Test func menuButtonTraitHasName() {
        let more = TranscriptElement(label: "Więcej", traits: [.menuButton], area: .navigationBar)
        #expect(more.line == "Więcej — przycisk z menu")
        // Obie cechy: VoiceOver czyta „przycisk, przycisk”.
        let both = TranscriptElement(label: "Więcej", traits: [.menuButton, .button], area: .navigationBar)
        #expect(both.line == "Więcej — przycisk, przycisk z menu")
        #expect(TranscriptTrait.menuButton.name == "przycisk z menu")
    }
}
