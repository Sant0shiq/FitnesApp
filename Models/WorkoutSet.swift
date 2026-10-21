import Foundation
import SwiftData

/// Один подход: вес × повторения, RIR (сколько повторений осталось «в запасе») и отметка «выполнен».
@Model
final class WorkoutSet {
    var setNumber: Int = 1
    var weight: Double = 0
    var reps: Int = 0
    var rir: Int? = nil
    var isCompleted: Bool = false
    var completedAt: Date = Date.now
    var workoutExercise: WorkoutExercise?

    init(setNumber: Int, weight: Double = 0, reps: Int = 0, rir: Int? = nil) {
        self.setNumber = setNumber
        self.weight = weight
        self.reps = reps
        self.rir = rir
    }
}
