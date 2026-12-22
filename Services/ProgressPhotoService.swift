import Foundation
import SwiftData
import UIKit

/// Почему фото не сохранено. Текст показывается пользователю.
enum ProgressPhotoError: LocalizedError, Equatable {
    case notAnImage

    var errorDescription: String? {
        switch self {
        case .notAnImage:
            return "Не удалось прочитать картинку. Попробуйте выбрать другое фото."
        }
    }
}

/// Фото прогресса: подготовка картинки, добавление, «исходное» фото, удаление.
/// Схема данных не меняется: модель `ProgressPhoto` уже есть, картинка хранится вне базы
/// (externalStorage) и попадает в резервные копии вместе с ней.
/// Фото остаются только на iPhone и в копиях пользователя — никуда не отправляются.
enum ProgressPhotoService {
    /// Длинная сторона сохранённого фото, точки. Достаточно для сравнения, но не раздувает копии.
    static let maxPixelSide: CGFloat = 2000
    static let jpegQuality: CGFloat = 0.8

    /// Уменьшает фото до `maxPixelSide` по длинной стороне и сохраняет в JPEG.
    /// Ориентация с камеры учитывается: результат всегда «стоит» правильно.
    static func prepareImageData(_ data: Data, maxPixelSide: CGFloat = ProgressPhotoService.maxPixelSide) throws -> Data {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else {
            throw ProgressPhotoError.notAnImage
        }
        let longest = max(image.size.width, image.size.height)
        let scale = min(1, maxPixelSide / longest)
        let target = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        guard let jpeg = rendered.jpegData(compressionQuality: jpegQuality) else {
            throw ProgressPhotoError.notAnImage
        }
        return jpeg
    }

    /// Добавляет фото. Картинка заранее уменьшается (`prepareImageData`).
    @discardableResult
    static func add(
        imageData: Data,
        angle: PhotoAngle,
        date: Date,
        in context: ModelContext
    ) throws -> ProgressPhoto {
        let prepared = try prepareImageData(imageData)
        return try DataStore.commit(context, action: "add progress photo") {
            let photo = ProgressPhoto(date: date, angle: angle, imageData: prepared)
            context.insert(photo)
            return photo
        }
    }

    /// Делает фото «исходным» для его ракурса: с ним сравниваются следующие.
    /// У других фото этого ракурса отметка снимается; у других ракурсов не меняется.
    static func setBaseline(_ photo: ProgressPhoto, in context: ModelContext) throws {
        let angleRaw = photo.angleRaw
        let descriptor = FetchDescriptor<ProgressPhoto>(
            predicate: #Predicate<ProgressPhoto> { $0.angleRaw == angleRaw && $0.isBaseline == true }
        )
        try DataStore.commit(context, action: "set baseline photo") {
            for other in try context.fetch(descriptor) where other.persistentModelID != photo.persistentModelID {
                other.isBaseline = false
            }
            photo.isBaseline = true
        }
    }

    /// Удаляет фото (вызывать после подтверждения пользователя).
    static func delete(_ photo: ProgressPhoto, in context: ModelContext) throws {
        try DataStore.commit(context, action: "delete progress photo") {
            context.delete(photo)
        }
    }

    /// Пара для сравнения ракурса: исходное (или самое раннее) и самое новое фото.
    /// nil, если фото этого ракурса меньше двух.
    static func comparison(in photos: [ProgressPhoto], angle: PhotoAngle) -> (before: ProgressPhoto, after: ProgressPhoto)? {
        let sameAngle = photos.filter { $0.angle == angle }.sorted { $0.date < $1.date }
        guard sameAngle.count >= 2, let latest = sameAngle.last else { return nil }
        let before = sameAngle.first { $0.isBaseline } ?? sameAngle[0]
        guard before.persistentModelID != latest.persistentModelID else {
            // Исходное — самое новое: сравниваем с предыдущим.
            return (sameAngle[sameAngle.count - 2], latest)
        }
        return (before, latest)
    }

    /// Уменьшенная копия для сетки: не держит в памяти полноразмерные картинки.
    static func thumbnail(from data: Data, side: CGFloat) -> UIImage? {
        guard let image = UIImage(data: data) else { return nil }
        return image.preparingThumbnail(of: CGSize(width: side, height: side * image.size.height / max(image.size.width, 1)))
    }
}
