import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// «Резервные копии»: какие копии есть на iPhone и восстановление данных из выбранной.
/// Открытую базу подменить нельзя, поэтому восстановление выполняется при следующем запуске.
struct BackupsView: View {
    @Environment(\.modelContext) private var context
    @State private var model = BackupsViewModel()
    @State private var saveError: String?
    @State private var showImporter = false
    @State private var pending: BackupsViewModel.Item?

    var body: some View {
        List {
            if let result = AppDatabase.lastRestore {
                Section {
                    restoreResult(result.outcome)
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

            exportSection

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
                Text("Копия делается автоматически при запуске, не чаще раза в сутки. «Проверена» — сама копия открылась и все записи в ней прочитались. Копии хранятся только на этом iPhone: удаление приложения стирает и их.")
            }

            if !model.imported.isEmpty {
                Section {
                    ForEach(model.imported) { item in
                        row(item, badge: item.isVerified ? "Из файла · проверена" : "Из файла")
                    }
                } header: {
                    Text("Загруженные из «Файлов»")
                } footer: {
                    Text("Дата — когда копия была сделана.")
                }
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
        .midnightList()
        .navigationTitle("Резервные копии")
        .onAppear { model.load() }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.data]) { result in
            if case .success(let file) = result {
                Task { await model.importBackup(from: file) }
            }
        }
        // Загруженная копия сразу предлагается к восстановлению — тем же подтверждением, что и любая копия.
        .onChange(of: model.justImported) { _, item in
            if let item {
                pending = item
                model.justImported = nil
            }
        }
        .sheet(
            isPresented: Binding(get: { model.exportedFile != nil }, set: { if !$0 { model.finishExport() } })
        ) {
            if let file = model.exportedFile {
                ExportToFilesPicker(file: file) { model.finishExport() }
                    .ignoresSafeArea()
            }
        }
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

    private var exportSection: some View {
        Section {
            Button {
                exportCurrentData()
            } label: {
                HStack {
                    Label("Сохранить копию в «Файлы»", systemImage: "square.and.arrow.down")
                    Spacer()
                    if model.isExporting {
                        ProgressView()
                    }
                }
            }
            .disabled(model.isExporting)
            if let message = saveError ?? model.exportError {
                Text(message).foregroundStyle(.red)
            }
            Button {
                showImporter = true
            } label: {
                HStack {
                    Label("Загрузить копию из «Файлов»", systemImage: "square.and.arrow.up")
                    Spacer()
                    if model.isImporting {
                        ProgressView()
                    }
                }
            }
            .disabled(model.isImporting || model.requested != nil)
            if let message = model.importError {
                Text(message).foregroundStyle(.red)
            }
        } header: {
            Text("Копия вне iPhone")
        } footer: {
            Text("Все записи и фото одним файлом. Сохраните его в iCloud Drive или на компьютер: такая копия переживёт удаление приложения. Перед сохранением и при загрузке файл проверяется целиком; загрузка сама ничего не меняет — восстановление только после подтверждения.")
        }
    }

    /// Сначала сохраняет несохранённые правки, иначе они не попадут в копию.
    private func exportCurrentData() {
        saveError = nil
        do {
            try context.save()
        } catch {
            saveError = "Не удалось сохранить последние изменения. Копия не создана."
            return
        }
        let configuration = context.container.configurations.first
        let storeURL = configuration?.isStoredInMemoryOnly == false ? configuration?.url : nil
        Task { await model.exportCurrentData(storeURL: storeURL) }
    }

    @ViewBuilder
    private func restoreResult(_ outcome: AppDatabase.RestoreResult.Outcome) -> some View {
        switch outcome {
        case .restored:
            Label("Данные восстановлены из копии.", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .failed:
            Label("Восстановить не удалось: копия не прошла проверку. Данные остались прежними.",
                  systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        case .requestNotRemoved:
            Label("Восстановление не выполнено: не удалось подготовить его безопасно. Данные остались прежними.",
                  systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        case .interruptedAndRolledBack:
            Label("Прошлое восстановление прервалось. Прежние данные возвращены на место.",
                  systemImage: "arrow.uturn.backward.circle.fill")
                .foregroundStyle(.orange)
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

/// Системное окно «Сохранить в Файлы» для готового файла копии (копирует файл, оригинал остаётся у приложения).
struct ExportToFilesPicker: UIViewControllerRepresentable {
    let file: URL
    let onFinish: () -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: [file], asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { onFinish() }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { onFinish() }
    }
}

#Preview {
    NavigationStack {
        BackupsView()
    }
    .modelContainer(for: AppSchema.models, inMemory: true)
    .preferredColorScheme(.dark)
}
