import Foundation
import SwiftData

/// Одна тренировка (A, B или C) с её упражнениями и подходами.
@Model
final class Workout {
    /// Дата и время начала.
    var date: Date = Date.now
    /// Код программы: "A", "B" или "C".
    var templateCode: String = ""
    var title: String = ""
    var isFinished: Bool = false
    var notes: String = ""
    /// Когда тренировку завершили.
    var finishedAt: Date? = nil

    @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.workout)
    var workoutExercises: [WorkoutExercise] = []

    init(date: Date = .now, templateCode: String, title: String) {
        self.date = date
        self.templateCode = templateCode
        self.title = title
    }

    /// Упражнения в порядке программы.
    var orderedExercises: [WorkoutExercise] {
        workoutExercises.sorted { $0.position < $1.position }
    }

    /// Сколько подходов выполнено за тренировку.
    var completedSetsCount: Int {
        workoutExercises.reduce(0) { $0 + $1.completedSets.count }
    }

    /// Длительность в минутах (если тренировка завершена).
    var durationMinutes: Int? {
        guard let finishedAt else { return nil }
        let minutes = Int(finishedAt.timeIntervalSince(date) / 60)
        return minutes > 0 ? minutes : nil
    }
}
