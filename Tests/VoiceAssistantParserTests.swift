import XCTest
@testable import FitnessApp

/// Голосовой помощник: одна фраза — еда, вода, вес, подходы. Только разбор, без записи.
final class VoiceAssistantParserTests: XCTestCase {
    private let foods = [
        VoiceFoodRef(name: "Гречка варёная"),
        VoiceFoodRef(name: "Яйцо варёное", gramsPerPiece: 55),
        VoiceFoodRef(name: "Банан", gramsPerPiece: 120)
    ]
    private let bench = VoiceExerciseRef(key: "bench_press", name: "Жим штанги лёжа")
    private let pullups = VoiceExerciseRef(key: "pullups", name: "Подтягивания")

    private func parse(_ text: String, workout: Bool = false, meal: MealType = .lunch) -> [VoiceCommand] {
        VoiceAssistantParser.parse(
            text,
            foods: foods,
            exercises: workout ? [bench, pullups] : [],
            current: workout ? bench : nil,
            defaultMeal: meal
        )
    }

    func testMixedPhrase() {
        let result = parse("на завтрак 2 яйца и гречка 150 г, выпил 500 мл воды, вес 82,5")
        XCTAssertEqual(result.count, 4)
        guard case .food(let eggs, let meal1) = result[0], case .food(let buckwheat, let meal2) = result[1] else {
            return XCTFail("ожидалась еда: \(result)")
        }
        XCTAssertEqual(eggs.foodName, "Яйцо варёное")
        XCTAssertEqual(eggs.grams, 110)
        XCTAssertEqual(buckwheat.foodName, "Гречка варёная")
        XCTAssertEqual(buckwheat.grams, 150)
        XCTAssertEqual(meal1, .breakfast, "«на завтрак» задаёт приём пищи")
        XCTAssertEqual(meal2, .breakfast, "и для следующих продуктов")
        XCTAssertEqual(result[2], .water(milliliters: 500, phrase: "выпил 500 мл воды"))
        guard case .weight(let kg, _) = result[3] else { return XCTFail("ожидался вес") }
        XCTAssertEqual(kg, 82.5)
    }

    func testDefaultMealByTime() {
        let result = parse("банан", meal: .snack)
        guard case .food(let item, let meal) = result.first else { return XCTFail() }
        XCTAssertEqual(item.foodName, "Банан")
        XCTAssertEqual(meal, .snack)
    }

    func testWaterAmounts() {
        XCTAssertEqual(VoiceAssistantParser.water(in: "полтора литра воды"), 1500)
        XCTAssertEqual(VoiceAssistantParser.water(in: "два стакана воды"), 500)
        XCTAssertEqual(VoiceAssistantParser.water(in: "стакан воды"), 250)
        XCTAssertEqual(VoiceAssistantParser.water(in: "бутылка воды"), 500)
        XCTAssertEqual(VoiceAssistantParser.water(in: "выпил воды"), 250)
        XCTAssertEqual(VoiceAssistantParser.water(in: "воды 300"), 300)
        XCTAssertNil(VoiceAssistantParser.water(in: "10 литров воды"), "больше 5000 мл не записываем")
        XCTAssertNil(VoiceAssistantParser.water(in: "мл воды"))
    }

    func testWeightWords() {
        guard case .weight(let kg, _) = parse("вешу восемьдесят два").first else { return XCTFail() }
        XCTAssertEqual(kg, 82)
        guard case .unknown = parse("вес").first else { return XCTFail("вес без числа не записываем") }
        guard case .unknown = parse("вес 500").first else { return XCTFail("вне 30–300 кг") }
    }

    func testSetsDuringWorkout() {
        let result = parse("жим 80 на 8, подтягивания 3 подхода по 10", workout: true)
        XCTAssertEqual(result.count, 2)
        guard case .sets(let first) = result[0], case .sets(let second) = result[1] else {
            return XCTFail("ожидались подходы: \(result)")
        }
        XCTAssertEqual(first.exercise, bench)
        XCTAssertEqual(first.weight, 80)
        XCTAssertEqual(first.reps, 8)
        XCTAssertEqual(second.exercise, pullups)
        XCTAssertEqual(second.reps, 10)
        XCTAssertEqual(second.count, 3)
    }

    func testWeightPhraseDuringWorkoutIsASet() {
        guard case .sets(let draft) = parse("вес 80 на 8", workout: true).first else {
            return XCTFail("«80 на 8» в тренировке — подход")
        }
        XCTAssertEqual(draft.weight, 80)
        XCTAssertEqual(draft.reps, 8)
    }

    func testSetsWithoutWorkoutAreNotSaveable() {
        let result = parse("жим 80 на 8")
        guard case .unknown(_, let hint) = result.first else { return XCTFail() }
        XCTAssertEqual(hint, VoiceAssistantParser.noWorkoutHint)
        XCTAssertFalse(VoiceAssistantParser.isSaveable(result[0]))
    }

    func testUnknownFoodIsNotSaveable() {
        let result = parse("пицца пепперони")
        XCTAssertEqual(result.count, 1)
        XCTAssertFalse(VoiceAssistantParser.isSaveable(result[0]))
    }

    func testMealWordAloneAddsNothing() {
        let result = parse("на ужин, банан")
        XCTAssertEqual(result.count, 1)
        guard case .food(_, let meal) = result.first else { return XCTFail() }
        XCTAssertEqual(meal, .dinner)
    }

    func testLauncherFlag() {
        let defaults = UserDefaults(suiteName: "VoiceAssistantParserTests")!
        defaults.removePersistentDomain(forName: "VoiceAssistantParserTests")
        VoiceAssistantLauncher.requestOpen(defaults: defaults)
        XCTAssertTrue(defaults.bool(forKey: VoiceAssistantLauncher.pendingKey))
    }
}
