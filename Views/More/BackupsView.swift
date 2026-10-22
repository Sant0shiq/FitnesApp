import SwiftUI

/// «Резервные копии»: какие копии есть на iPhone и восстановление данных из выбранной.
/// Открытую базу подменить нельзя, поэтому восстановление выполняется при следующем запуске.
struct BackupsView: View {
    @State private var model = BackupsViewModel()
    @State private var pending: BackupsViewModel.Item?

    var body: some View {
        List {
            if let result = AppDatabase.lastRestore {
                Section {
                    if result.succeeded {
                        Label("Данные восстановлены из копии.", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Label("Восстановить не удалось: копия не открылась. Данные остались прежними.",
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
            }

            if model.requested != nil {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(requestedTitle)
                            .font(.headline)
                        Text("Закройте приложение (смахните его вверх в переключателе приложений) и откройте снова.")
                            .foregroundStyle(.secondary)
                    }
                    Button("Не восстанавливать", role: .destructive) {
                        model.cancelRequest()
                    }
                }
            }

            Section {
                if model.backups.isEmpty {
                    Text("Копий пока нет. Первая появится при следующем запуске приложения.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.backups) { item in
                        row(item, badge: item.isVerified ? "Проверена" : "Не проверена")
                    }
                }
            } header: {
                Text("Копии на этом iPhone")
            } footer: {
                Text("Копия делается автоматически при запуске, не чаще раза в сутки. «Проверена» — после этой копии данные открылись без ошибок. Копии хранятся только на этом iPhone: удаление приложения стирает и их.")
            }

            if !model.replaced.isEmpty {
                Section {
                    ForEach(model.replaced) { item in
                        row(item, badge: "До восстановления")
                    }
                } header: {
                    Text("Данные до восстановления")
                } footer: {
                    Text("Так выглядели данные перед прошлыми восстановлениями. Из них тоже можно восстановиться, чтобы вернуть всё как было.")
                }
            }

            if let message = model.errorMessage {
                Section {
                    Text(message).foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Резервные копии")
        .onAppear { model.load() }
        .confirmationDialog(
            "Восстановить данные?",
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            titleVisibility: .visible,
            presenting: pending
        ) { item in
            Button("Восстановить на \(dateText(item.date))") {
                model.requestRestore(from: item)
                pending = nil
            }
            Button("Отмена", role: .cancel) {
                pending = nil
            }
        } message: { item in
            Text("Записи, сделанные после \(dateText(item.date)), пропадут из приложения. Текущие данные не удаляются: они сохранятся в разделе «Данные до восстановления». Восстановление начнётся при следующем запуске.")
        }
    }

    private var requestedTitle: String {
        if let date = model.requestedDate {
            return "Восстановление на \(dateText(date)) при следующем запуске"
        }
        return "Восстановление при следующем запуске"
    }

    private func row(_ item: BackupsViewModel.Item, badge: String) -> some View {
        Button {
            pending = item
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(dateText(item.date))
                        .foregroundStyle(.primary)
                    Text("\(badge) · \(item.size.formatted(.byteCount(style: .file)))")
                        .font(.footnote)
                        .foregroundStyle(item.isVerified ? Color.green : Color.secondary)
                }
                Spacer()
                if model.requested?.lastPathComponent == item.url.lastPathComponent {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .disabled(model.requested != nil)
    }

    private func dateText(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }
}

#Preview {
    NavigationStack {
        BackupsView()
    }
    .preferredColorScheme(.dark)
}
