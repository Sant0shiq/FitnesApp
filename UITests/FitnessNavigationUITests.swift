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

    func testBackupsScreenOpensFromMore() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing"]
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["Ещё"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Ещё"].tap()
        let backups = app.cells.containing(.staticText, identifier: "Резервные копии").firstMatch
        XCTAssertTrue(backups.waitForExistence(timeout: 10))
        backups.tap()
        XCTAssertTrue(app.navigationBars["Резервные копии"].waitForExistence(timeout: 10))
    }

    func testSystemScreenOpensFromMore() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing"]
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["Ещё"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Ещё"].tap()
        let system = app.cells.containing(.staticText, identifier: "Система").firstMatch
        XCTAssertTrue(system.waitForExistence(timeout: 10))
        system.tap()
        XCTAssertTrue(app.navigationBars["Система"].waitForExistence(timeout: 10))
    }

    /// Экран выбора добавок сам по себе, без экрана «Добавки» под ним.
    func testSupplementCatalogOpensAsRoot() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing", "-ui-open-supplement-catalog"]
        app.launch()
        XCTAssertTrue(app.navigationBars["Выбрать добавки"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.cells.containing(.button, identifier: "Креатин").firstMatch.waitForExistence(timeout: 10))
    }

    /// Другой экран из «Добавок»: история приёма.
    func testSupplementHistoryOpens() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Ещё"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Ещё"].tap()
        let supplements = app.cells.containing(.staticText, identifier: "Добавки").firstMatch
        XCTAssertTrue(supplements.waitForExistence(timeout: 10))
        supplements.tap()
        let history = app.buttons["История приёма"].firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 10))
        history.tap()
        XCTAssertTrue(app.navigationBars["История приёма"].waitForExistence(timeout: 10))
    }

    /// Владелец: «при входе в настройки добавок зависает». Экран выбора добавок и настройки
    /// одной добавки должны открываться и закрываться.
    func testSupplementPickerAndEditorOpen() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing"]
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["Ещё"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Ещё"].tap()
        let supplements = app.cells.containing(.staticText, identifier: "Добавки").firstMatch
        XCTAssertTrue(supplements.waitForExistence(timeout: 10))
        supplements.tap()
        XCTAssertTrue(app.navigationBars["Добавки"].waitForExistence(timeout: 10))

        let picker = app.buttons["Выбрать добавки"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        picker.tap()
        XCTAssertTrue(app.navigationBars["Выбрать добавки"].waitForExistence(timeout: 10))

        let creatine = app.cells.containing(.button, identifier: "Креатин").firstMatch
        XCTAssertTrue(creatine.waitForExistence(timeout: 10))
        creatine.swipeLeft()
        let configure = app.buttons["Настроить"].firstMatch
        XCTAssertTrue(configure.waitForExistence(timeout: 5))
        configure.tap()
        XCTAssertTrue(app.navigationBars["Креатин"].waitForExistence(timeout: 10))
        app.navigationBars["Креатин"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Выбрать добавки"].waitForExistence(timeout: 10))

        app.buttons["Своя добавка"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Своя добавка"].waitForExistence(timeout: 10))
        app.navigationBars["Своя добавка"].buttons["Отмена"].tap()
        XCTAssertTrue(app.navigationBars["Выбрать добавки"].waitForExistence(timeout: 10))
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

    /// Удаление свайпом спрашивает подтверждение: «Отмена» оставляет запись, «Удалить» удаляет.
    func testSwipeDeleteWaterAsksForConfirmation() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing"]
        app.launch()

        app.tabBars.buttons["Ещё"].tap()
        let water = app.cells.containing(.staticText, identifier: "Вода").firstMatch
        XCTAssertTrue(water.waitForExistence(timeout: 10))
        water.tap()
        let add250 = app.buttons["Добавить 250 миллилитров"]
        XCTAssertTrue(add250.waitForExistence(timeout: 10))
        add250.tap()
        let entry = app.staticTexts["+250 мл"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10))

        // Системная кнопка свайпа зависит от языка симулятора.
        let swipeDelete = app.buttons.matching(NSPredicate(format: "label IN %@", ["Delete", "Удалить"])).firstMatch
        let dialog = app.sheets.firstMatch

        entry.swipeLeft()
        XCTAssertTrue(swipeDelete.waitForExistence(timeout: 5))
        swipeDelete.tap()
        XCTAssertTrue(dialog.waitForExistence(timeout: 5))
        XCTAssertTrue(dialog.staticTexts["Удалить запись воды?"].exists)
        dialog.buttons["Отмена"].tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "после «Отмена» запись остаётся")

        if !swipeDelete.exists {
            entry.swipeLeft()
        }
        XCTAssertTrue(swipeDelete.waitForExistence(timeout: 5))
        swipeDelete.tap()
        XCTAssertTrue(dialog.waitForExistence(timeout: 5))
        dialog.buttons["Удалить"].tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: entry)
        wait(for: [gone], timeout: 10)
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
        XCTAssertTrue(app.staticTexts["Ввести вручную"].waitForExistence(timeout: 10))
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
        XCTAssertTrue(app.buttons["Завершить"].firstMatch.waitForExistence(timeout: 10))
    }

    /// Свайп по тренировке в истории только спрашивает: без «Удалить» тренировка остаётся.
    func testSwipeDeleteWorkoutInHistoryAsksForConfirmation() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing"]
        app.launch()

        // Пустая тренировка A: начать и сразу завершить — она попадает в историю.
        app.tabBars.buttons["Тренировки"].tap()
        let start = app.buttons["Начать тренировку"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        let finish = app.buttons["Завершить"].firstMatch
        XCTAssertTrue(finish.waitForExistence(timeout: 10))
        finish.tap()
        let finishDialog = app.sheets.firstMatch
        XCTAssertTrue(finishDialog.waitForExistence(timeout: 5))
        finishDialog.buttons["Завершить"].tap()
        XCTAssertTrue(app.navigationBars["Тренировки"].waitForExistence(timeout: 10))

        // Тренировка видна в «Последняя тренировка» и в «История»; удаление свайпом — только в истории,
        // это нижняя из строк. Список прокручиваем вниз: история может быть ниже экрана.
        let rows = app.cells.containing(.staticText, identifier: "Тренировка A")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
        app.swipeUp()
        func historyRow() -> XCUIElement { rows.element(boundBy: max(rows.count - 1, 0)) }
        XCTAssertTrue(historyRow().waitForExistence(timeout: 10))

        let swipeDelete = app.buttons.matching(NSPredicate(format: "label IN %@", ["Delete", "Удалить"])).firstMatch
        let dialog = app.sheets.firstMatch

        historyRow().swipeLeft()
        XCTAssertTrue(swipeDelete.waitForExistence(timeout: 5))
        swipeDelete.tap()
        XCTAssertTrue(dialog.waitForExistence(timeout: 5))
        XCTAssertTrue(dialog.staticTexts["Удалить тренировку?"].exists)
        dialog.buttons["Отмена"].tap()
        XCTAssertTrue(historyRow().waitForExistence(timeout: 5), "после «Отмена» тренировка остаётся")

        // Повторный свайп после «Отмена» снова открывает кнопку (с `.onDelete` она пропадала).
        historyRow().swipeLeft()
        XCTAssertTrue(swipeDelete.waitForExistence(timeout: 5))
        swipeDelete.tap()
        XCTAssertTrue(dialog.waitForExistence(timeout: 5))
        dialog.buttons["Удалить"].tap()
        // История пуста. Строки «Тренировка A» не считаем: без истории по плану снова A,
        // и её название показывает карточка «Сегодня».
        XCTAssertTrue(app.staticTexts["Завершённые тренировки появятся здесь."].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Последняя тренировка"].exists)
    }
}
