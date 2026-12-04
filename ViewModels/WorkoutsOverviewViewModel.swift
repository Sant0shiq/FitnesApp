import Foundation

/// Готовит данные для вкладки «Тренировки».
struct WorkoutsOverviewViewModel {
    /// Незавершённая тренировка (если начата и не закончена).
    let active: Workout?
    /// Последняя завершённая тренировка.
    let lastFinished: Workout?
    /// Завершённая сегодня тренировка (если была).
    let finishedToday: Workout?
    /// Какую программу логично сделать сегодня: следующая по кругу A → B → C.
    /// Тренировки по своим программам круг не сдвигают.
    let suggestedCode: String

    private let finished: [Workout]

    /// finished — завершённые тренировки, от новых к старым.
    init(finished: [Workout], active: [Workout]) {
        self.finished = finished
        self.active = active.first
        lastFinished = finished.first
        finishedToday = finished.first { Calendar.current.isDateInToday($0.date) }
        let lastBuiltIn = finished.first { WorkoutPrograms.isBuiltIn(code: $0.templateCode) }
        suggestedCode = WorkoutPrograms.nextCode(after: lastBuiltIn?.templateCode)
    }

    /// Дата последнего выполнения программы.
    func lastDate(for code: String) -> Date? {
        finished.first { $0.templateCode == code }?.date
    }
}
