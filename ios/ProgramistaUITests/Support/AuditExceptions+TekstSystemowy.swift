import XCTest

/// Wspólne dla wyjątków kroków 8–10 (wspólna weryfikacja na Codemagic, 2026-12-08):
/// uwaga Dynamic Type dla tekstu w stylu systemowym.
///
/// Każdy taki wyjątek obejmuje tylko podane etykiety na podanych ekranach i tylko uwagi
/// Dynamic Type o rozmiarach czcionki („partially unsupported” albo „unsupported” — audyt
/// na Codemagic zgłaszał dla tych samych nagłówków raz jedną, raz drugą odmianę, np.
/// „Wyniki: 0”, „Log”). Uzasadnienie w `systemTextStyleReason`.
extension AuditExceptions {
    static let systemTextStyleReason = """
        Tekst w stylu systemowym SwiftUI (nagłówek sekcji `SectionHeader` — .headline; wiersze \
        i opisy — .body, .subheadline), bez stałego rozmiaru i bez ograniczeń Dynamic Type. \
        Zrzuty przy największym tekście (logs/zrzuty/*-ax5.png) pokazują te same teksty w pełnym \
        powiększeniu. Uwagę „partially unsupported” (czasem „unsupported”) audyt na Codemagic \
        (Mac mini M2, Xcode 26.6) zgłasza dla tych elementów w każdej próbie, a ten sam składnik na innych ekranach \
        (Telewizja, kategorie, archiwum) przechodzi; na GitHubie (krok 7) takich uwag nie było. \
        Krok 11 (przegląd logów pięciu przebiegów): uwagi zależą od położenia elementu, nie od \
        składnika ani stylu — ten sam nagłówek tym samym kodem przechodzi wyżej na ekranie \
        (Ulubione: „Radio” na wysokości około 200 pt bez uwag, „Telewizja” około 330 pt — zawsze), \
        nagłówki Telewizji, kategorii i archiwum leżą w górnej części listy, a uwagi dotyczą \
        elementów niżej na ekranie albo na liście przewiniętej przez test; im bliżej pływającego \
        paska zakładek, tym częściej „unsupported” zamiast „partially unsupported”. Audyt powiększa \
        tekst, a treść nad elementem rośnie i spycha go pod pasek zakładek albo poza ekran. \
        Fałszywe alarmy tego audytu dla standardowych stylów tekstu SwiftUI opisują wątki forum \
        Apple Developer 758261 i 857560. Do sprawdzenia na telefonie: lista kontrolna VoiceOver, \
        punkt 8 (Dynamic Type do największych rozmiarów).
        """

    /// Wyjątki Dynamic Type („font sizes are …”) dla tekstów `labels` na ekranach `screens`.
    static func systemTextStyle(_ labels: [String], screens: [String], note: String) -> [AuditException] {
        labels.map { label in
            AuditException(
                type: .dynamicType, region: .anywhere, screens: screens, elementLabel: label,
                detail: "font sizes are", reason: systemTextStyleReason + " " + note
            )
        }
    }
}
