// swift-tools-version: 6.0
//
// ProgramistaKit — cała logika aplikacji iOS niezależna od interfejsu (krok 5):
// typy kontraktu mostu, protokół zaplecza, atrapa zaplecza, modele widoków
// i teksty VoiceOver. Bez SwiftUI i UIKit, żeby kompilowała się i testowała
// na Linuksie. Opis: docs/ios/programistakit.md.
//
// Toolchain: Swift 6.3.3 — ten sam, który ma Xcode 26.6 na runnerze macOS
// z kroku 2. Na Linuksie przypięty obrazem swift:6.3.3-noble
// w .github/workflows/ios-kit-tests.yml.
import PackageDescription

let package = Package(
    name: "ProgramistaKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "ProgramistaKit", targets: ["ProgramistaKit"]),
        // Aplikacja iOS (krok 6) linkuje pakiet jako framework dynamiczny: aplikacja
        // i testy jednostkowe na symulatorze (osobna paczka ładowana do procesu
        // aplikacji) muszą dzielić jedną kopię typów. Przy bibliotece statycznej
        // linkowanej w obu typy byłyby zdublowane, a rzutowanie `error as? BridgeError`
        // między kopiami by zawodziło.
        .library(name: "ProgramistaKitDynamic", type: .dynamic, targets: ["ProgramistaKit"]),
        // Przykładowe odpowiedzi mostu jako zasoby: dla testów i podglądów
        // SwiftUI (krok 7). Aplikacja w wydaniu nie musi go linkować.
        .library(name: "ProgramistaFixtures", targets: ["ProgramistaFixtures"]),
    ],
    targets: [
        .target(
            name: "ProgramistaKit",
            path: "Sources/ProgramistaKit"
        ),
        // Katalog Fixtures/ jest generowany po stronie Pythona
        // (ios/python/generate_fixtures.py) i leży obok Sources/, a SwiftPM
        // przyjmuje zasoby tylko z katalogu celu — stąd ścieżka „.”
        // z jawną listą źródeł i wykluczeń.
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
