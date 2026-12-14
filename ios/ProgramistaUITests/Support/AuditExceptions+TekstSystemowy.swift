import XCTest

/// Wzorce wyjątków powtarzające się na wielu ekranach: tekst w stylu systemowym, druga
/// etykieta wyboru z menu, element tuż nad pływającym paskiem zakładek, uwaga bez elementu.
///
/// Wyjątek tekstu w stylu systemowym obejmuje tylko podane etykiety na podanych ekranach
/// i tylko uwagi Dynamic Type o rozmiarach czcionki („partially unsupported” albo
/// „unsupported” — audyt zgłasza dla tych samych nagłówków raz jedną, raz drugą odmianę).
extension AuditExceptions {
    static let systemTextStyleReason = """
        Tekst w stylu systemowym SwiftUI (nagłówek sekcji `SectionHeader` — .headline; wiersze \
        i opisy — .body, .subheadline), bez stałego rozmiaru i bez ograniczeń Dynamic Type. \
        Zrzuty przy największym tekście (logs/zrzuty/*-ax5.png) pokazują te same teksty w pełnym \
        powiększeniu. Audyt zgłasza dla tych elementów uwagę „partially unsupported” (czasem \
        „unsupported”), a ten sam składnik na innych ekranach (Telewizja, kategorie, archiwum) \
        przechodzi. Uwagi zależą od położenia elementu, nie od składnika ani stylu: ten sam \
        nagłówek tym samym kodem przechodzi wyżej na ekranie (Ulubione: „Radio” na wysokości \
        około 200 pt bez uwag, „Telewizja” około 330 pt — zawsze), a uwagi dotyczą elementów \
        niżej na ekranie albo na liście przewiniętej przez test; im bliżej pływającego paska \
        zakładek, tym częściej „unsupported” zamiast „partially unsupported”. Audyt powiększa \
        tekst, a treść nad elementem rośnie i spycha go pod pasek zakładek albo poza ekran. \
        Fałszywe alarmy tego audytu dla standardowych stylów tekstu SwiftUI opisują wątki forum \
        Apple Developer 758261 i 857560. Na telefonie sprawdza to lista kontrolna VoiceOver \
        (Dynamic Type do największych rozmiarów).
        """

    /// Wyjątki Dynamic Type („font sizes are …”) dla tekstów `labels` na ekranach `screens`;
    /// identyfikator: „`group`: etykieta”.
    static func systemTextStyle(
        _ group: String, _ labels: [String], screens: [String], note: String
    ) -> [AuditException] {
        labels.map { label in
            AuditException(
                id: "\(group): \(label)", type: .dynamicType, region: .anywhere, screens: screens,
                elementLabel: label, detail: "font sizes are", reason: systemTextStyleReason + " " + note
            )
        }
    }

    /// Druga etykieta wyboru z menu (`ChoiceMenu`: „Widok”, „Odstęp”, „Kategoria”) — wybrana
    /// pozycja obok nazwy wyboru. Oba napisy mają kolor etykiety i nie mają limitu linii; zrzut
    /// tv-wg-kanalow-ax5 pokazuje ten składnik w pełnym powiększeniu, zawinięty bez obcięcia.
    static func choiceMenuValue(
        _ group: String, _ labels: [String], screens: [String], note: String
    ) -> [AuditException] {
        systemTextStyle(
            group, labels, screens: screens,
            note: "Druga etykieta wyboru z menu (`ChoiceMenu`), czyli wybrana pozycja obok nazwy wyboru; ten sam składnik w Telewizji i Ulubionych przechodzi, a zrzut tv-wg-kanalow-ax5 pokazuje go w pełnym powiększeniu. " + note
        )
    }

    /// Element tuż nad pływającym paskiem zakładek: przy powiększaniu tekstu przez audyt wchodzi
    /// pod pasek i nie da się go zmierzyć w całości (Dynamic Type, obcięty tekst).
    static func nearTabBar(
        _ group: String, _ label: String, screens: [String],
        types: [XCUIAccessibilityAuditType] = [.dynamicType, .textClipped], reason: String
    ) -> [AuditException] {
        types.map { type in
            AuditException(
                id: "\(group): \(label) nad paskiem zakładek (\(AccessibilityAudit.name(of: type)))", type: type,
                region: .anywhere, screens: screens, elementLabel: label, reason: reason
            )
        }
    }

    /// Uwaga bez wskazanego elementu (brak elementu i ramy w uwadze) na podanych ekranach.
    /// Uwagi z elementem nie są takim wyjątkiem objęte.
    static func noElement(
        _ group: String, screens: [String], types: [XCUIAccessibilityAuditType], reason: String
    ) -> [AuditException] {
        types.map { type in
            AuditException(
                id: "\(group): bez elementu (\(AccessibilityAudit.name(of: type)))", type: type,
                region: .noElement, screens: screens, reason: reason
            )
        }
    }
}
