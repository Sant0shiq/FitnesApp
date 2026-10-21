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
    let suggestedCode: String

    private let finished: [Workout]

    /// finished — завершённые тренировки, от новых к старым.
    init(finished: [Workout], active: [Workout]) {
        self.finished = finished
        self.active = active.first
        lastFinished = finished.first
        finishedToday = finished.first { Calendar.current.isDateInToday($0.date) }
        suggestedCode = WorkoutPrograms.nextCode(after: finished.first?.templateCode)
    }

    /// Дата последнего выполнения программы.
    func lastDate(for code: String) -> Date? {
        finished.first { $0.templateCode == code }?.date
    }
}
