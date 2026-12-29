import Foundation

/// Escapes spreadsheet formula prefixes before writing user-controlled text to CSV.
enum CSVSanitizer {
    private static let formulaPrefixes: Set<Character> = ["=", "+", "-", "@", "＝", "＋", "－", "＠"]

    static func cell(_ value: String) -> String {
        var escaped = value
        if isFormulaRisk(value) {
            escaped = "'" + escaped
        }

        if escaped.contains(",") || escaped.contains("\"") || escaped.contains("\n") || escaped.contains("\r") {
            return "\"" + escaped.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return escaped
    }

    private static func isFormulaRisk(_ value: String) -> Bool {
        guard let first = value.first else { return false }
        if first == "\t" || first == "\r" || first == "\n" || formulaPrefixes.contains(first) {
            return true
        }
        // Spreadsheet apps may ignore leading whitespace before a formula marker.
        return value.first(where: { !$0.isWhitespace }).map { formulaPrefixes.contains($0) } ?? false
    }
}
