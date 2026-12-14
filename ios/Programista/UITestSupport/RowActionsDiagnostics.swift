#if DEBUG
import ProgramistaKit
import UIKit

/// Akcje niestandardowe elementu wiersza o identyfikatorze — tak, jak dostaje je VoiceOver:
/// z niepublicznej listy `_accessibilityCustomActions`, w której są też akcje dodane przez
/// system (np. przycisk przesunięcia w bok dziedziczony z komórki listy albo „Usuń” z
/// `onDelete`). Na tym odczycie opierają się sprawdzenia akcji wierszy w testach interfejsu
/// (`AppSession.assertRowActions`). Niczego nie zmienia. Tylko konfiguracja Debug.
///
/// Odpowiedź:
/// - `element: …` — klasa, etykieta, cechy i akcje elementu (do logu);
/// - `ELEMENT akcji „<nazwa>”: publiczne <n>, _accessibilityCustomActions <n>`;
/// - `WSZYSTKIE-NA-ELEMENCIE: <n> [<nazwy w kolejności pokrętła>]`.
extension AccessibilityTreeReader {
    static func rowActionDiagnostics(identifier wanted: String, actionName: String) -> String {
        guard let root = rootView() else { return "brak okna" }
        guard let node = collect(root, scroll: nil).first(where: { identifier(of: $0.object) == wanted }) else {
            return "\(UITestRequest.failed): brak elementu „\(wanted)”"
        }
        let object = node.object
        let declared = (object.accessibilityCustomActions ?? []).map(\.name)
        let runtime = runtimeActionNames(of: object)
        let element = [
            classChain(of: object),
            "etykieta „\(object.accessibilityLabel ?? "-")”",
            "cechy 0x\(String(object.accessibilityTraits.rawValue, radix: 16))",
            "akcje \(declared)",
            "_accessibilityCustomActions \(runtime)",
        ]
        return [
            "element: " + element.joined(separator: " | "),
            "ELEMENT akcji „\(actionName)”: publiczne \(declared.filter { $0 == actionName }.count), _accessibilityCustomActions \(runtime.filter { $0 == actionName }.count)",
            "WSZYSTKIE-NA-ELEMENCIE: \(runtime.count) \(runtime)",
        ].joined(separator: "\n")
    }

    /// Nazwy z niepublicznej listy `_accessibilityCustomActions` obiektu, a bez niej —
    /// z publicznej `accessibilityCustomActions`.
    private static func runtimeActionNames(of object: NSObject) -> [String] {
        let selector = NSSelectorFromString("_accessibilityCustomActions")
        guard object.responds(to: selector), let value = object.perform(selector)?.takeUnretainedValue() else {
            return (object.accessibilityCustomActions ?? []).map(\.name)
        }
        return ((value as? [AnyObject]) ?? []).compactMap { ($0 as? UIAccessibilityCustomAction)?.name }
    }

    private static func classChain(of object: NSObject) -> String {
        var names: [String] = []
        var current: AnyClass? = type(of: object)
        while let cls = current, names.count < 6 {
            names.append(NSStringFromClass(cls))
            current = class_getSuperclass(cls)
        }
        return names.joined(separator: " : ")
    }
}
#endif
