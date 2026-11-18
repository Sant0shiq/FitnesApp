import SwiftUI
import SwiftData

/// Еда по фото: iPhone предлагает варианты из базы, пользователь выбирает,
/// дальше обычный экран порции считает калории. Фото не сохраняется.
/// Открывается внутри NavigationStack выбора продукта: выбранный продукт уходит в его
/// `navigationDestination(for: Food.self)`.
struct FoodPhotoView: View {
    @Query(sort: \Food.name) private var foods: [Food]

    let imageData: Data

    @State private var preview: UIImage?
    @State private var candidates: [Food] = []
    @State private var isRecognizing = true
    @State private var failed = false
    @State private var search = ""

    var body: some View {
        List {
            Section {
                if let preview {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 220)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                }
            }

            Section {
                if isRecognizing {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Смотрю, что на фото…")
                            .foregroundStyle(.secondary)
                    }
                } else if candidates.isEmpty {
                    Text(failed
                         ? "Не удалось распознать фото. Найдите блюдо в поиске ниже."
                         : "Не узнал блюдо. Найдите его в поиске ниже.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(candidates) { food in
                        NavigationLink(value: food) {
                            FoodPhotoRow(food: food)
                        }
                    }
                }
            } header: {
                Text("Похоже на")
            } footer: {
                Text("Распознавание приблизительное и работает прямо на iPhone: фото никуда не отправляется и не сохраняется. Выберите вариант — дальше укажете порцию.")
            }

            Section("Нет нужного? Найти в базе") {
                TextField("Например, сникерс", text: $search)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                ForEach(searchResults) { food in
                    NavigationLink(value: food) {
                        FoodPhotoRow(food: food)
                    }
                }
            }
        }
        .navigationTitle("Еда по фото")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await recognize()
        }
    }

    private var searchResults: [Food] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return [] }
        return Array(foods.filter { $0.name.localizedCaseInsensitiveContains(query) }.prefix(20))
    }

    private func recognize() async {
        guard isRecognizing else { return }
        preview = ProgressPhotoService.thumbnail(from: imageData, side: 600)
        do {
            let labels = try await FoodPhotoRecognizer.labels(for: imageData)
            candidates = FoodPhotoRecognizer.candidates(for: labels, in: foods)
        } catch {
            failed = true
        }
        isRecognizing = false
    }
}

private struct FoodPhotoRow: View {
    let food: Food

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(food.name)
                .foregroundStyle(.primary)
            Text("\(Fmt.int(food.kcalPer100g)) ккал на 100 г")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
