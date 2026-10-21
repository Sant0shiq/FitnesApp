import XCTest

final class FitnessNavigationUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testMainTabsAndTrackingScreensOpen() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing"]
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["Главная"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Питание"].tap()
        XCTAssertTrue(app.tabBars.buttons["Питание"].exists)
        app.tabBars.buttons["Тренировки"].tap()
        XCTAssertTrue(app.tabBars.buttons["Тренировки"].exists)
        app.tabBars.buttons["Ещё"].tap()

        let weight = app.cells.containing(.staticText, identifier: "Вес").firstMatch
        XCTAssertTrue(weight.waitForExistence(timeout: 10))
        weight.tap()
        XCTAssertTrue(app.navigationBars["Вес"].waitForExistence(timeout: 10))
        app.navigationBars["Вес"].buttons.firstMatch.tap()

        let water = app.cells.containing(.staticText, identifier: "Вода").firstMatch
        XCTAssertTrue(water.waitForExistence(timeout: 10))
        water.tap()
        XCTAssertTrue(app.navigationBars["Вода"].waitForExistence(timeout: 10))
    }

    func testAddWeightFromEmptyState() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Ещё"].tap()
        app.cells.containing(.staticText, identifier: "Вес").firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Вес"].waitForExistence(timeout: 10))

        let add = app.buttons["Добавить вес"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        XCTAssertTrue(app.navigationBars["Новый вес"].waitForExistence(timeout: 10))
        let weightField = app.textFields["0,0"]
        XCTAssertTrue(weightField.waitForExistence(timeout: 10))
        weightField.tap()
        weightField.typeText("110")
        app.buttons["Сохранить"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "110")).firstMatch.waitForExistence(timeout: 10))
    }
    func testQuickAddWaterUpdatesDailyLog() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Ещё"].tap()
        let water = app.cells.containing(.staticText, identifier: "Вода").firstMatch
        XCTAssertTrue(water.waitForExistence(timeout: 10))
        water.tap()
        XCTAssertTrue(app.navigationBars["Вода"].waitForExistence(timeout: 10))

        let add250 = app.buttons["Добавить 250 миллилитров"]
        XCTAssertTrue(add250.waitForExistence(timeout: 10))
        add250.tap()
        XCTAssertTrue(app.staticTexts["+250 мл"].waitForExistence(timeout: 10))
    }


    func testNutritionAddFoodPickerOpens() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Питание"].tap()
        XCTAssertTrue(app.navigationBars["Питание"].waitForExistence(timeout: 10))
        let addFood = app.buttons["Добавить продукт"].firstMatch
        XCTAssertTrue(addFood.waitForExistence(timeout: 10))
        addFood.tap()
        XCTAssertTrue(app.sheets.firstMatch.waitForExistence(timeout: 10))
    }

    func testWorkoutStartOpensSession() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Тренировки"].tap()
        XCTAssertTrue(app.navigationBars["Тренировки"].waitForExistence(timeout: 10))
        let start = app.buttons["Начать тренировку"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        XCTAssertTrue(app.buttons["Продолжить тренировку"].waitForExistence(timeout: 10) || app.navigationBars.count > 1)
    }
}
