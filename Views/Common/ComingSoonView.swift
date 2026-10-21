import SwiftUI

/// Экран для разделов, которые появятся на следующих этапах разработки.
/// Модели данных для них уже созданы, поэтому позже ничего не придётся переделывать.
struct ComingSoonView: View {
    let title: String
    let systemImage: String
    let stage: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text("Этот раздел появится \(stage).")
        }
        .navigationTitle(title)
    }
}

#Preview {
    NavigationStack {
        ComingSoonView(title: "Питание", systemImage: "fork.knife", stage: "на следующем этапе")
    }
}
