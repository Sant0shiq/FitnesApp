import Foundation

/// Событие дня для хронологии на главном экране.
struct TimelineItem: Identifiable {
    enum Kind: Equatable {
        case meal(MealType)
        case workout
        case water
    }

    let id: String
    let kind: Kind
    let time: Date
    var endTime: Date?
    let title: String
    let subtitle: String
    var nutrition: NutritionValues?
    var workout: Workout?
}

/// Хронология дня: приёмы пищи (сгруппированные), тренировки и вода, по времени.
/// Только чтение: собирается из уже сохранённых записей.
enum DayTimeline {
    static let maxNamesInSubtitle = 3

    static func items(meals: [MealEntry], workouts: [Workout], water: [WaterEntry]) -> [TimelineItem] {
        var result: [TimelineItem] = []

        let byType = Dictionary(grouping: meals, by: \.mealType)
        for type in MealType.allCases {
            guard let entries = byType[type], let first = entries.map(\.date).min() else { continue }
            let sorted = entries.sorted { $0.date < $1.date }
            result.append(TimelineItem(
                id: "meal-\(type.rawValue)",
                kind: .meal(type),
                time: first,
                title: type.title,
                subtitle: namesText(sorted.map(\.name)),
                nutrition: entries.reduce(NutritionValues.zero) { $0 + $1.nutrition }
            ))
        }

        for workout in workouts {
            var parts = ["подходов: \(workout.completedSetsCount)"]
            if let minutes = workout.durationMinutes { parts.append("\(minutes) мин") }
            if !workout.isFinished { parts.insert("идёт", at: 0) }
            result.append(TimelineItem(
                id: "workout-\(ObjectIdentifier(workout).hashValue)",
                kind: .workout,
                time: workout.date,
                endTime: workout.finishedAt,
                title: workout.title,
                subtitle: parts.joined(separator: " · "),
                workout: workout
            ))
        }

        if let last = water.map(\.date).max() {
            let total = water.reduce(0) { $0 + $1.milliliters }
            result.append(TimelineItem(
                id: "water",
                kind: .water,
                time: last,
                title: "Вода",
                subtitle: "\(Fmt.int(total)) мл · \(timesText(water.count))"
            ))
        }

        return result.sorted { $0.time < $1.time }
    }

    /// «Яйцо • Кофе • Хлеб и ещё 2».
    static func namesText(_ names: [String]) -> String {
        var unique: [String] = []
        for name in names where !unique.contains(name) {
            unique.append(name)
        }
        let shown = unique.prefix(maxNamesInSubtitle).joined(separator: " • ")
        let rest = unique.count - maxNamesInSubtitle
        return rest > 0 ? "\(shown) и ещё \(rest)" : shown
    }

    /// «1 раз», «3 раза», «5 раз».
    static func timesText(_ count: Int) -> String {
        let mod10 = count % 10
        let mod100 = count % 100
        if (2...4).contains(mod10) && !(12...14).contains(mod100) { return "\(count) раза" }
        return "\(count) раз"
    }
}
