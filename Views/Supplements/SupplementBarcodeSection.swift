import SwiftUI
import SwiftData

/// Секция формы добавки: «Сканировать штрихкод» → название и состав с упаковки.
/// Подставляет значения в форму; в базу ничего не пишет до «Сохранить».
struct SupplementBarcodeSection: View {
    @Binding var name: String
    @Binding var note: String
    let dose: String
    let unit: String
    /// Найденная банка: при сохранении формы её можно добавить в «Мои продукты».
    @Binding var found: SupplementBarcode.Result?
    @Binding var saveAsFood: Bool

    @State private var scanning = false

    var body: some View {
        Section {
            Button {
                scanning = true
            } label: {
                Label(found == nil ? "Сканировать штрихкод" : "Сканировать другую банку", systemImage: "barcode.viewfinder")
            }
            .accessibilityIdentifier("supplement-barcode")
            if let found {
                VStack(alignment: .leading, spacing: 2) {
                    Text(found.name).font(.subheadline.weight(.semibold))
                    Text(SupplementBarcode.compositionNote(found.per100g, dose: dose, unit: unit))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !found.isLocal {
                    Toggle("Сохранить в «Мои продукты»", isOn: $saveAsFood)
                }
            }
        } header: {
            Text("Упаковка")
        } footer: {
            Text(found == nil
                 ? "Для протеина, гейнера и других банок: название и белок на порцию подставятся с упаковки. Отправляется только штрихкод."
                 : "Состав считается на стандартную дозу в граммах. В «Моих продуктах» порцию можно записать в питание, и повторный скан сработает без интернета.")
        }
        .sheet(isPresented: $scanning) {
            NavigationStack {
                SupplementBarcodeScanView { result in
                    found = result
                    name = result.name
                    note = SupplementBarcode.noteReplacingComposition(
                        note, with: SupplementBarcode.compositionNote(result.per100g, dose: dose, unit: unit))
                    scanning = false
                }
            }
        }
    }
}

/// Камера или ввод цифр → поиск банки в своих продуктах и Open Food Facts.
struct SupplementBarcodeScanView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let onFound: (SupplementBarcode.Result) -> Void
    var client = OpenFoodFactsClient()

    @State private var manualCode = ""
    @State private var isLooking = false
    @State private var message: String?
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
                    Text("Наведи камеру на штрихкод банки.")
                }
            }
            Section {
                HStack {
                    TextField("Цифры штрихкода", text: $manualCode)
                        .keyboardType(.numberPad)
                    Button("Найти") { handle(manualCode, force: true) }
                        .disabled(manualCode.filter(\.isNumber).count < 8 || isLooking)
                }
            } header: {
                Text(BarcodeScannerView.isAvailable ? "Или введи вручную" : "Штрихкод")
            } footer: {
                Text("Поиск по открытой базе Open Food Facts: отправляется только штрихкод.")
            }
            if isLooking {
                Section {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Ищу банку…")
                    }
                }
            }
            if let message {
                Section { Text(message).foregroundStyle(.secondary) }
            }
        }
        .midnightList()
        .navigationTitle("Штрихкод")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Отмена") { dismiss() }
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
        if let local = SupplementBarcode.local(code, in: context) {
            onFound(local)
            return
        }
        isLooking = true
        Task {
            defer { isLooking = false }
            do {
                if let product = try await client.lookup(code) {
                    onFound(SupplementBarcode.result(from: product))
                } else {
                    message = "Этой банки нет в открытой базе. Впиши название и состав с упаковки вручную."
                }
            } catch {
                message = "База продуктов сейчас не отвечает. Впиши название и состав вручную."
            }
        }
    }
}
