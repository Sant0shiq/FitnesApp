import Foundation
import SwiftData

/// Ракурс фото прогресса.
enum PhotoAngle: String, CaseIterable, Identifiable {
    case front
    case side
    case back

    var id: String { rawValue }

    var title: String {
        switch self {
        case .front: return "Спереди"
        case .side: return "Сбоку"
        case .back: return "Сзади"
        }
    }
}

/// Фото прогресса. Сама картинка хранится вне основной базы (externalStorage),
/// чтобы база оставалась быстрой.
@Model
final class ProgressPhoto {
    var date: Date = Date.now
    var angleRaw: String = "front"
    var isBaseline: Bool = false
    @Attribute(.externalStorage) var imageData: Data = Data()

    init(date: Date = .now, angle: PhotoAngle, imageData: Data, isBaseline: Bool = false) {
        self.date = date
        self.angleRaw = angle.rawValue
        self.imageData = imageData
        self.isBaseline = isBaseline
    }

    var angle: PhotoAngle {
        get { PhotoAngle(rawValue: angleRaw) ?? .front }
        set { angleRaw = newValue.rawValue }
    }
}
