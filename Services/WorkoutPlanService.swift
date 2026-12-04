import Foundation
import SwiftData

/// Ошибки конструктора своих программ.
enum WorkoutPlanError: LocalizedError, Equatable {
    case emptyTitle
    case alreadyInPlan(String)

    var errorDescription: String? {
        switch self {
        case .emptyTitle:
            return "Введите название программы."
        case .alreadyInPlan(let name):
            return "«\(name)» уже есть в этой программе."
        }
    }
}

/// Конструктор своих программ тренировок (WorkoutPlan, схема версии 2).
///
/// Каждое действие — одна транзакция (`DataStore.commit`): при ошибке в базе не остаётся
/// частичных изменений. Программа хранит только план; прошлые тренировки по ней —
/// отдельные записи Workout, поэтому правка или удаление программы их не трогает.
enum WorkoutPlanService {
    static let maxTitleLength = 40
    static let setsRange = 1...10
    static let repsRange = 1...100

    // MARK: - Программа

    @discardableResult
    static func create(title: String, focus: String = "", in context: ModelContext) throws -> WorkoutPlan {
        let cleanTitle = try validatedTitle(title)
        return try DataStore.commit(context, action: "create workout plan") {
            let existing = (try? context.fetch(FetchDescriptor<WorkoutPlan>())) ?? []
            let position = (existing.map(\.position).max() ?? -1) + 1
            let plan = WorkoutPlan(title: cleanTitle, focus: clean(focus), position: position)
            context.insert(plan)
            return plan
        }
    }

    static func rename(_ plan: WorkoutPlan, title: String, focus: String, in context: ModelContext) throws {
        let cleanTitle = try validatedTitle(title)
        try DataStore.commit(context, action: "rename workout plan") {
            plan.title = cleanTitle
            plan.focus = clean(focus)
        }
    }

    /// Удаляет программу и её список упражнений. Прошлые тренировки по программе остаются:
    /// у них свой `templateCode`, название и подходы.
    static func delete(_ plan: WorkoutPlan, in context: ModelContext) throws {
        try DataStore.commit(context, action: "delete workout plan") {
            context.delete(plan)
        }
    }

    // MARK: - Упражнения программы

    @discardableResult
    static func addExercise(_ exercise: Exercise, to plan: WorkoutPlan, in context: ModelContext) throws -> WorkoutPlanExercise {
        if plan.orderedExercises.contains(where: { $0.exerciseKey == exercise.key }) {
            throw WorkoutPlanError.alreadyInPlan(exercise.name)
        }
        return try DataStore.commit(context, action: "add plan exercise") {
            let position = (plan.orderedExercises.last?.position ?? -1) + 1
            let item = WorkoutPlanExercise(exerciseKey: exercise.key, position: position)
            context.insert(item)
            item.plan = plan
            return item
        }
    }

    /// Цель подходов. Значения приводятся к допустимым: подходов 1–10, повторов 1–100, «до» ≥ «от».
    static func setTarget(_ item: WorkoutPlanExercise, sets: Int, repMin: Int, repMax: Int, in context: ModelContext) throws {
        let target = normalizedTarget(sets: sets, repMin: repMin, repMax: repMax)
        try DataStore.commit(context, action: "change plan target") {
            item.sets = target.sets
            item.repMin = target.repMin
            item.repMax = target.repMax
        }
    }

    static func normalizedTarget(sets: Int, repMin: Int, repMax: Int) -> (sets: Int, repMin: Int, repMax: Int) {
        let sets = min(max(sets, setsRange.lowerBound), setsRange.upperBound)
        let low = min(max(repMin, repsRange.lowerBound), repsRange.upperBound)
        let high = min(max(repMax, low), repsRange.upperBound)
        return (sets, low, high)
    }

    static func move(in plan: WorkoutPlan, from source: IndexSet, to destination: Int, in context: ModelContext) throws {
        try DataStore.commit(context, action: "move plan exercise") {
            var items = plan.orderedExercises
            items.move(fromOffsets: source, toOffset: destination)
            renumber(items)
        }
    }

    static func removeExercise(_ item: WorkoutPlanExercise, in context: ModelContext) throws {
        let plan = item.plan
        try DataStore.commit(context, action: "remove plan exercise") {
            context.delete(item)
            if let plan {
                renumber(plan.orderedExercises.filter { $0 !== item })
            }
        }
    }

    // MARK: - Запуск тренировки

    /// Своя программа в том же виде, что A/B/C: так тренировка создаётся общим `WorkoutService.startWorkout`.
    static func program(for plan: WorkoutPlan) -> WorkoutProgram {
        WorkoutProgram(
            code: plan.code,
            title: plan.title,
            focus: plan.focus,
            exercises: plan.orderedExercises.map {
                ProgramExercise(key: $0.exerciseKey, sets: $0.sets, repMin: $0.repMin, repMax: $0.repMax)
            }
        )
    }

    // MARK: - Помощники

    private static func validatedTitle(_ title: String) throws -> String {
        let cleaned = clean(title)
        guard !cleaned.isEmpty else { throw WorkoutPlanError.emptyTitle }
        return String(cleaned.prefix(maxTitleLength))
    }

    private static func clean(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func renumber(_ items: [WorkoutPlanExercise]) {
        for (index, item) in items.enumerated() where item.position != index {
            item.position = index
        }
    }
}

extension WorkoutPrograms {
    /// Готовые программы A/B/C — у них короткие коды. У своих программ код вида "P-…".
    static func isBuiltIn(code: String) -> Bool {
        program(code: code) != nil
    }

    /// Значок тренировки в истории: буква A/B/C или первая буква названия своей программы.
    static func badge(code: String, title: String) -> String {
        if isBuiltIn(code: code) || (!code.isEmpty && code.count <= 2) { return code }
        return title.first.map { String($0).uppercased() } ?? "•"
    }
}
