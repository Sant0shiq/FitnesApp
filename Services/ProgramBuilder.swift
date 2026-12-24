import Foundation
import SwiftData

/// Опыт в зале — от него зависит число подходов.
enum TrainingExperience: String, CaseIterable, Identifiable {
    case beginner, intermediate
    var id: String { rawValue }
    var title: String { self == .beginner ? "До года" : "Больше года" }
}

/// Одна тренировка предложенной программы.
struct BuiltWorkout: Equatable {
    let title: String
    let focus: String
    let exercises: [ProgramExercise]
}

extension ProgramExercise: Equatable {
    static func == (a: ProgramExercise, b: ProgramExercise) -> Bool {
        a.key == b.key && a.sets == b.sets && a.repMin == b.repMin && a.repMax == b.repMax
    }
}

/// Готовая программа на неделю: сплит, тренировки и что было учтено.
struct BuiltProgram: Equatable {
    let split: String
    let schedule: String
    let workouts: [BuiltWorkout]
    let notes: [String]
}

/// Собирает программу из справочника упражнений по ответам: дни в неделю, цель, опыт, ограничения.
/// Ничего не сохраняет само — пользователь смотрит и подтверждает.
enum ProgramBuilder {
    static let daysRange = 2...5

    private enum Role { case main, accessory, isolation }
    private struct Slot { let key: String; let role: Role }

    private static func main(_ key: String) -> Slot { Slot(key: key, role: .main) }
    private static func acc(_ key: String) -> Slot { Slot(key: key, role: .accessory) }
    private static func iso(_ key: String) -> Slot { Slot(key: key, role: .isolation) }

    /// Замены при ограничениях: упражнение → чем заменить (nil — убрать).
    private static let swaps: [LimitationArea: [String: String?]] = [
        .back: ["romanian_deadlift": "leg_curl", "horizontal_row": "chest_supported_row"],
        .knee: ["leg_extension": nil],
        .hip: ["romanian_deadlift": "leg_curl"],
        .shoulder: ["seated_db_press": nil, "bench_press": "incline_db_press"],
        .neck: ["seated_db_press": nil],
        .wrist: [:],
        .ankle: ["calves": nil],
        .other: [:],
    ]

    static func build(days: Int, goal: BodyGoal, experience: TrainingExperience,
                      limitations: [LimitationArea] = []) -> BuiltProgram {
        let days = min(max(days, daysRange.lowerBound), daysRange.upperBound)
        let (split, schedule, templates) = templates(for: days)
        var notes: [String] = []
        let areas = Set(limitations)

        let workouts = templates.map { t -> BuiltWorkout in
            var seen = Set<String>()
            var items: [ProgramExercise] = []
            for slot in t.slots {
                var key: String? = slot.key
                for area in areas.sorted(by: { $0.rawValue < $1.rawValue }) {
                    if let current = key, let swap = swaps[area]?[current] { key = swap }
                }
                guard let final = key, !seen.contains(final) else { continue }
                seen.insert(final)
                items.append(target(final, role: slot.role, goal: goal, experience: experience))
            }
            return BuiltWorkout(title: t.title, focus: t.focus, exercises: items)
        }

        switch goal {
        case .gain: notes.append("Цель — набор: основные упражнения в 6–10 повторах, вес растёт быстрее.")
        case .lose: notes.append("Цель — похудение: 8–12 повторов, задача — сохранить силу в дефиците.")
        case .maintain: notes.append("Цель — поддержание: 8–12 повторов, ровный рост нагрузки.")
        }
        notes.append("Прогрессия: дошёл до верхней границы повторов во всех подходах — прибавляй вес. Приложение подскажет на тренировке.")
        if !areas.isEmpty {
            let names = areas.map(\.title).sorted().joined(separator: ", ")
            notes.append("С учётом ограничений (\(names)) часть упражнений заменена или убрана. Это не медицинская рекомендация.")
        }
        return BuiltProgram(split: split, schedule: schedule, workouts: workouts, notes: notes)
    }

    private static func target(_ key: String, role: Role, goal: BodyGoal, experience: TrainingExperience) -> ProgramExercise {
        let extra = experience == .intermediate ? 1 : 0
        switch role {
        case .main:
            let reps = goal == .gain ? (6, 10) : (8, 12)
            return ProgramExercise(key: key, sets: 3 + extra, repMin: reps.0, repMax: reps.1)
        case .accessory:
            return ProgramExercise(key: key, sets: 3, repMin: 8, repMax: 12)
        case .isolation:
            return ProgramExercise(key: key, sets: 2 + extra, repMin: 12, repMax: 15)
        }
    }

    private struct Template { let title: String; let focus: String; let slots: [Slot] }

    private static func templates(for days: Int) -> (String, String, [Template]) {
        let fullA = Template(title: "Всё тело A", focus: "Ноги · грудь · спина", slots: [
            main("squat_or_leg_press"), main("bench_press"), acc("lat_pulldown"),
            acc("romanian_deadlift"), iso("lateral_raise"), iso("abs")])
        let fullB = Template(title: "Всё тело B", focus: "Спина · ноги · плечи", slots: [
            main("romanian_deadlift"), main("horizontal_row"), acc("incline_db_press"),
            acc("seated_db_press"), iso("leg_curl"), iso("biceps"), iso("triceps")])
        let fullC = Template(title: "Всё тело C", focus: "Ноги · грудь · руки", slots: [
            main("squat_or_leg_press"), main("incline_press"), acc("pullup_or_pulldown"),
            acc("leg_extension"), iso("rear_delt"), iso("calves"), iso("abs")])
        let upper1 = Template(title: "Верх 1", focus: "Грудь · спина · руки", slots: [
            main("bench_press"), main("horizontal_row"), acc("seated_db_press"),
            acc("lat_pulldown"), iso("lateral_raise"), iso("biceps"), iso("triceps")])
        let lower1 = Template(title: "Низ 1", focus: "Квадрицепс · ягодицы", slots: [
            main("squat_or_leg_press"), acc("romanian_deadlift"), acc("leg_extension"),
            iso("leg_curl"), iso("calves"), iso("abs")])
        let upper2 = Template(title: "Верх 2", focus: "Спина · плечи · грудь", slots: [
            main("pullup_or_pulldown"), main("incline_press"), acc("chest_supported_row"),
            acc("incline_db_press"), iso("rear_delt"), iso("lateral_raise"), iso("biceps")])
        let lower2 = Template(title: "Низ 2", focus: "Бицепс бедра · ягодицы", slots: [
            main("romanian_deadlift"), acc("squat_or_leg_press"), iso("leg_curl"),
            iso("leg_extension"), iso("calves"), iso("abs")])
        let push = Template(title: "Жим", focus: "Грудь · плечи · трицепс", slots: [
            main("bench_press"), acc("incline_db_press"), acc("seated_db_press"),
            iso("lateral_raise"), iso("triceps")])
        let pull = Template(title: "Тяга", focus: "Спина · задняя дельта · бицепс", slots: [
            main("pullup_or_pulldown"), main("horizontal_row"), acc("chest_supported_row"),
            iso("rear_delt"), iso("biceps")])
        let legs = Template(title: "Ноги", focus: "Ноги · пресс", slots: [
            main("squat_or_leg_press"), acc("romanian_deadlift"), iso("leg_extension"),
            iso("leg_curl"), iso("calves"), iso("abs")])

        switch days {
        case 2: return ("Всё тело ×2", "Например, пн и чт", [fullA, fullB])
        case 3: return ("Всё тело ×3", "Например, пн, ср, пт", [fullA, fullB, fullC])
        case 4: return ("Верх / низ", "Например, пн, вт, чт, пт", [upper1, lower1, upper2, lower2])
        default: return ("Жим / тяга / ноги + верх / низ", "Например, пн–пт, выходные — отдых", [push, pull, legs, upper1, lower2])
        }
    }

    /// Сохраняет программу как свои программы (WorkoutPlan). Одна транзакция на всё:
    /// при ошибке ничего не добавится. Старые программы и тренировки не трогаются.
    @discardableResult
    static func save(_ program: BuiltProgram, in context: ModelContext) throws -> [WorkoutPlan] {
        try DataStore.commit(context, action: "save built program") {
            try ExerciseSeeder.insertMissing(in: context)
            let existing = (try? context.fetch(FetchDescriptor<WorkoutPlan>())) ?? []
            var position = (existing.map(\.position).max() ?? -1) + 1
            var plans: [WorkoutPlan] = []
            for workout in program.workouts {
                let plan = WorkoutPlan(title: String(workout.title.prefix(WorkoutPlanService.maxTitleLength)),
                                       focus: workout.focus, position: position)
                position += 1
                context.insert(plan)
                for (index, item) in workout.exercises.enumerated() {
                    let row = WorkoutPlanExercise(exerciseKey: item.key, position: index,
                                                  sets: item.sets, repMin: item.repMin, repMax: item.repMax)
                    context.insert(row)
                    row.plan = plan
                }
                plans.append(plan)
            }
            return plans
        }
    }
}
