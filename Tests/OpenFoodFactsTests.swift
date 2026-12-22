import XCTest
import SwiftData
@testable import FitnessApp

/// Штрихкод: проверка цифр, разбор ответа Open Food Facts, запрос и сохранение продукта со штрихкодом.
@MainActor
final class OpenFoodFactsTests: XCTestCase {
    override func tearDown() {
        StubURLProtocol.handler = nil
        super.tearDown()
    }

    private func client() -> OpenFoodFactsClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return OpenFoodFactsClient(session: URLSession(configuration: configuration))
    }

    func testBarcodeValidation() {
        XCTAssertEqual(Barcode.normalized("4006381333931"), "4006381333931")
        XCTAssertEqual(Barcode.normalized(" 4006381 333931 "), "4006381333931")
        XCTAssertEqual(Barcode.normalized("96385074"), "96385074")
        XCTAssertEqual(Barcode.normalized("036000291452"), "036000291452")
        XCTAssertNil(Barcode.normalized("4006381333932"), "неверная контрольная цифра")
        XCTAssertNil(Barcode.normalized("12345"))
        XCTAssertNil(Barcode.normalized("40063813339a1"))
        XCTAssertNil(Barcode.normalized("٤٠٠٦٣٨١٣٣٣٩٣١"), "только ASCII-цифры")
    }

    func testParsesKcalNameAndBrand() throws {
        let json = """
        {"status":1,"product":{"product_name":"Greek yogurt","product_name_ru":"Греческий йогурт 2%","brands":"Молочная, Другая",
        "nutriments":{"energy-kcal_100g":66,"proteins_100g":"8,5","fat_100g":2,"carbohydrates_100g":3.6}}}
        """
        let product = try XCTUnwrap(OpenFoodFactsParser.parse(Data(json.utf8), barcode: "4006381333931"))
        XCTAssertEqual(product.name, "Греческий йогурт 2%")
        XCTAssertEqual(product.brand, "Молочная")
        XCTAssertEqual(product.displayName, "Греческий йогурт 2% (Молочная)")
        XCTAssertEqual(product.nutrition, NutritionValues(kcal: 66, protein: 8.5, fat: 2, carbs: 3.6))
    }

    func testFallsBackToKilojoulesAndRejectsMissingEnergy() throws {
        let kj = #"{"status":1,"product":{"product_name":"Хлеб","nutriments":{"energy_100g":1046}}}"#
        let product = try XCTUnwrap(OpenFoodFactsParser.parse(Data(kj.utf8), barcode: "96385074"))
        XCTAssertEqual(product.nutrition.kcal, 250, accuracy: 0.1)
        XCTAssertEqual(product.nutrition.protein, 0)

        let noEnergy = #"{"status":1,"product":{"product_name":"Вода","nutriments":{}}}"#
        XCTAssertNil(try OpenFoodFactsParser.parse(Data(noEnergy.utf8), barcode: "96385074"))
        let notFound = #"{"status":0,"status_verbose":"product not found"}"#
        XCTAssertNil(try OpenFoodFactsParser.parse(Data(notFound.utf8), barcode: "96385074"))
        let noName = #"{"status":1,"product":{"nutriments":{"energy-kcal_100g":100}}}"#
        XCTAssertEqual(try OpenFoodFactsParser.parse(Data(noName.utf8), barcode: "96385074")?.name, "Продукт 96385074")
    }

    func testLookupSendsOnlyBarcodeAndHandlesStatuses() async throws {
        var requested: URL?
        StubURLProtocol.handler = { request in
            requested = request.url
            return (200, Data(#"{"status":1,"product":{"product_name":"Сыр","nutriments":{"energy-kcal_100g":350,"proteins_100g":25}}}"#.utf8))
        }
        let product = try await client().lookup("4006381333931")
        XCTAssertEqual(product?.name, "Сыр")
        XCTAssertEqual(requested?.host, "world.openfoodfacts.org")
        XCTAssertEqual(requested?.path, "/api/v2/product/4006381333931")

        StubURLProtocol.handler = { _ in (404, Data(#"{"status":0}"#.utf8)) }
        let missing = try await client().lookup("4006381333931")
        XCTAssertNil(missing)

        StubURLProtocol.handler = { _ in (503, Data()) }
        do {
            _ = try await client().lookup("4006381333931")
            XCTFail("ожидалась ошибка сервера")
        } catch {
            XCTAssertEqual(error as? OpenFoodFactsClient.LookupError, .server(503))
        }

        do {
            _ = try await client().lookup("123")
            XCTFail("ожидалась ошибка штрихкода")
        } catch {
            XCTAssertEqual(error as? OpenFoodFactsClient.LookupError, .invalidBarcode)
        }
    }

    func testSavedProductKeepsBarcodeAndIsFoundLocally() throws {
        let context = ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
        let product = BarcodeProduct(barcode: "4006381333931", name: "Сыр", brand: "",
                                     nutrition: NutritionValues(kcal: 350, protein: 25, fat: 27, carbs: 0))
        let viewModel = FoodEditorViewModel(barcode: "4006381333931", product: product)
        XCTAssertEqual(viewModel.name, "Сыр")
        XCTAssertTrue(viewModel.save(in: context))
        let saved = try XCTUnwrap(viewModel.savedFood)
        XCTAssertEqual(saved.barcode, "4006381333931")
        XCTAssertTrue(saved.isCustom)
        XCTAssertEqual(Barcode.localFood("4006381333931", in: context)?.name, "Сыр")
        XCTAssertNil(Barcode.localFood("96385074", in: context))
    }
}
