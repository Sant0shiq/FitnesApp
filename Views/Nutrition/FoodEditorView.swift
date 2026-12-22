import SwiftUI
import SwiftData

/// Создание своего продукта или правка продукта из базы (значения на 100 г).
struct FoodEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: FoodEditorViewModel
    @State private var confirmDelete = false
    /// Вызывается после сохранения нового продукта (сканер переходит к вводу граммов).
    private var onSaved: ((Food) -> Void)?
    /// Откуда значения: true — нашлись в Open Food Facts.
    private var fromOpenFoodFacts = false

    /// food = nil — новый продукт.
    init(food: Food?) {
        _viewModel = State(initialValue: FoodEditorViewModel(food: food))
    }

    /// Новый продукт по штрихкоду; product = nil — в базе не нашёлся, значения вводятся с упаковки.
    init(barcode: String, product: BarcodeProduct?, onSaved: @escaping (Food) -> Void) {
        _viewModel = State(initialValue: FoodEditorViewModel(barcode: barcode, product: product))
        self.onSaved = onSaved
        self.fromOpenFoodFacts = product != nil
    }

    var body: some View {
        Form {
            if let barcode = viewModel.barcode, !viewModel.isEditing {
                Section {
                    LabeledContent("Штрихкод", value: barcode)
                } footer: {
                    Text(fromOpenFoodFacts
                         ? "Значения из открытой базы Open Food Facts. Сверь с упаковкой перед сохранением."
                         : "В открытой базе продукта нет. Перепиши значения на 100 г с упаковки — в следующий раз он найдётся сразу.")
                }
            }
            Section {
                TextField("Название", text: $viewModel.name)
                    .textInputAutocapitalization(.sentences)
                    .disabled(!viewModel.canRename)
            } footer: {
                if !viewModel.canRename {
                    Text("Название встроенного продукта не меняется. Значения можно поправить.")
                }
            }

            Section {
                numberField("Калории", unit: "ккал", text: $viewModel.kcalText)
                numberField("Белки", unit: "г", text: $viewModel.proteinText)
                numberField("Жиры", unit: "г", text: $viewModel.fatText)
                numberField("Углеводы", unit: "г", text: $viewModel.carbsText)
            } header: {
                Text("На 100 г продукта")
            } footer: {
                if let hint = viewModel.kcalCheckHint {
                    Text(hint).foregroundStyle(.orange)
                } else if let hint = viewModel.missingHint {
                    Text(hint)
                }
            }

            Section {
                numberField("Вес 1 штуки", unit: "г", text: $viewModel.pieceText)
            } footer: {
                Text("Необязательно. Для штучных продуктов (яйцо, батончик) — появятся кнопки «1 шт», «2 шт».")
            }

            if viewModel.canDelete {
                Section {
                    Button("Удалить продукт", role: .destructive) {
                        confirmDelete = true
                    }
                } footer: {
                    Text("Записи в дневнике с этим продуктом останутся.")
                }
            }
        }
        .midnightList()
        .navigationTitle(viewModel.isEditing ? "Изменить продукт" : "Новый продукт")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Отмена") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Сохранить") {
                    if viewModel.save(in: context) {
                        if let onSaved, let food = viewModel.savedFood {
                            onSaved(food)
                        } else {
                            dismiss()
                        }
                    }
                }
                .fontWeight(.semibold)
                .disabled(!viewModel.canSave)
            }
        }
        .confirmationDialog("Удалить продукт?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                if viewModel.delete(in: context) {
                    dismiss()
                }
            }
        }
    }

    private func numberField(_ title: String, unit: String, text: Binding<String>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 100)
            Text(unit)
                .foregroundStyle(.secondary)
                .frame(width: 36, alignment: .leading)
        }
    }
}

#Preview {
    NavigationStack {
        FoodEditorView(food: nil)
    }
    .modelContainer(for: AppSchema.models, inMemory: true)
}
