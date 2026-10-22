import SwiftUI

/// Экран, если базу данных не удалось открыть. Данные не удаляются и не сбрасываются.
struct DatabaseErrorView: View {
    let error: Error

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.padding) {
                    Label("Не удалось открыть данные", systemImage: "externaldrive.badge.exclamationmark")
                        .font(.title2.bold())
                    Text("Ваши записи не удалены: приложение не меняет и не пересоздаёт файл базы. Не удаляйте приложение — это сотрёт данные.")
                    Text("Закройте приложение и откройте снова. Если ошибка повторится, можно восстановить данные из резервной копии или отправить текст ниже разработчику.")
                        .foregroundStyle(.secondary)
                    NavigationLink {
                        BackupsView()
                    } label: {
                        Label("Восстановить из резервной копии", systemImage: "clock.arrow.circlepath")
                    }
                    Text(String(describing: error))
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                        .padding(Theme.padding)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cornerRadius))
                    ShareLink(item: String(describing: error)) {
                        Label("Поделиться текстом ошибки", systemImage: "square.and.arrow.up")
                    }
                }
                .padding(Theme.padding)
            }
            .navigationTitle("Ошибка базы")
        }
    }
}

#Preview {
    DatabaseErrorView(error: CocoaError(.fileReadCorruptFile))
        .preferredColorScheme(.dark)
}
