// swift-tools-version: 6.0
//
// ProgramistaKit — cała logika aplikacji iOS niezależna od interfejsu: typy kontraktu
// mostu, protokół zaplecza, modele widoków i teksty VoiceOver. Bez SwiftUI i UIKit, żeby
// kompilowała się i testowała na Linuksie. Atrapa zaplecza i pomocniki testów są tylko
// w konfiguracji Debug (`#if DEBUG`). Opis: docs/ios/programistakit.md.
//
// Toolchain na Linuksie: Swift 6.3.3, przypięty obrazem swift:6.3.3-noble
// w .github/workflows/ios-kit-tests.yml.
import PackageDescription

let package = Package(
    name: "ProgramistaKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        // Biblioteka statyczna: kontrola na Linuksie (ios/linux-checks) linkuje pakiet razem
        // z kodem mostu aplikacji.
        .library(name: "ProgramistaKit", targets: ["ProgramistaKit"]),
        // Aplikacja iOS linkuje pakiet jako framework dynamiczny: aplikacja i testy
        // jednostkowe na symulatorze (osobna paczka ładowana do procesu aplikacji) muszą
        // dzielić jedną kopię typów. Przy bibliotece statycznej linkowanej w obu typy byłyby
        // zdublowane, a rzutowanie `error as? BridgeError` między kopiami by zawodziło.
        .library(name: "ProgramistaKitDynamic", type: .dynamic, targets: ["ProgramistaKit"]),
    ],
    targets: [
        .target(
            name: "ProgramistaKit",
            path: "Sources/ProgramistaKit"
        ),
        // Przykładowe odpowiedzi mostu jako zasoby testów pakietu. Katalog Fixtures/ jest
        // generowany po stronie Pythona (ios/python/generate_fixtures.py) i leży obok
        // Sources/, a SwiftPM przyjmuje zasoby tylko z katalogu celu — stąd ścieżka „.”
        // z jawną listą źródeł i wykluczeń. Aplikacja kopiuje przykłady skryptem (Debug).
        .target(
            name: "ProgramistaFixtures",
            dependencies: ["ProgramistaKit"],
            path: ".",
            exclude: ["Package.swift", "Sources/ProgramistaKit", "Tests"],
            sources: ["Sources/ProgramistaFixtures"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(
            name: "ProgramistaKitTests",
            dependencies: ["ProgramistaKit", "ProgramistaFixtures"],
            path: "Tests/ProgramistaKitTests"
        ),
    ]
)
