import SwiftUI
import SwiftData

/// Добавление выбранного продукта: вводишь граммы — КБЖУ считается сразу.
struct FoodPortionView: View {
    @Environment(\.modelContext) private var context
    @State private var viewModel: FoodPortionViewModel
    @FocusState private var gramsFocused: Bool

    private let onSaved: () -> Void

    init(food: Food, day: Date, mealType: MealType, onSaved: @escaping () -> Void) {
        _viewModel = State(initialValue: FoodPortionViewModel(food: food, day: day, mealType: mealType))
        self.onSaved = onSaved
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 14) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        TextField("0", text: $viewModel.gramsText)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 52, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.center)
                            .focused($gramsFocused)
                            .frame(maxWidth: 200)
                        Text("г")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)

                    if let hint = viewModel.piecesHint {
                        Text(hint)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(viewModel.quickAmounts) { amount in
                                Button(amount.title) {
                                    viewModel.apply(amount)
                                }
                                .buttonStyle(.bordered)
                                .font(.subheadline.weight(.semibold))
                            }
                        }
                    }
                }
                .padding(.vertical, 8)
            } header: {
                Text(viewModel.food.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .textCase(nil)
            } footer: {
                if viewModel.showsError {
                    Text("Введи количество от 1 до \(Int(FoodPortionViewModel.maxGrams)) г")
                        .foregroundStyle(.red)
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("На 100 г: \(Fmt.int(viewModel.food.kcalPer100g)) ккал · \(Fmt.macros(viewModel.food.per100g))")
                        if let note = viewModel.approximationNote {
                            Text(note)
                        }
                    }
                }
            }

            if let hand = viewModel.handAmount {
                Section {
                    HStack(spacing: 8) {
                        ForEach(viewModel.handAmounts) { amount in
                            Button(amount.title) {
                                viewModel.apply(amount)
                            }
                            .buttonStyle(.bordered)
                            .font(.subheadline.weight(.semibold))
                        }
                    }
                } header: {
                    Text("Нет весов? По руке")
                } footer: {
                    Text("\(hand.portion.explanation) Это примерно, вес можно поправить.")
                }
            }

            Section("Получится") {
                NutritionValuesGrid(values: viewModel.nutrition)
                    .padding(.vertical, 4)
            }

            Section("Приём пищи") {
                Picker("Приём пищи", selection: $viewModel.mealType) {
                    ForEach(MealType.allCases) { type in
                        Text(type.title).tag(type)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section {
                Button {
                    save()
                } label: {
                    Text("Добавить в \(viewModel.mealType.title.lowercased())")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
                .foregroundStyle(Theme.onAccent)
                .controlSize(.large)
                .disabled(!viewModel.canSave)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        }
        .midnightList()
        .navigationTitle("Сколько грамм?")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Добавить") { save() }
                    .fontWeight(.semibold)
                    .disabled(!viewModel.canSave)
            }
        }
        .onAppear {
            gramsFocused = true
        }
    }

    private func save() {
        if viewModel.save(in: context) {
            onSaved()
        }
    }
}
