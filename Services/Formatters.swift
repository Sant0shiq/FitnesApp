import Foundation

/// Единое форматирование чисел и дат во всём приложении.
enum Fmt {
    /// 110.24 → «110,2»
    static func number(_ value: Double, digits: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(digits)).grouping(.never))
    }

    /// 110.24 → «110,2 кг»
    static func kg(_ value: Double?) -> String {
        guard let value else { return "—" }
        return number(value) + " кг"
    }

    /// −0.53 → «−0,5 кг», 0.3 → «+0,3 кг»
    static func signedKg(_ value: Double?) -> String {
        guard let value else { return "—" }
        return signed(value) + " кг"
    }

    static func cm(_ value: Double?) -> String {
        guard let value else { return "—" }
        return number(value) + " см"
    }

    static func signedCm(_ value: Double?) -> String {
        guard let value else { return "—" }
        return signed(value) + " см"
    }

    /// Целое число с разделением разрядов: 9500 → «9 500».
    static func int(_ value: Int) -> String {
        value.formatted()
    }

    /// Округлённое значение: 1849.6 → «1 850».
    static func int(_ value: Double) -> String {
        Int(value.rounded()).formatted()
    }

    /// «20 окт., 07:15»
    static func dateTime(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).hour().minute())
    }

    /// «20 окт.»
    static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated))
    }

    /// «Декабрь 2026»
    static func monthYear(_ date: Date) -> String {
        let text = date.formatted(.dateTime.month(.wide).year())
            .replacingOccurrences(of: " г.", with: "")
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// «понедельник, 20 октября»
    static func longDay(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    private static func signed(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        if rounded > 0 { return "+" + number(rounded) }
        if rounded < 0 { return "−" + number(-rounded) }
        return number(0)
    }
}
