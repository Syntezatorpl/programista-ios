import Foundation

/// Licencje pokazywane na ekranie „O programie” (krok 10).
///
/// - `programistaMIT` to dosłowna treść pliku `LICENSE` repozytorium (licencja MIT
///   aplikacji Programista, Michał Dziwisz; od kroku 23 pod jego linią linia praw
///   autorskich portu na iOS, w aplikacji od wersji 0.1.1). Licencja wymaga zachowania
///   tej informacji we wszystkich kopiach programu; test na Linuksie porównuje tekst
///   z całym plikiem.
/// - `components` — składniki wbudowane w aplikację: Python z pakietu BeeWare
///   i biblioteki z `ios/python/requirements-runtime.lock.txt` (test pilnuje wersji).
///   Pełne teksty ich licencji są w paczce aplikacji (katalogi `*.dist-info`
///   bibliotek, licencja Pythona w pakiecie BeeWare).
public enum LicenseCatalog {
    /// Dosłowna treść pliku `LICENSE`.
    public static let programistaMIT = """
    MIT License

    Copyright (c) 2026 Michał Dziwisz
    Copyright (c) 2026 Adrian Potrzebowski (iOS port)

    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
    IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
    FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
    AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
    SOFTWARE.
    """

    /// Akapity licencji do pokazania na ekranie (VoiceOver czyta je po kolei; wiersze
    /// akapitu złączone spacją, bez zmiany słów). Każda linia praw autorskich jest
    /// osobnym akapitem: dwie linie „Copyright (c) …” złączone w jeden element VoiceOver
    /// czytałby jednym ciągiem, bez granicy między autorami.
    public static var programistaParagraphs: [String] {
        paragraphs(of: programistaMIT)
    }

    /// Akapity tekstu: bloki rozdzielone pustym wierszem, wiersze bloku złączone spacją;
    /// wiersz zaczynający się od „Copyright” zaczyna nowy akapit.
    public static func paragraphs(of text: String) -> [String] {
        var result: [String] = []
        var current: [String] = []
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false)
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("Copyright"), !current.isEmpty {
                result.append(current.joined(separator: " "))
                current = []
            }
            if trimmed.isEmpty {
                if !current.isEmpty {
                    result.append(current.joined(separator: " "))
                    current = []
                }
            } else {
                current.append(trimmed)
            }
        }
        if !current.isEmpty {
            result.append(current.joined(separator: " "))
        }
        return result
    }

    /// Składniki wbudowane w aplikację, w kolejności: Python, BeeWare, biblioteki.
    public static let components: [LicensedComponent] = [
        LicensedComponent(name: "Python", version: "3.13", license: "PSF", holder: "Python Software Foundation"),
        LicensedComponent(name: "BeeWare Python-Apple-support", version: "3.13-b18", license: "MIT", holder: "Russell Keith-Magee"),
        LicensedComponent(name: "beautifulsoup4", version: "4.15.0", license: "MIT", holder: "Leonard Richardson"),
        LicensedComponent(name: "soupsieve", version: "4.1.4", license: "MIT", holder: "Isaac Muse"),
        LicensedComponent(name: "requests", version: "2.34.2", license: "Apache 2.0", holder: "Kenneth Reitz"),
        LicensedComponent(name: "urllib3", version: "2.8.0", license: "MIT", holder: "Andrey Petrov i współtwórcy"),
        LicensedComponent(name: "certifi", version: "2026.11.20", license: "MPL 2.0", holder: "Kenneth Reitz"),
        LicensedComponent(name: "charset-normalizer", version: "3.5.3", license: "MIT", holder: "Ahmed R. Tahri"),
        LicensedComponent(name: "idna", version: "3.21", license: "BSD 3-Clause", holder: "Kim Davies i współtwórcy"),
        LicensedComponent(name: "typing-extensions", version: "4.16.0", license: "PSF", holder: "Python Software Foundation"),
    ]
}

/// Składnik wbudowany w aplikację i jego licencja.
public struct LicensedComponent: Identifiable, Hashable, Sendable {
    public let name: String
    public let version: String
    /// Nazwa licencji do przeczytania na głos: „MIT”, „Apache 2.0”, „BSD 3-Clause”.
    public let license: String
    /// Właściciel praw autorskich.
    public let holder: String

    public var id: String { name }

    public init(name: String, version: String, license: String, holder: String) {
        self.name = name
        self.version = version
        self.license = license
        self.holder = holder
    }

    /// „beautifulsoup4 4.15.0, licencja MIT, Leonard Richardson”.
    public var accessibilityLabel: String {
        "\(name) \(version), licencja \(license), \(holder)"
    }
}
