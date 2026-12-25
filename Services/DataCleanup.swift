import Foundation
import OSLog
import SwiftData

/// Очистка старых записей по просьбе самого пользователя (экран «Настройки → Очистить данные»).
///
/// Правила:
/// - удаляет только то, что пользователь отметил, и только после явного подтверждения на экране;
/// - встроенные справочники (упражнения, продукты, список добавок) не трогаются — приложение
///   остаётся рабочим, как после установки;
/// - перед удалением делается проверенная резервная копия (`StoreBackup.backupOpenStore`),
///   из которой всё можно вернуть на экране «Резервные копии»; без копии очистка не выполняется;
/// - всё удаление — одно сохранение (`DataStore.commit`): при ошибке ничего не удаляется;
/// - тренировка, начатая сегодня и ещё не завершённая, не удаляется.
/// Схема базы не меняется.
enum DataCleanup {
    static let logger = Logger(subsystem: "com.fitnessapp.personaltracker", category: "cleanup")

    /// Что удалять.
    enum Category: String, CaseIterable, Identifiable, Hashable {
        /// Дневник питания, вода, отметки приёма добавок.
        case nutrition
        /// Тренировки с подходами.
        case workouts
        /// Вес, талия, фото прогресса, шаги и активность.
        case body
        /// Сон и самочувствие.
        case recovery
        /// Свои продукты и сохранённые блюда.
        case myFoods
        /// Свои программы тренировок.
        case myPrograms
        /// «Дома есть» и «Покупки».
        case pantry
        /// Анкета, цели КБЖУ и ограничения для тренировок.
        case profile

        var id: String { rawValue }

        /// Записи по датам: их можно удалить «до даты». Остальное — только целиком.
        var isJournal: Bool {
            switch self {
            case .nutrition, .workouts, .body, .recovery: return true
            case .myFoods, .myPrograms, .pantry, .profile: return false
            }
        }

        var title: String {
            switch self {
            case .nutrition: return "Питание, вода, добавки"
            case .workouts: return "Тренировки"
            case .body: return "Вес, талия, фото, шаги"
            case .recovery: return "Сон и самочувствие"
            case .myFoods: return "Мои продукты и блюда"
            case .myPrograms: return "Мои программы тренировок"
            case .pantry: return "Дома есть и покупки"
            case .profile: return "Анкета, цели и ограничения"
            }
        }

        var detail: String {
            switch self {
            case .nutrition: return "Записи еды, воды и отметки «принял» у добавок. Сам список добавок остаётся."
            case .workouts: return "Тренировки с подходами и история упражнений. Справочник упражнений остаётся."
            case .body: return "Записи веса и талии, фото прогресса, шаги и активные калории."
            case .recovery: return "Записи сна и чек-ины самочувствия."
            case .myFoods: return "Продукты, которые вы добавили сами, и сохранённые блюда. Встроенная база продуктов остаётся."
            case .myPrograms: return "Программы, которые вы собрали сами. Встроенные A/B/C остаются."
            case .pantry: return "Списки «Дома есть» и «Покупки»."
            case .profile: return "Ответы анкеты и цели питания вернутся к стартовым, ограничения удалятся."
            }
        }

        /// Что отмечено по умолчанию: только записи по датам.
        static var defaultSelection: Set<Category> { Set(allCases.filter(\.isJournal)) }
    }

    /// Период: всё или только записи до начала выбранного дня.
    enum Scope: Equatable {
        case all
        case before(Date)

        /// Запись с этой датой попадает в очистку.
        func includes(_ date: Date) -> Bool {
            switch self {
            case .all: return true
            case .before(let day): return date < DayRange.start(of: day)
            }
        }
    }

    enum Failure: Error, Equatable {
        /// Нечего выбирать: ни одной категории.
        case nothingSelected
        /// Не удалось сделать резервную копию — очистка не выполнялась.
        case backupFailed
    }

    /// Сколько записей будет удалено, по категориям (для экрана перед подтверждением).
    static func counts(
        _ categories: Set<Category>, scope: Scope, in context: ModelContext, now: Date = .now
    ) throws -> [Category: Int] {
        var result: [Category: Int] = [:]
        for category in categories {
            result[category] = try targets(category, scope: scope, in: context, now: now).count
        }
        return result
    }

    /// Удаляет отмеченное одним сохранением и возвращает число удалённых записей.
    /// Резервную копию делает вызывающий (`run`) — здесь только база.
    @discardableResult
    static func delete(
        _ categories: Set<Category>, scope: Scope, in context: ModelContext, now: Date = .now
    ) throws -> Int {
        guard !categories.isEmpty else { throw Failure.nothingSelected }
        return try DataStore.commit(context, action: "clean up user data") {
            var removed = 0
            for category in Category.allCases where categories.contains(category) {
                for model in try targets(category, scope: scope, in: context, now: now) {
                    context.delete(model)
                    removed += 1
                }
            }
            // В базе всегда одна запись настроек: вместо удалённой — новая со стартовыми значениями.
            if categories.contains(.profile) {
                context.insert(UserSettings())
            }
            // «Недавние» продукты — тоже история питания.
            if categories.contains(.nutrition), scope == .all {
                for food in try context.fetch(FetchDescriptor<Food>()) where food.lastUsedAt != nil || food.lastGrams != nil {
                    food.lastUsedAt = nil
                    food.lastGrams = nil
                }
            }
            return removed
        }
    }

    /// Полная очистка: резервная копия → удаление → поправка начала «Системы».
    /// `storeURL` — файл базы (nil, если база только в памяти: тогда копию сделать нельзя, и это
    /// допустимо только в тестах и превью при `requireBackup == false`).
    @discardableResult
    static func run(
        _ categories: Set<Category>,
        scope: Scope,
        in context: ModelContext,
        storeURL: URL?,
        requireBackup: Bool = true,
        backupsDirectory: URL = StoreBackup.defaultDirectory,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) throws -> (removed: Int, backup: URL?) {
        guard !categories.isEmpty else { throw Failure.nothingSelected }
        // Сначала сохраняем открытые правки, иначе они не попадут в копию.
        try DataStore.save(context, reason: "before cleanup backup")
        var backup: URL?
        if let storeURL {
            do {
                backup = try StoreBackup.backupOpenStore(storeURL: storeURL, backupsDirectory: backupsDirectory, now: now)
            } catch {
                logger.error("Cleanup backup failed: \(String(describing: error), privacy: .public)")
                throw Failure.backupFailed
            }
        } else if requireBackup {
            throw Failure.backupFailed
        }
        let removed = try delete(categories, scope: scope, in: context, now: now)
        if categories.contains(where: \.isJournal) {
            moveHunterStart(scope: scope, defaults: defaults, now: now)
        }
        logger.info("Cleanup removed \(removed) records")
        return (removed, backup)
    }

    /// «Система» считает опыт и штрафы по записям с первого дня режима. Если записи до даты удалены,
    /// эти дни иначе стали бы «пустыми» и дали бы штрафы — поэтому начало режима переносится
    /// на дату очистки (при «Всё» — на сегодня). Раньше начало не сдвигается.
    static func moveHunterStart(scope: Scope, defaults: UserDefaults = .standard, now: Date = .now) {
        let newStart: Date
        switch scope {
        case .all: newStart = DayRange.start(of: now)
        case .before(let day): newStart = DayRange.start(of: min(day, now))
        }
        let current = HunterSettings.startDate(now: now, defaults)
        if newStart > current {
            defaults.set(newStart.timeIntervalSinceReferenceDate, forKey: HunterSettings.startKey)
        }
    }

    // MARK: - Что удаляется

    private static func targets(
        _ category: Category, scope: Scope, in context: ModelContext, now: Date
    ) throws -> [any PersistentModel] {
        switch category {
        case .nutrition:
            return try dated(MealEntry.self, \.date, scope, context)
                + dated(WaterEntry.self, \.date, scope, context)
                + dated(SupplementIntake.self, \.date, scope, context)
        case .workouts:
            let today = DayRange.start(of: now)
            return try context.fetch(FetchDescriptor<Workout>()).filter { workout in
                // Начатая сегодня и не завершённая тренировка — идёт сейчас, её не трогаем.
                let inProgress = !workout.isFinished && workout.date >= today
                return scope.includes(workout.date) && !inProgress
            }
        case .body:
            return try dated(WeightEntry.self, \.date, scope, context)
                + dated(WaistEntry.self, \.date, scope, context)
                + dated(ProgressPhoto.self, \.date, scope, context)
                + dated(DailyActivity.self, \.day, scope, context)
        case .recovery:
            return try dated(SleepEntry.self, \.day, scope, context)
                + dated(MoodCheckIn.self, \.date, scope, context)
        case .myFoods:
            let custom: [any PersistentModel] = try context.fetch(
                FetchDescriptor<Food>(predicate: #Predicate<Food> { $0.isCustom == true }))
            let meals: [any PersistentModel] = try context.fetch(FetchDescriptor<Meal>())
            return custom + meals
        case .myPrograms:
            return try context.fetch(FetchDescriptor<WorkoutPlan>())
        case .pantry:
            let pantry: [any PersistentModel] = try context.fetch(FetchDescriptor<PantryItem>())
            let shopping: [any PersistentModel] = try context.fetch(FetchDescriptor<ShoppingItem>())
            return pantry + shopping
        case .profile:
            let settings: [any PersistentModel] = try context.fetch(FetchDescriptor<UserSettings>())
            let limits: [any PersistentModel] = try context.fetch(FetchDescriptor<TrainingLimitation>())
            return settings + limits
        }
    }

    private static func dated<T: PersistentModel>(
        _ type: T.Type, _ date: KeyPath<T, Date>, _ scope: Scope, _ context: ModelContext
    ) throws -> [any PersistentModel] {
        try context.fetch(FetchDescriptor<T>()).filter { scope.includes($0[keyPath: date]) }
    }
}
