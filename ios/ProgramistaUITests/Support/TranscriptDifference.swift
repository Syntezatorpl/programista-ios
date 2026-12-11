import Foundation

/// Różnica transkryptu i wzorca: wiersze „-” (wzorzec) i „+” (nowy zapis) z numerami.
/// Ta sama reguła co `TranscriptText.difference` w ProgramistaKit (testowana na Linuksie);
/// paczka testów interfejsu nie linkuje pakietu, więc ma własną kopię.
enum TranscriptDifference {
    static func lines(expected: String, actual: String, limit: Int = 40) -> [String] {
        let old = normalized(expected)
        let new = normalized(actual)
        if old == new { return [] }
        var table = Array(repeating: Array(repeating: 0, count: new.count + 1), count: old.count + 1)
        for i in stride(from: old.count - 1, through: 0, by: -1) {
            for j in stride(from: new.count - 1, through: 0, by: -1) {
                table[i][j] = old[i] == new[j] ? table[i + 1][j + 1] + 1 : max(table[i + 1][j], table[i][j + 1])
            }
        }
        var result: [String] = []
        var i = 0
        var j = 0
        while i < old.count || j < new.count {
            if i < old.count, j < new.count, old[i] == new[j] {
                i += 1
                j += 1
            } else if i < old.count, j == new.count || table[i + 1][j] >= table[i][j + 1] {
                result.append("- \(i + 1): \(old[i])")
                i += 1
            } else {
                result.append("+ \(j + 1): \(new[j])")
                j += 1
            }
            if result.count >= limit {
                result.append("… (dalsze różnice pominięte)")
                break
            }
        }
        return result
    }

    private static func normalized(_ text: String) -> [String] {
        var lines = text.replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression) }
        while lines.last == "" {
            lines.removeLast()
        }
        return lines
    }
}
