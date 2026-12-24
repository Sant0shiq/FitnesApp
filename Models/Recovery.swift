import Foundation
import SwiftData

/// Запись сна за одну ночь. `day` — начало дня пробуждения (одна запись на день, повтор — замена).
/// Это самонаблюдение, а не медицинское измерение.
@Model
final class SleepEntry {
    var day: Date = Date.now
    /// Время отхода ко сну и пробуждения, если указаны.
    var bedtime: Date? = nil
    var wakeTime: Date? = nil
    /// Длительность сна в часах (вводится вручную или считается по времени).
    var hours: Double = 0
    /// Субъективное качество, 1–5; 0 — не указано.
    var quality: Int = 0
    /// Сколько раз просыпался.
    var awakenings: Int = 0
    var note: String = ""
    var createdAt: Date = Date.now

    init(day: Date, hours: Double, quality: Int = 0, awakenings: Int = 0,
         bedtime: Date? = nil, wakeTime: Date? = nil, note: String = "", createdAt: Date = .now) {
        self.day = day
        self.hours = hours
        self.quality = quality
        self.awakenings = awakenings
        self.bedtime = bedtime
        self.wakeTime = wakeTime
        self.note = note
        self.createdAt = createdAt
    }
}

/// Добровольный короткий чек-ин самочувствия. Шкалы 1–5; 0 — не указано.
/// Личные записи: в AI не отправляются без отдельного согласия.
@Model
final class MoodCheckIn {
    var date: Date = Date.now
    var mood: Int = 0
    var stress: Int = 0
    var energy: Int = 0
    var motivation: Int = 0
    var note: String = ""

    init(date: Date = .now, mood: Int = 0, stress: Int = 0, energy: Int = 0, motivation: Int = 0, note: String = "") {
        self.date = date
        self.mood = mood
        self.stress = stress
        self.energy = energy
        self.motivation = motivation
        self.note = note
    }
}

/// Ограничение для тренировок (дом и зал): что беспокоит и чего избегать.
/// Хранится словами самого пользователя; приложение не ставит диагнозов.
@Model
final class TrainingLimitation {
    /// Зона: строковый ключ (`back`, `knee`, `shoulder`, `neck`, `wrist`, `hip`, `ankle`, `other`).
    var areaRaw: String = "other"
    var title: String = ""
    /// Чего избегать или как облегчать, своими словами.
    var avoidNote: String = ""
    /// Рекомендации врача или физиотерапевта, если есть.
    var doctorAdvice: String = ""
    var isActive: Bool = true
    var createdAt: Date = Date.now

    init(areaRaw: String, title: String, avoidNote: String = "", doctorAdvice: String = "",
         isActive: Bool = true, createdAt: Date = .now) {
        self.areaRaw = areaRaw
        self.title = title
        self.avoidNote = avoidNote
        self.doctorAdvice = doctorAdvice
        self.isActive = isActive
        self.createdAt = createdAt
    }
}
