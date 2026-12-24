import Foundation

/// Зона ограничения. Хранится строкой в `TrainingLimitation.areaRaw`.
enum LimitationArea: String, CaseIterable, Identifiable {
    case back, knee, shoulder, neck, wrist, hip, ankle, other
    var id: String { rawValue }

    var title: String {
        switch self {
        case .back: return "Спина, поясница"
        case .knee: return "Колени"
        case .shoulder: return "Плечи"
        case .neck: return "Шея"
        case .wrist: return "Запястья, локти"
        case .hip: return "Тазобедренные"
        case .ankle: return "Голеностоп"
        case .other: return "Другое"
        }
    }

    /// Группы мышц упражнений, где эта зона обычно нагружается.
    var muscleGroups: Set<String> {
        switch self {
        case .back: return ["Спина", "Ноги"]
        case .knee, .hip, .ankle: return ["Ноги"]
        case .shoulder: return ["Плечи", "Грудь"]
        case .neck: return ["Плечи", "Спина"]
        case .wrist: return ["Руки", "Грудь"]
        case .other: return []
        }
    }
}

/// Напоминания об ограничениях в тренировке. Ничего не запрещает и не диагностирует:
/// показывает собственные заметки пользователя рядом с упражнениями, которые могут их задеть.
enum TrainingLimits {
    static let safetyNote = "Если боль новая, сильная или усиливается — остановись и не делай через боль. При онемении, слабости или головокружении обратись к врачу."

    static func area(of limitation: TrainingLimitation) -> LimitationArea {
        LimitationArea(rawValue: limitation.areaRaw) ?? .other
    }

    /// Активные ограничения, которые касаются упражнения этой группы мышц.
    static func matching(_ limitations: [TrainingLimitation], muscleGroup: String) -> [TrainingLimitation] {
        limitations.filter { $0.isActive && area(of: $0).muscleGroups.contains(muscleGroup) }
    }

    /// «Поясница: без становой».
    static func line(_ limitation: TrainingLimitation) -> String {
        let title = limitation.title.isEmpty ? area(of: limitation).title : limitation.title
        let note = limitation.avoidNote.trimmingCharacters(in: .whitespacesAndNewlines)
        return note.isEmpty ? title : "\(title): \(note)"
    }
}
