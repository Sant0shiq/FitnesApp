import Foundation

/// Оценка процента жира по замерам (формула ВМС США, сантиметры).
/// Это ориентир для динамики, а не диагноз: ошибка метода около 3–4%.
enum BodyFatEstimator {
    enum Failure: LocalizedError, Equatable {
        case outOfRange
        case hipsRequired
        case waistTooSmall

        var errorDescription: String? {
            switch self {
            case .outOfRange: return "Проверьте замеры: рост 120–230 см, шея 20–70 см, талия и бёдра 40–200 см."
            case .hipsRequired: return "Для женской формулы нужен обхват бёдер."
            case .waistTooSmall: return "Талия должна быть больше шеи — проверьте замеры."
            }
        }
    }

    /// Результат с границами разумного диапазона 2–60%.
    static func percent(sex: BodySex, heightCm: Double, neckCm: Double, waistCm: Double, hipsCm: Double?) throws -> Double {
        guard (120...230).contains(heightCm), (20...70).contains(neckCm), (40...200).contains(waistCm) else {
            throw Failure.outOfRange
        }
        let value: Double
        switch sex {
        case .male:
            guard waistCm > neckCm else { throw Failure.waistTooSmall }
            value = 495 / (1.0324 - 0.19077 * log10(waistCm - neckCm) + 0.15456 * log10(heightCm)) - 450
        case .female:
            guard let hips = hipsCm else { throw Failure.hipsRequired }
            guard (40...200).contains(hips) else { throw Failure.outOfRange }
            guard waistCm + hips > neckCm else { throw Failure.waistTooSmall }
            value = 495 / (1.29579 - 0.35004 * log10(waistCm + hips - neckCm) + 0.22100 * log10(heightCm)) - 450
        }
        return min(60, max(2, value))
    }

    /// Описательная группа по таблице ACE. Без медицинских выводов.
    static func category(percent: Double, sex: BodySex) -> String {
        let bounds: [Double] = sex == .male ? [6, 14, 18, 25] : [14, 21, 25, 32]
        let titles = ["минимальный", "спортивный", "подтянутый", "средний", "выше среднего"]
        let index = bounds.firstIndex { percent < $0 } ?? bounds.count
        return titles[index]
    }

    /// Жировая и безжировая масса при известном весе.
    static func masses(weightKg: Double, percent: Double) -> (fat: Double, lean: Double) {
        let fat = weightKg * percent / 100
        return (fat, weightKg - fat)
    }
}
