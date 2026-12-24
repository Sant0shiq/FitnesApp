import Foundation

/// Одна тренировка в отчёте — без SwiftData, чтобы отчёт было легко проверить тестом.
struct ReportWorkoutRow: Equatable {
    let date: Date
    let title: String
    let sets: Int
    let volume: Double
}

/// Питание за один день в отчёте.
struct ReportDayRow: Equatable {
    let day: Date
    let values: NutritionValues
}

/// Данные для PDF-отчёта за период. Всё уже посчитано по дневнику.
struct ProgressReportInput {
    var periodDays: Int
    var start: Date
    var now: Date = .now
    var goals: Goals
    var insights: [ProgressInsight]
    var weightAverage: Double?
    var weightChange: Double?
    var waistLast: Double?
    var waistChange: Double?
    var workouts: [ReportWorkoutRow]
    var days: [ReportDayRow]
    var averageSteps: Int?
}

/// Содержимое отчёта: заголовок и разделы. Рисует его `ProgressReportRenderer`.
struct ProgressReportContent: Equatable {
    struct Table: Equatable {
        let columns: [String]
        let rows: [[String]]
    }

    struct Fact: Equatable {
        let label: String
        let value: String
        init(_ label: String, _ value: String) { self.label = label; self.value = value }
    }

    struct Section: Equatable {
        let title: String
        var facts: [Fact] = []
        var bullets: [String] = []
        var table: Table? = nil
        var note: String? = nil
    }

    let title: String
    let subtitle: String
    let sections: [Section]
    let footer: String
}

/// Отчёт за 7/30/90 дней, который можно сохранить или отправить тренеру. Только чтение.
/// Имя, фото и заметки в отчёт не попадают.
enum ProgressReport {
    static let footer = "Отчёт собран по записям дневника FitLevel. Значения приблизительные; это не медицинское заключение."

    static func content(_ input: ProgressReportInput) -> ProgressReportContent {
        let range = "\(date(input.start)) – \(date(input.now))"
        var sections: [ProgressReportContent.Section] = []

        if !input.insights.isEmpty {
            sections.append(.init(title: "Выводы", bullets: input.insights.map { marker($0.kind) + " " + $0.text }))
        }

        var body = ProgressReportContent.Section(title: "Тело")
        if let average = input.weightAverage {
            body.facts.append(.init("Вес, среднее за 7 дней", Fmt.kg(average)))
            body.facts.append(.init("Изменение веса за период", input.weightChange.map { Fmt.signedKg($0) } ?? "мало данных"))
        }
        if let waist = input.waistLast {
            body.facts.append(.init("Талия, последний замер", Fmt.cm(waist)))
            body.facts.append(.init("Изменение талии за период", input.waistChange.map { Fmt.signedCm($0) } ?? "мало данных"))
        }
        if let steps = input.averageSteps {
            body.facts.append(.init("Шаги в среднем", "\(Fmt.int(steps)) в день"))
        }
        if !body.facts.isEmpty { sections.append(body) }

        sections.append(nutritionSection(input))
        sections.append(workoutSection(input))

        return ProgressReportContent(
            title: "Отчёт за \(ProgressStreak.daysText(input.periodDays))",
            subtitle: "\(range) · создан \(Fmt.dateTime(input.now))",
            sections: sections,
            footer: footer
        )
    }

    /// Имя файла: «FitLevel-отчёт-30дн-2026-12-04.pdf».
    static func fileName(periodDays: Int, now: Date = .now) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return "FitLevel-отчёт-\(periodDays)дн-\(formatter.string(from: now)).pdf"
    }

    /// Питание по дням с записями, от старых к новым.
    static func dayRows(_ meals: [MealEntry], since start: Date, calendar: Calendar = .current) -> [ReportDayRow] {
        Dictionary(grouping: meals.filter { $0.date >= start }) { calendar.startOfDay(for: $0.date) }
            .map { day, items in ReportDayRow(day: day, values: items.reduce(NutritionValues.zero) { $0 + $1.nutrition }) }
            .sorted { $0.day < $1.day }
    }

    // MARK: - Разделы

    private static func nutritionSection(_ input: ProgressReportInput) -> ProgressReportContent.Section {
        var section = ProgressReportContent.Section(title: "Питание")
        let goals = input.goals
        guard !input.days.isEmpty else {
            section.note = "За период записей о еде нет."
            return section
        }
        let count = Double(input.days.count)
        let total = input.days.reduce(NutritionValues.zero) { $0 + $1.values }
        section.facts = [
            .init("Дней с записями", "\(input.days.count) из \(input.periodDays)"),
            .init("Калории в среднем", "\(Fmt.int(total.kcal / count)) из \(Fmt.int(goals.calories)) ккал"),
            .init("Белок в среднем", "\(Fmt.int(total.protein / count)) из \(goals.protein) г"),
            .init("Жиры в среднем", "\(Fmt.int(total.fat / count)) из \(goals.fat) г"),
            .init("Углеводы в среднем", "\(Fmt.int(total.carbs / count)) из \(goals.carbs) г")
        ]
        section.table = .init(
            columns: ["День", "Ккал", "Белок", "Жиры", "Углев."],
            rows: input.days.map { row in
                [date(row.day), Fmt.int(row.values.kcal), Fmt.int(row.values.protein), Fmt.int(row.values.fat), Fmt.int(row.values.carbs)]
            }
        )
        section.note = "Средние — только по дням, когда были записи."
        return section
    }

    private static func workoutSection(_ input: ProgressReportInput) -> ProgressReportContent.Section {
        var section = ProgressReportContent.Section(title: "Тренировки")
        let rows = input.workouts.sorted { $0.date < $1.date }
        guard !rows.isEmpty else {
            section.note = "За период тренировок нет."
            return section
        }
        let weeks = max(Double(input.periodDays) / 7, 1)
        section.facts = [
            .init("Тренировок", "\(rows.count)"),
            .init("В неделю", Fmt.number(Double(rows.count) / weeks)),
            .init("Подходов", "\(rows.reduce(0) { $0 + $1.sets })"),
            .init("Объём", "\(Fmt.int(rows.reduce(0) { $0 + $1.volume })) кг")
        ]
        section.table = .init(
            columns: ["Дата", "Тренировка", "Подходов", "Объём, кг"],
            rows: rows.map { [date($0.date), $0.title.isEmpty ? "Тренировка" : $0.title, "\($0.sets)", Fmt.int($0.volume)] }
        )
        section.note = "Объём — сумма «вес × повторения» по выполненным подходам."
        return section
    }

    // MARK: - Общее

    private static func marker(_ kind: ProgressInsight.Kind) -> String {
        switch kind {
        case .good: return "✓"
        case .attention: return "!"
        case .info: return "•"
        }
    }

    private static func date(_ value: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "dd.MM.yyyy"
        return formatter.string(from: value)
    }
}
