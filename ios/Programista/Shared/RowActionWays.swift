import Foundation

/// Drogi czynności wiersza: ulubione na wierszach stacji i opcje przypomnień na wierszach
/// programów. Każda czynność ma być raz na pokrętle „Czynności” VoiceOver i w działającym menu
/// kontekstowym:
/// - menu kontekstowe zawsze (przy VoiceOver: stuknięcie dwukrotne z przytrzymaniem); VoiceOver
///   nie wystawia jego pozycji na pokrętle;
/// - akcje nazwane tylko przy VoiceOver — każda daje na pokrętle jedną pozycję;
/// - przesunięcie w bok tylko bez VoiceOver: przy VoiceOver jego przycisk byłby na pokrętle
///   drugi raz obok akcji nazwanej;
/// - systemowe usuwanie (`onDelete`) w trybie edycji Ulubionych tylko bez VoiceOver: jego
///   czynność „Usuń” dublowałaby akcję nazwaną „Usuń z ulubionych”.
struct RowActionWays {
    /// VoiceOver działa (albo test interfejsu zachowuje się jak przy VoiceOver).
    let voiceOver: Bool

    /// `voiceOverEnabled` — stan VoiceOver ze środowiska SwiftUI.
    init(voiceOverEnabled: Bool) {
        voiceOver = voiceOverEnabled || Self.likeVoiceOverInUITest
    }

    var swipe: Bool { !voiceOver }
    var namedActions: Bool { voiceOver }
    var systemDeleteInEditMode: Bool { !voiceOver }

    /// Test interfejsu (tylko Debug): zachowanie jak przy VoiceOver, którego symulator nie ma
    /// (`PROGRAMISTA_UI_JAK_VOICEOVER=1`).
    #if DEBUG
    private static let likeVoiceOverInUITest = ProcessInfo.processInfo.environment["PROGRAMISTA_UI_JAK_VOICEOVER"] == "1"
    #else
    private static let likeVoiceOverInUITest = false
    #endif
}
