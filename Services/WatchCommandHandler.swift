import Foundation
import SwiftData

/// Обработка запросов с Apple Watch на iPhone. Без WatchConnectivity, чтобы проверять тестами.
/// Записывает только подтверждённое на часах: подходы начатой тренировки и воду.
@MainActor
enum WatchCommandHandler {
    static let noWorkout = "Начните тренировку на iPhone, тогда подходы можно записывать с часов."

    /// Начатая и не законченная тренировка последних 12 часов.
    static func openWorkout(in context: ModelContext, now: Date = .now) throws -> Workout? {
        let since = now.addingTimeInterval(-12 * 3600)
        var descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { !$0.isFinished && $0.date >= since },
            sortBy: [SortDescriptor(\Workout.date, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    static func exercises(of workout: Workout) -> [VoiceExerciseRef] {
        workout.orderedExercises.map { VoiceExerciseRef(key: $0.exerciseKey, name: $0.exerciseName) }
    }

    /// Упражнение, на котором пользователь сейчас: первое с невыполненным подходом.
    static func current(in workout: Workout) -> WorkoutExercise? {
        let items = workout.orderedExercises
        return items.first { $0.orderedSets.contains { !$0.isCompleted } } ?? items.last
    }

    static func snapshot(in context: ModelContext, now: Date = .now) throws -> WatchSnapshot {
        let start = DayRange.start(of: now)
        let end = DayRange.nextDayStart(after: now)
        let meals = try context.fetch(FetchDescriptor<MealEntry>(predicate: #Predicate { $0.date >= start && $0.date < end }))
        let water = try context.fetch(FetchDescriptor<WaterEntry>(predicate: #Predicate { $0.date >= start && $0.date < end }))
        let goals = Goals(settings: try context.fetch(FetchDescriptor<UserSettings>()).first)
        let workout = try openWorkout(in: context, now: now)
        return WatchSnapshot(
            kcal: meals.reduce(0) { $0 + $1.kcal },
            kcalGoal: goals.calories,
            waterMl: WaterService.total(water),
            waterGoal: goals.waterMl,
            workoutTitle: workout?.title,
            currentExercise: workout.flatMap { current(in: $0)?.exerciseName },
            completedSets: workout?.completedSetsCount ?? 0,
            updatedAt: now
        )
    }

    static func handle(_ request: WatchRequest, in context: ModelContext, now: Date = .now) -> WatchReply {
        do {
            switch request {
            case .snapshot:
                return WatchReply(snapshot: try snapshot(in: context, now: now))

            case .parseSets(let text):
                guard let workout = try openWorkout(in: context, now: now) else {
                    return WatchReply(snapshot: try snapshot(in: context, now: now), message: noWorkout, ok: false)
                }
                let refs = exercises(of: workout)
                let currentRef = current(in: workout).map { VoiceExerciseRef(key: $0.exerciseKey, name: $0.exerciseName) }
                let drafts = VoiceWorkoutParser.parse(text, exercises: refs, current: currentRef).compactMap { draft -> WatchSetDraft? in
                    guard let exercise = draft.exercise else { return nil }
                    return WatchSetDraft(exerciseKey: exercise.key, exerciseName: exercise.name, weight: draft.weight, reps: draft.reps, count: draft.count, phrase: draft.phrase)
                }
                return WatchReply(
                    snapshot: try snapshot(in: context, now: now),
                    drafts: drafts,
                    message: drafts.isEmpty ? "Не понял подход. Скажите, например: «80 на 8»." : nil,
                    ok: !drafts.isEmpty
                )

            case .logSets(let sets):
                guard let workout = try openWorkout(in: context, now: now) else {
                    return WatchReply(snapshot: try snapshot(in: context, now: now), message: noWorkout, ok: false)
                }
                let refs = exercises(of: workout)
                let drafts = sets.compactMap { set -> VoiceSetDraft? in
                    guard let ref = refs.first(where: { $0.key == set.exerciseKey }),
                          set.reps > 0, set.reps <= VoiceWorkoutParser.maxReps else { return nil }
                    if let weight = set.weight, weight < 0 || weight > VoiceWorkoutParser.maxWeight { return nil }
                    return VoiceSetDraft(exercise: ref, weight: set.weight, reps: set.reps, count: min(max(set.count, 1), VoiceWorkoutParser.maxCount), phrase: set.phrase)
                }
                let logged = try WorkoutService.logVoiceSets(drafts, in: workout, context: context, now: now)
                return WatchReply(snapshot: try snapshot(in: context, now: now), message: "Записано подходов: \(logged)", ok: logged > 0)

            case .addWater(let ml):
                guard WaterService.amountRange.contains(ml), WaterService.add(ml, to: now, in: context) else {
                    return WatchReply(snapshot: try snapshot(in: context, now: now), message: "Вода не добавлена.", ok: false)
                }
                return WatchReply(snapshot: try snapshot(in: context, now: now), message: "Добавлено \(ml) мл воды.")
            }
        } catch {
            return WatchReply(snapshot: .empty, message: "Не удалось прочитать данные на iPhone. Откройте FitLevel.", ok: false)
        }
    }
}
