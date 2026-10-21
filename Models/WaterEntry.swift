import Foundation
import SwiftData

/// Выпитая вода (одно нажатие «+250 мл» = одна запись).
///
/// Идентификатор записи — встроенный в SwiftData (`entry.id`, он же `persistentModelID`).
/// Отдельное поле id не добавляется, чтобы не было двух разных идентификаторов.
@Model
final class WaterEntry {
    /// День и время, к которому относится вода (по нему считается сумма за день).
    var date: Date = Date.now
    /// Объём в миллилитрах. Имя поля осталось с этапа 1, чтобы не менять схему базы.
    var milliliters: Int = 0
    /// Когда запись создана на самом деле (этап 5).
    var createdAt: Date = Date.now

    init(date: Date = .now, milliliters: Int) {
        self.date = date
        self.milliliters = milliliters
        self.createdAt = .now
    }

    /// Объём в миллилитрах (то же самое, что `milliliters`).
    /// В запросах #Predicate используй `milliliters`: вычисляемые свойства там не работают.
    var amountML: Int {
        get { milliliters }
        set { milliliters = newValue }
    }
}
