import SwiftUI
import SwiftData
import PhotosUI

/// Выбор продукта: недавние, мои продукты, встроенная база, поиск, ручной ввод.
/// Открывается кнопкой «Добавить продукт».
struct FoodPickerView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Food.name) private var foods: [Food]

    let day: Date
    let mealType: MealType

    @State private var search = ""
    @State private var showNewFood = false
    @State private var editingFood: Food?
    @State private var pendingDeletion: [Food]?
    @State private var photoItem: PhotosPickerItem?
    @State private var pickedPhoto: PickedFoodPhoto?
    @State private var photoError = false

    var body: some View {
        NavigationStack {
            List {
                if search.isEmpty {
                    Section {
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label("Распознать по фото", systemImage: "camera.viewfinder")
                        }
                        .accessibilityIdentifier("food-photo")
                        NavigationLink {
                            VoiceFoodView(day: day, mealType: mealType, onSaved: close)
                        } label: {
                            Label("Голосом", systemImage: "mic.fill")
                        }
                        .accessibilityIdentifier("food-voice")
                        NavigationLink {
                            BarcodeScanView(day: day, mealType: mealType, onSaved: close)
                        } label: {
                            Label("Сканировать штрихкод", systemImage: "barcode.viewfinder")
                        }
                        .accessibilityIdentifier("food-barcode")
                        NavigationLink {
                            RecipesView(day: day, mealType: mealType, onSaved: close)
                        } label: {
                            Label("Рецепты", systemImage: "book.closed")
                        }
                        .accessibilityIdentifier("food-recipes")
                        NavigationLink {
                            MyMenuView(day: day, mealType: mealType, onSaved: close)
                        } label: {
                            Label("Моё меню", systemImage: "fork.knife")
                        }
                        NavigationLink {
                            MealEntryFormView(day: day, mealType: mealType, onSaved: close)
                        } label: {
                            Label("Ввести вручную", systemImage: "square.and.pencil")
                        }
                        Button {
                            showNewFood = true
                        } label: {
                            Label("Создать свой продукт", systemImage: "plus.square.on.square")
                        }
                    } footer: {
                        Text("Выбери продукт — останется ввести только граммы.")
                    }

                    if !recentFoods.isEmpty {
                        Section("Недавние") {
                            rows(recentFoods)
                        }
                    }
                    if !customFoods.isEmpty {
                        Section("Мои продукты") {
                            rows(customFoods)
                        }
                    }
                    Section("База продуктов") {
                        rows(builtInFoods)
                    }
                } else {
                    Section {
                        rows(searchResults)
                        NavigationLink {
                            MealEntryFormView(day: day, mealType: mealType, name: search, onSaved: close)
                        } label: {
                            Label("Ввести «\(search)» вручную", systemImage: "square.and.pencil")
                        }
                    } header: {
                        if searchResults.isEmpty {
                            Text("Ничего не найдено")
                        }
                    }
                }
            }
            .midnightList()
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Найти продукт")
            .navigationTitle("Добавить продукт")
            .navigationBarTitleDisplayMode(.inline)
            .confirmDeletion(
                $pendingDeletion,
                title: "Удалить продукт?",
                message: "Продукт исчезнет из списка. Записи в дневнике с этим продуктом останутся."
            ) { items in
                for food in items {
                    delete(food)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
            }
            .navigationDestination(item: $pickedPhoto) { photo in
                FoodPhotoView(imageData: photo.data, day: day, mealType: mealType, onSaved: close)
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    let data = try? await item.loadTransferable(type: Data.self)
                    photoItem = nil
                    if let data {
                        pickedPhoto = PickedFoodPhoto(data: data)
                    } else {
                        photoError = true
                    }
                }
            }
            .alert("Не удалось загрузить фото из галереи.", isPresented: $photoError) {
                Button("OK", role: .cancel) {}
            }
            .navigationDestination(for: Food.self) { food in
                FoodPortionView(food: food, day: day, mealType: mealType, onSaved: close)
            }
            .sheet(isPresented: $showNewFood) {
                NavigationStack {
                    FoodEditorView(food: nil)
                }
            }
            .sheet(item: $editingFood) { food in
                NavigationStack {
                    FoodEditorView(food: food)
                }
            }
        }
    }

    // MARK: - Списки

    private var recentFoods: [Food] {
        let used = foods.filter { $0.lastUsedAt != nil }
        let sorted = used.sorted { ($0.lastUsedAt ?? .distantPast) > ($1.lastUsedAt ?? .distantPast) }
        return Array(sorted.prefix(6))
    }

    private var customFoods: [Food] {
        foods.filter { $0.isCustom }
    }

    private var builtInFoods: [Food] {
        foods.filter { !$0.isCustom }
    }

    private var searchResults: [Food] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return foods }
        return foods.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    private func rows(_ items: [Food]) -> some View {
        ForEach(items) { food in
            NavigationLink(value: food) {
                FoodRow(food: food)
            }
            .swipeActions(edge: .trailing) {
                if food.isCustom {
                    Button(role: .destructive) {
                        pendingDeletion = [food]
                    } label: {
                        Label("Удалить", systemImage: "trash")
                    }
                }
                Button {
                    editingFood = food
                } label: {
                    Label("Изменить", systemImage: "pencil")
                }
                .tint(.blue)
            }
        }
    }

    // MARK: - Действия

    /// Закрыть окно добавления целиком (после сохранения записи).
    private func close() {
        dismiss()
    }

    private func delete(_ food: Food) {
        guard food.isCustom, !food.isDeleted else { return }
        DataStore.perform(context, action: "delete custom food", failure: "Продукт не удалён.") {
            context.delete(food)
        }
    }
}

#Preview {
    FoodPickerView(day: .now, mealType: .lunch)
        .modelContainer(for: AppSchema.models, inMemory: true)
}

/// Фото еды, выбранное в галерее, для экрана «Еда по фото».
private struct PickedFoodPhoto: Identifiable, Hashable {
    let id = UUID()
    let data: Data
}
