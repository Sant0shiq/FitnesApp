import Foundation
import SwiftData

/// Поза в комплексе йоги: сколько держать и на что обратить внимание.
struct YogaPose: Hashable {
    let name: String
    let seconds: Int
    let cue: String
    /// Делать на каждую сторону (время удваивается).
    var bothSides = false

    var totalSeconds: Int { bothSides ? seconds * 2 : seconds }
}

/// Готовый комплекс йоги. Описан в коде, в базе хранятся только минуты занятия.
struct YogaFlow: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let poses: [YogaPose]
    var note: String? = nil

    var totalSeconds: Int { poses.reduce(0) { $0 + $1.totalSeconds } }
    var minutes: Int { max(1, Int((Double(totalSeconds) / 60).rounded())) }
}

/// Шаги занятия: позы с двумя сторонами разворачиваются в «правая» и «левая».
struct YogaStep: Hashable {
    let title: String
    let seconds: Int
    let cue: String
}

enum YogaFlows {
    static let safetyNote = "Двигайся без боли и не задерживай дыхание. Если что-то болит — уменьши амплитуду или пропусти позу."

    static let all: [YogaFlow] = [
        YogaFlow(id: "morning", title: "Утренняя", subtitle: "Мягко разбудить тело", poses: [
            YogaPose(name: "Дыхание сидя", seconds: 60, cue: "Спина прямая, медленный вдох и выдох носом."),
            YogaPose(name: "Кошка — корова", seconds: 60, cue: "На вдохе прогиб, на выдохе округли спину. Плавно, в ритме дыхания."),
            YogaPose(name: "Собака мордой вниз", seconds: 45, cue: "Таз вверх, колени можно согнуть, спина длинная."),
            YogaPose(name: "Низкий выпад, руки вверх", seconds: 30, cue: "Колено над пяткой, таз мягко вниз.", bothSides: true),
            YogaPose(name: "Воин II", seconds: 30, cue: "Переднее колено смотрит на носок, руки в стороны.", bothSides: true),
            YogaPose(name: "Наклон стоя", seconds: 45, cue: "Колени слегка согнуты, шея расслаблена."),
            YogaPose(name: "Скручивание лёжа", seconds: 30, cue: "Колени в сторону, плечи на полу.", bothSides: true),
            YogaPose(name: "Шавасана", seconds: 120, cue: "Лёжа на спине, полностью расслабься.")
        ]),
        YogaFlow(id: "after_gym", title: "Растяжка после зала", subtitle: "Ноги, таз, спина", poses: [
            YogaPose(name: "Поза ребёнка", seconds: 60, cue: "Таз к пяткам, руки вперёд, дыши в спину."),
            YogaPose(name: "Собака мордой вниз", seconds: 45, cue: "Пятки тянутся к полу, без рывков."),
            YogaPose(name: "Голубь", seconds: 45, cue: "Переднюю голень положи поудобнее, таз ровно.", bothSides: true),
            YogaPose(name: "Растяжка задней поверхности лёжа", seconds: 30, cue: "Нога вверх, можно с ремнём или полотенцем.", bothSides: true),
            YogaPose(name: "Бабочка", seconds: 60, cue: "Стопы вместе, колени вниз без давления."),
            YogaPose(name: "Скручивание лёжа", seconds: 30, cue: "Колени в сторону, взгляд в другую.", bothSides: true),
            YogaPose(name: "Шавасана", seconds: 60, cue: "Расслабься и восстанови дыхание.")
        ]),
        YogaFlow(id: "gentle_back", title: "Мягко для спины", subtitle: "Без нагрузки на поясницу", poses: [
            YogaPose(name: "Дыхание лёжа", seconds: 60, cue: "Колени согнуты, ладони на животе."),
            YogaPose(name: "Колени к груди", seconds: 60, cue: "Обними колени, мягко покачайся."),
            YogaPose(name: "Кошка — корова", seconds: 60, cue: "Маленькая амплитуда, без боли."),
            YogaPose(name: "Поза ребёнка", seconds: 60, cue: "Можно подложить подушку под живот."),
            YogaPose(name: "Сфинкс", seconds: 45, cue: "На предплечьях, прогиб совсем небольшой."),
            YogaPose(name: "Мост", seconds: 45, cue: "Таз вверх плавно, без перенапряжения."),
            YogaPose(name: "Скручивание лёжа", seconds: 30, cue: "Только до комфортной точки.", bothSides: true),
            YogaPose(name: "Шавасана", seconds: 120, cue: "Колени можно оставить согнутыми.")
        ], note: "При острой или новой боли в спине лучше сначала посоветоваться с врачом.")
    ]

    static func steps(_ flow: YogaFlow) -> [YogaStep] {
        flow.poses.flatMap { pose -> [YogaStep] in
            pose.bothSides
                ? [YogaStep(title: "\(pose.name) — правая", seconds: pose.seconds, cue: pose.cue),
                   YogaStep(title: "\(pose.name) — левая", seconds: pose.seconds, cue: pose.cue)]
                : [YogaStep(title: pose.name, seconds: pose.seconds, cue: pose.cue)]
        }
    }

    /// Записывает минуты занятия в активность дня (они идут в «Активные минуты» на главной).
    static func logMinutes(_ minutes: Int, day: Date = .now, in context: ModelContext) throws {
        guard minutes > 0 else { return }
        let start = DayRange.start(of: day)
        let end = DayRange.nextDayStart(after: start)
        try DataStore.commit(context, action: "log yoga") {
            let existing = try context.fetch(FetchDescriptor<DailyActivity>(
                predicate: #Predicate { $0.day >= start && $0.day < end }, sortBy: [SortDescriptor(\.day)]))
            if let record = existing.first {
                record.cardioMinutes += minutes
            } else {
                context.insert(DailyActivity(day: start, cardioMinutes: minutes))
            }
        }
    }
}
