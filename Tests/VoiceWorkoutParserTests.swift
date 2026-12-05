import XCTest
import SwiftData
@testable import FitnessApp

/// Подходы голосом: разбор фраз и запись в тренировку.
@MainActor
final class VoiceWorkoutParserTests: XCTestCase {
    private let bench = VoiceExerciseRef(key: "bench_press", name: "Жим штанги лёжа")
    private let pullups = VoiceExerciseRef(key: "pullups", name: "Подтягивания")
    private let squat = VoiceExerciseRef(key: "squat", name: "Приседания со штангой")
    private var all: [VoiceExerciseRef] { [bench, pullups, squat] }

    private func parse(_ text: String, current: VoiceExerciseRef? = nil) -> [VoiceSetDraft] {
        VoiceWorkoutParser.parse(text, exercises: all, current: current)
    }

    func testWeightOnReps() {
        let result = parse("жим лёжа 80 на 8")
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].exercise, bench)
        XCTAssertEqual(result[0].weight, 80)
        XCTAssertEqual(result[0].reps, 8)
        XCTAssertEqual(result[0].count, 1)
    }

    func testSeveralSetsInheritExercise() {
        let result = parse("жим 80 на 8, потом 85 на 6")
        XCTAssertEqual(result.map(\.weight), [80, 85])
        XCTAssertEqual(result.map(\.reps), [8, 6])
        XCTAssertEqual(result.map(\.exercise), [bench, bench])
    }

    func testWordNumbersAndCompound() {
        let result = parse("восемьдесят пять на шесть", current: bench)
        XCTAssertEqual(result.first?.weight, 85)
        XCTAssertEqual(result.first?.reps, 6)
        XCTAssertEqual(result.first?.exercise, bench, "без названия — текущее упражнение")
    }

    func testSetsByReps() {
        let words = parse("подтягивания три подхода по десять")
        XCTAssertEqual(words.first?.exercise, pullups)
        XCTAssertEqual(words.first?.count, 3)
        XCTAssertEqual(words.first?.reps, 10)
        XCTAssertNil(words.first?.weight)

        let short = parse("приседания 3 по 10 с весом 60")
        XCTAssertEqual(short.first?.exercise, squat)
        XCTAssertEqual(short.first?.count, 3)
        XCTAssertEqual(short.first?.reps, 10)
        XCTAssertEqual(short.first?.weight, 60)
    }

    func testKilogramsAndTimes() {
        let result = parse("присед 100 кг 5 раз")
        XCTAssertEqual(result.first?.exercise, squat)
        XCTAssertEqual(result.first?.weight, 100)
        XCTAssertEqual(result.first?.reps, 5)

        let times = parse("82,5х6", current: bench)
        XCTAssertEqual(times.first?.weight, 82.5)
        XCTAssertEqual(times.first?.reps, 6)
    }

    func testRepsOnlyAndBodyweight() {
        let result = parse("подтягивания 12")
        XCTAssertEqual(result.first?.reps, 12)
        XCTAssertNil(result.first?.weight)
        let noWeight = parse("подтягивания без веса 12 раз")
        XCTAssertNil(noWeight.first?.weight)
        XCTAssertEqual(noWeight.first?.reps, 12)
    }

    func testUnknownExerciseAndNoNumbers() {
        let unknown = parse("становая 120 на 5")
        XCTAssertEqual(unknown.count, 1)
        XCTAssertNil(unknown.first?.exercise, "нет такого упражнения в тренировке и нет текущего")
        XCTAssertTrue(parse("жим лёжа").isEmpty)
        XCTAssertTrue(parse("жим 80 на 900").isEmpty, "нереальные повторы отбрасываются")
    }

    // MARK: - Запись

    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    func testLogFillsFreeSetsThenAddsNew() throws {
        let context = try makeContext()
        let program = WorkoutProgram(code: "T", title: "Тест", focus: "", exercises: [
            ProgramExercise(key: "bench_press", sets: 2, repMin: 5, repMax: 8)
        ])
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        let ref = VoiceExerciseRef(key: "bench_press", name: "Жим штанги лёжа")

        let logged = try WorkoutService.logVoiceSets([
            VoiceSetDraft(exercise: ref, weight: 80, reps: 8, count: 3, phrase: "80 на 8 три подхода"),
            VoiceSetDraft(exercise: nil, weight: 50, reps: 5, count: 1, phrase: "не найдено")
        ], in: workout, context: context)

        XCTAssertEqual(logged, 3)
        let sets = try XCTUnwrap(workout.orderedExercises.first).orderedSets
        XCTAssertEqual(sets.count, 3, "два пустых подхода заполнены, третий добавлен")
        XCTAssertEqual(sets.map(\.setNumber), [1, 2, 3])
        XCTAssertTrue(sets.allSatisfy { $0.isCompleted && $0.weight == 80 && $0.reps == 8 })
    }

    func testFinishedWorkoutIsNotChanged() throws {
        let context = try makeContext()
        let program = WorkoutProgram(code: "T", title: "Тест", focus: "", exercises: [
            ProgramExercise(key: "bench_press", sets: 1, repMin: 5, repMax: 8)
        ])
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        workout.isFinished = true
        let ref = VoiceExerciseRef(key: "bench_press", name: "Жим штанги лёжа")
        XCTAssertEqual(try WorkoutService.logVoiceSets([VoiceSetDraft(exercise: ref, weight: 80, reps: 8, count: 1, phrase: "")], in: workout, context: context), 0)
    }
}
