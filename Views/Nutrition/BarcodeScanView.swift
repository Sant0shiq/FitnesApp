import SwiftUI
import SwiftData
import VisionKit

/// Добавление продукта по штрихкоду: камера (или ввод цифр) → свой продукт с этим штрихкодом
/// или поиск в открытой базе Open Food Facts → проверка значений → граммы.
struct BarcodeScanView: View {
    @Environment(\.modelContext) private var context

    let day: Date
    let mealType: MealType
    let onSaved: () -> Void

    var client = OpenFoodFactsClient()

    @State private var manualCode = ""
    @State private var isLooking = false
    @State private var message: String?
    @State private var portionFood: Food?
    @State private var draft: BarcodeDraft?
    /// Последний обработанный код: камера видит его много раз подряд.
    @State private var lastCode: String?

    var body: some View {
        List {
            if BarcodeScannerView.isAvailable {
                Section {
                    BarcodeScannerView { code in handle(code) }
                        .frame(height: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .listRowInsets(EdgeInsets())
                        .accessibilityLabel("Камера для штрихкода")
                } footer: {
                    Text("Наведи камеру на штрихкод упаковки.")
                }
            }

            Section {
                HStack {
                    TextField("Цифры штрихкода", text: $manualCode)
                        .keyboardType(.numberPad)
                        .accessibilityIdentifier("barcode-manual")
                    Button("Найти") { handle(manualCode, force: true) }
                        .disabled(manualCode.filter(\.isNumber).count < 8 || isLooking)
                }
            } header: {
                Text(BarcodeScannerView.isAvailable ? "Или введи вручную" : "Штрихкод")
            } footer: {
                Text("Поиск идёт по открытой базе Open Food Facts: отправляется только штрихкод. Найденный продукт сохраняется у тебя и дальше работает без интернета.")
            }

            if isLooking {
                Section {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Ищу продукт…")
                    }
                }
            }
            if let message {
                Section {
                    Text(message)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .midnightList()
        .navigationTitle("Штрихкод")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $portionFood) { food in
            FoodPortionView(food: food, day: day, mealType: mealType, onSaved: onSaved)
        }
        .navigationDestination(item: $draft) { draft in
            FoodEditorView(barcode: draft.code, product: draft.product) { food in
                self.draft = nil
                portionFood = food
            }
        }
    }

    private func handle(_ text: String, force: Bool = false) {
        guard !isLooking else { return }
        guard let code = Barcode.normalized(text) else {
            message = "Штрихкод не распознан: нужны 8 или 13 цифр с верной последней цифрой."
            return
        }
        if !force, code == lastCode { return }
        lastCode = code
        message = nil

        if let food = Barcode.localFood(code, in: context) {
            portionFood = food
            return
        }
        isLooking = true
        Task {
            defer { isLooking = false }
            do {
                let product = try await client.lookup(code)
                draft = BarcodeDraft(code: code, product: product)
            } catch OpenFoodFactsClient.LookupError.network {
                message = "Нет связи с базой продуктов. Можно ввести продукт с упаковки вручную."
                draft = BarcodeDraft(code: code, product: nil)
            } catch {
                message = "База продуктов сейчас не отвечает. Можно ввести продукт с упаковки вручную."
                draft = BarcodeDraft(code: code, product: nil)
            }
        }
    }
}

/// Найденный (или не найденный) продукт по штрихкоду — для экрана проверки.
struct BarcodeDraft: Identifiable, Hashable {
    let code: String
    let product: BarcodeProduct?
    var id: String { code }

    static func == (lhs: BarcodeDraft, rhs: BarcodeDraft) -> Bool { lhs.code == rhs.code }
    func hash(into hasher: inout Hasher) { hasher.combine(code) }
}

/// Камера VisionKit, распознающая штрихкоды EAN-8 и EAN-13 (iPhone XS и новее).
struct BarcodeScannerView: UIViewControllerRepresentable {
    let onCode: (String) -> Void

    static var isAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean8, .ean13])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        context.coordinator.onCode = onCode
        if !controller.isScanning {
            try? controller.startScanning()
        }
    }

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onCode: (String) -> Void

        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .barcode(let barcode) = item, let value = barcode.payloadStringValue {
                    onCode(value)
                    return
                }
            }
        }
    }
}
