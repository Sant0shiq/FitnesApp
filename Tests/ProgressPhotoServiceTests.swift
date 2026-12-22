import XCTest
import SwiftData
import UIKit
@testable import FitnessApp

/// Фото прогресса: уменьшение картинки, добавление, «исходное» фото, сравнение, удаление.
@MainActor
final class ProgressPhotoServiceTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    /// Картинка заданного размера в пикселях (PNG).
    private func imageData(width: CGFloat, height: CGFloat) -> Data {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        return image.pngData()!
    }

    private func pixelSize(_ data: Data) throws -> CGSize {
        let image = try XCTUnwrap(UIImage(data: data))
        return CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
    }

    private func day(_ offset: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: Date(timeIntervalSince1970: 1_773_000_000))!
    }

    // MARK: - Подготовка картинки

    func testLargeImageIsDownscaledToMaxSideKeepingProportions() throws {
        let prepared = try ProgressPhotoService.prepareImageData(imageData(width: 4000, height: 3000))
        let size = try pixelSize(prepared)

        XCTAssertEqual(size.width, ProgressPhotoService.maxPixelSide, accuracy: 1)
        XCTAssertEqual(size.height, 1500, accuracy: 1)
    }

    func testSmallImageIsNotUpscaled() throws {
        let size = try pixelSize(try ProgressPhotoService.prepareImageData(imageData(width: 600, height: 800)))
        XCTAssertEqual(size.width, 600, accuracy: 1)
        XCTAssertEqual(size.height, 800, accuracy: 1)
    }

    func testNonImageDataIsRejected() {
        XCTAssertThrowsError(try ProgressPhotoService.prepareImageData(Data("не картинка".utf8))) { error in
            XCTAssertEqual(error as? ProgressPhotoError, .notAnImage)
        }
    }

    // MARK: - Добавление и удаление

    func testAddSavesPreparedPhoto() throws {
        let context = try makeContext()

        let photo = try ProgressPhotoService.add(imageData: imageData(width: 3000, height: 4000), angle: .side, date: day(0), in: context)

        XCTAssertEqual(photo.angle, .side)
        XCTAssertEqual(photo.date, day(0))
        XCTAssertFalse(photo.isBaseline)
        XCTAssertEqual(try pixelSize(photo.imageData).height, ProgressPhotoService.maxPixelSide, accuracy: 1)
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ProgressPhoto>()), 1)
    }

    func testRejectedImageSavesNothing() throws {
        let context = try makeContext()
        XCTAssertThrowsError(try ProgressPhotoService.add(imageData: Data([1, 2, 3]), angle: .front, date: day(0), in: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ProgressPhoto>()), 0)
    }

    func testDeleteRemovesOnlyThatPhoto() throws {
        let context = try makeContext()
        let first = try ProgressPhotoService.add(imageData: imageData(width: 100, height: 100), angle: .front, date: day(0), in: context)
        try ProgressPhotoService.add(imageData: imageData(width: 100, height: 100), angle: .front, date: day(7), in: context)

        try ProgressPhotoService.delete(first, in: context)

        let left = try context.fetch(FetchDescriptor<ProgressPhoto>())
        XCTAssertEqual(left.map(\.date), [day(7)])
    }

    // MARK: - Исходное фото

    func testBaselineIsExclusivePerAngle() throws {
        let context = try makeContext()
        let data = imageData(width: 100, height: 100)
        let frontOld = try ProgressPhotoService.add(imageData: data, angle: .front, date: day(0), in: context)
        let frontNew = try ProgressPhotoService.add(imageData: data, angle: .front, date: day(7), in: context)
        let side = try ProgressPhotoService.add(imageData: data, angle: .side, date: day(0), in: context)

        try ProgressPhotoService.setBaseline(frontOld, in: context)
        try ProgressPhotoService.setBaseline(side, in: context)
        try ProgressPhotoService.setBaseline(frontNew, in: context)

        XCTAssertFalse(frontOld.isBaseline)
        XCTAssertTrue(frontNew.isBaseline)
        XCTAssertTrue(side.isBaseline)
        XCTAssertFalse(context.hasChanges)
    }

    // MARK: - Сравнение

    func testComparisonUsesBaselineOrEarliestAgainstLatest() throws {
        let context = try makeContext()
        let data = imageData(width: 100, height: 100)
        let first = try ProgressPhotoService.add(imageData: data, angle: .front, date: day(0), in: context)
        let middle = try ProgressPhotoService.add(imageData: data, angle: .front, date: day(14), in: context)
        let last = try ProgressPhotoService.add(imageData: data, angle: .front, date: day(28), in: context)
        try ProgressPhotoService.add(imageData: data, angle: .back, date: day(30), in: context)
        let all = try context.fetch(FetchDescriptor<ProgressPhoto>())

        var pair = try XCTUnwrap(ProgressPhotoService.comparison(in: all, angle: .front))
        XCTAssertEqual(pair.before.persistentModelID, first.persistentModelID)
        XCTAssertEqual(pair.after.persistentModelID, last.persistentModelID)

        try ProgressPhotoService.setBaseline(middle, in: context)
        pair = try XCTUnwrap(ProgressPhotoService.comparison(in: all, angle: .front))
        XCTAssertEqual(pair.before.persistentModelID, middle.persistentModelID)

        try ProgressPhotoService.setBaseline(last, in: context)
        pair = try XCTUnwrap(ProgressPhotoService.comparison(in: all, angle: .front))
        XCTAssertEqual(pair.before.persistentModelID, middle.persistentModelID)
        XCTAssertEqual(pair.after.persistentModelID, last.persistentModelID)

        XCTAssertNil(ProgressPhotoService.comparison(in: all, angle: .back))
        XCTAssertNil(ProgressPhotoService.comparison(in: all, angle: .side))
    }
}
