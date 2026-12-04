import Foundation
import SwiftData

/// Штрихкод упаковки (EAN-8, UPC-A, EAN-13, GTIN-14).
enum Barcode {
    /// Только цифры нужной длины с верной контрольной цифрой. Иначе nil.
    static func normalized(_ text: String) -> String? {
        let digits = text.filter { !$0.isWhitespace && $0 != "-" }
        guard [8, 12, 13, 14].contains(digits.count), digits.allSatisfy(\.isASCII), digits.allSatisfy(\.isNumber) else {
            return nil
        }
        return hasValidCheckDigit(digits) ? digits : nil
    }

    /// Контрольная цифра GTIN: веса 3 и 1 справа налево, без последней цифры.
    static func hasValidCheckDigit(_ digits: String) -> Bool {
        let numbers = digits.compactMap { $0.wholeNumberValue }
        guard numbers.count == digits.count, let check = numbers.last else { return false }
        var sum = 0
        for (index, value) in numbers.dropLast().reversed().enumerated() {
            sum += value * (index % 2 == 0 ? 3 : 1)
        }
        return (10 - sum % 10) % 10 == check
    }

    /// Свой продукт с этим штрихкодом, если его уже добавляли.
    static func localFood(_ code: String, in context: ModelContext) -> Food? {
        let value: String? = code
        var descriptor = FetchDescriptor<Food>(predicate: #Predicate { $0.barcode == value })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }
}

/// Продукт, найденный по штрихкоду. Значения — на 100 г.
struct BarcodeProduct: Equatable {
    let barcode: String
    let name: String
    let brand: String
    let nutrition: NutritionValues

    /// Название для списка продуктов: «Название (Бренд)».
    var displayName: String {
        guard !brand.isEmpty, !name.localizedCaseInsensitiveContains(brand) else { return name }
        return "\(name) (\(brand))"
    }
}

/// Разбор ответа открытой базы Open Food Facts (https://world.openfoodfacts.org, данные под ODbL).
enum OpenFoodFactsParser {
    private struct Response: Decodable {
        let status: Int?
        let product: Product?
    }

    private struct Product: Decodable {
        let product_name: String?
        let product_name_ru: String?
        let brands: String?
        let nutriments: [String: FlexibleNumber]?
    }

    /// Число в JSON бывает и числом, и строкой.
    private struct FlexibleNumber: Decodable {
        let value: Double?
        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let number = try? container.decode(Double.self) {
                value = number
            } else if let text = try? container.decode(String.self) {
                value = NumberParser.parse(text)
            } else {
                value = nil
            }
        }
    }

    /// nil — продукта нет в базе или у него нет калорийности.
    static func parse(_ data: Data, barcode: String) throws -> BarcodeProduct? {
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard response.status == 1, let product = response.product else { return nil }
        let n = product.nutriments ?? [:]
        func value(_ key: String) -> Double? {
            guard let v = n[key]?.value, v.isFinite, v >= 0 else { return nil }
            return v
        }
        // Калории: «energy-kcal_100g», иначе энергия в кДж / 4,184.
        let kcal = value("energy-kcal_100g") ?? value("energy_100g").map { $0 / 4.184 }
        guard let kcal, kcal <= 950 else { return nil }

        let name = [product.product_name_ru, product.product_name]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "Продукт \(barcode)"
        let brand = (product.brands ?? "")
            .split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        return BarcodeProduct(
            barcode: barcode,
            name: String(name.prefix(80)),
            brand: String(brand.prefix(40)),
            nutrition: NutritionValues(
                kcal: kcal,
                protein: min(value("proteins_100g") ?? 0, 100),
                fat: min(value("fat_100g") ?? 0, 100),
                carbs: min(value("carbohydrates_100g") ?? 0, 100)
            )
        )
    }
}

/// Поиск по штрихкоду в Open Food Facts. Бесплатно, без ключа; запрос уходит только по действию пользователя
/// и содержит лишь сам штрихкод.
struct OpenFoodFactsClient {
    enum LookupError: Error, Equatable {
        case invalidBarcode
        case network
        case server(Int)
    }

    var session: URLSession = OpenFoodFactsClient.makeSession()
    var baseURL = URL(string: "https://world.openfoodfacts.org/api/v2/product/")!

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.httpAdditionalHeaders = ["User-Agent": "FormaAI-iOS/1.0 (personal diary)"]
        return URLSession(configuration: configuration)
    }

    func request(for code: String) -> URLRequest {
        var components = URLComponents(url: baseURL.appendingPathComponent(code), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(
            name: "fields", value: "product_name,product_name_ru,brands,nutriments")]
        var request = URLRequest(url: components.url!)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    /// nil — в базе такого продукта нет.
    func lookup(_ text: String) async throws -> BarcodeProduct? {
        guard let code = Barcode.normalized(text) else { throw LookupError.invalidBarcode }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request(for: code))
        } catch {
            throw LookupError.network
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { return nil }
        guard (200..<300).contains(status) else { throw LookupError.server(status) }
        return try? OpenFoodFactsParser.parse(data, barcode: code)
    }
}
