import Foundation

/// Polityka prywatności wersji na iOS (szkic z kroku 10, od wersji 0.1.1 tekst
/// z `docs/ios/polityka-prywatnosci.md`, krok 27). Na podstawie `PRIVACY.md` autora
/// wersji na komputery (pliku autora nie zmieniano), dostosowana do iOS: miejsca zapisu
/// danych, kopia zapasowa, zgłoszenia przez arkusz udostępniania zamiast usługi
/// Sygnalista. Administratorem jest autor aplikacji na iOS (decyzja właściciela
/// z 2026-12-11).
///
/// Część „Kontakt” podaje adres kontaktowy administratora — to jedyne miejsce w aplikacji
/// z danymi kontaktowymi (decyzja właściciela z 2026-12-11); test na Linuksie tego pilnuje.
///
/// Ten sam tekst jest w `docs/ios/polityka-prywatnosci.md`; test na Linuksie pilnuje,
/// że każde zdanie z aplikacji jest w dokumencie, a data — taka jak w dokumencie.
/// Każde zdanie to osobny element VoiceOver i ma najwyżej 160 znaków (kilka linijek
/// monitora brajlowskiego).
public enum PrivacyPolicy {
    public static let updated = "Ostatnia aktualizacja: 2026-12-11"

    public static let sections: [PrivacySection] = [
        PrivacySection(id: "kto", title: "Kto odpowiada za aplikację", sentences: [
            "Programista na iOS to port aplikacji Programista, której autorem jest Michał Dziwisz.",
            "Port powstał za zgodą autora.",
            "Administratorem danych przetwarzanych przez aplikację na iOS jest jej autor, Adrian Potrzebowski, a nie autor wersji na komputery.",
        ]),
        PrivacySection(id: "urzadzenie", title: "Dane zapisywane na urządzeniu", sentences: [
            "Aplikacja zapisuje na urządzeniu tylko dane potrzebne do działania.",
            "Są to ustawienia, na przykład filtry udogodnień i typów wyszukiwania, oraz ulubione stacje.",
            "Są to także pobrane ramówki, lokalny indeks wyszukiwania, paczki dostawców i pliki logu.",
            "Pliki logu opisują przebieg działania aplikacji i błędy, bez treści wyszukiwań i kluczy dostępu. Zostaje 5 ostatnich uruchomień.",
            "Ulubione i ustawienia mogą trafić do kopii zapasowej urządzenia, tak jak dane innych aplikacji. Paczki dostawców są z niej wyłączone.",
            "Ramówki, indeks wyszukiwania i logi są w pamięci podręcznej, którą iOS może sam opróżnić.",
            "Pobrane ramówki i indeks wyszukiwania usuwa polecenie Wyczyść cache w menu Więcej, a wszystkie dane — usunięcie aplikacji.",
        ]),
        PrivacySection(id: "siec", title: "Dane przesyłane przez sieć", sentences: [
            "Aplikacja pobiera ramówki i opisy programów z zewnętrznych serwisów, na przykład Teleman.pl, stron stacji radiowych i archiwum Starej Telewizji.",
            "Serwisy te mogą przetwarzać typowe dane techniczne, takie jak adres IP i nagłówki zapytań, zgodnie z własnymi zasadami.",
            "Przy uruchomieniu i na polecenie Aktualizuj dostawców aplikacja pobiera paczki dostawców z serwisu GitHub.",
            "Wyszukiwanie korzysta z serwera autora wersji na komputery (tyflo.eu.org). Z tego serwera pochodzą też niektóre ramówki z udogodnieniami.",
            "Przy pierwszym wyszukiwaniu aplikacja tworzy losowy identyfikator instalacji i rejestruje go na serwerze wyszukiwania.",
            "Identyfikator nie wskazuje wprost na użytkownika, ale jest stały dla tej instalacji aplikacji.",
            "Serwer wyszukiwania może otrzymać wersję aplikacji i podstawowe informacje o systemie, a przy wyszukiwaniu treść zapytania i wybrane typy.",
        ]),
        PrivacySection(id: "zgloszenia", title: "Zgłaszanie błędów i sugestii", sentences: [
            "Formularz Zgłoś błąd lub sugestię niczego nie wysyła sam: przygotowuje zgłoszenie i otwiera systemowy arkusz udostępniania.",
            "To użytkownik wybiera aplikację i odbiorcę zgłoszenia.",
            "Zgłoszenie zawiera tytuł, opis, opcjonalny e-mail i dane diagnostyczne: wersje aplikacji, systemu i paczek, ustawienia filtrów i liczbę ulubionych.",
            "Jeśli zaznaczono Dołącz log, zgłoszenie zawiera też kopię pliku logu.",
            "Dane diagnostyczne nie zawierają nazw ulubionych stacji, identyfikatora instalacji ani ścieżek plików.",
        ]),
        PrivacySection(id: "cele", title: "Cele i udostępnianie danych", sentences: [
            "Dane służą tylko do działania funkcji aplikacji: pobierania ramówek, cache, wyszukiwania i przygotowania zgłoszeń.",
            "Aplikacja nie zawiera reklam ani narzędzi analitycznych i nie sprzedaje danych.",
            "Dane trafiają tylko do serwisów potrzebnych do działania: serwisów z ramówkami, GitHub i serwera wyszukiwania.",
        ]),
        PrivacySection(id: "kontakt", title: "Kontakt", sentences: [
            "Pytania o prywatność kieruj do autora aplikacji na iOS, Adriana Potrzebowskiego: potrzebowski2@icloud.com.",
        ]),
    ]
}

/// Sekcja polityki prywatności: nagłówek i zdania (każde osobnym elementem VoiceOver).
public struct PrivacySection: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let sentences: [String]

    public init(id: String, title: String, sentences: [String]) {
        self.id = id
        self.title = title
        self.sentences = sentences
    }
}
