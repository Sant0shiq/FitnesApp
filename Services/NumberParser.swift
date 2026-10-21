import Foundation

/// Превращает текст из поля ввода в число.
/// Понимает и запятую, и точку: «110,2» и «110.2», игнорирует пробелы.
enum NumberParser {
    static func parse(_ text: String) -> Double? {
        let normalized = text
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{00A0}", with: "")
        guard !normalized.isEmpty, let value = Double(normalized), value.isFinite else { return nil }
        return value
    }

    /// Пустое поле считается нулём (удобно для белков/жиров/углеводов).
    static func parseOrZero(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return 0 }
        return parse(trimmed)
    }
}
