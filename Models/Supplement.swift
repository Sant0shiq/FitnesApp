import Foundation
import SwiftData

/// Спортивная добавка из справочника: креатин, омега-3 и т.д.
/// Это настройки добавки. Сами приёмы хранятся в SupplementIntake.
@Model
final class Supplement {
    /// Постоянный ключ, например "creatine". Не меняется при переименовании.
    var key: String = ""
    var name: String = ""
    /// Стандартная доза текстом: «5», «6–8», «100–200».
    var dose: String = ""
    /// Единица дозы: «г», «мг», «порция»…
    var unit: String = ""
    /// Время приёма текстом, например «утром» или «после тренировки» (необязательно).
    var timeOfDay: String = ""
    /// true — отмечать ежедневно (креатин), false — по необходимости.
    var isDaily: Bool = false
    /// Выключенная добавка не показывается в списке «Сегодня», но её история сохраняется.
    var isActive: Bool = true
    var position: Int = 0
    var note: String = ""

    /// Приёмы этой добавки. При удалении добавки приёмы НЕ удаляются:
    /// у них просто очищается ссылка, а название и доза сохранены в самой записи.
    @Relationship(deleteRule: .nullify, inverse: \SupplementIntake.supplement)
    var intakes: [SupplementIntake] = []

    init(
        key: String,
        name: String,
        dose: String,
        unit: String,
        isDaily: Bool,
        position: Int,
        note: String = "",
        timeOfDay: String = ""
    ) {
        self.key = key
        self.name = name
        self.dose = dose
        self.unit = unit
        self.isDaily = isDaily
        self.position = position
        self.note = note
        self.timeOfDay = timeOfDay
    }

    /// «5 г», «1 порция», «100–200 мг».
    var doseText: String {
        [dose, unit].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

/// Один приём добавки: когда, сколько, в какой единице.
/// Название, ключ, доза и единица копируются в запись при приёме,
/// поэтому история не меняется, если потом изменить или удалить добавку.
@Model
final class SupplementIntake {
    /// Дата и время приёма.
    var date: Date = Date.now
    /// Фактически принятая доза текстом: «5», «7».
    var doseTaken: String = ""
    var unit: String = ""
    /// Копия данных добавки на момент приёма.
    var supplementKey: String = ""
    var supplementName: String = ""
    /// Ссылка на добавку. Может стать nil, если добавку удалят.
    var supplement: Supplement?

    /// Копирует данные добавки. Связь supplement назначается после добавления в базу.
    init(snapshotOf supplement: Supplement, date: Date = .now, doseTaken: String, unit: String) {
        self.date = date
        self.doseTaken = doseTaken
        self.unit = unit
        self.supplementKey = supplement.key
        self.supplementName = supplement.name
    }

    /// «5 г»
    var doseText: String {
        [doseTaken, unit].filter { !$0.isEmpty }.joined(separator: " ")
    }
}
