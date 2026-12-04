import SwiftUI

/// Настройка своего сервера Ollama на домашнем ПК (распознавание еды по фото).
struct HomeAISettingsView: View {
    @AppStorage(HomeAIConfig.urlKey) private var urlText = ""
    @AppStorage(HomeAIConfig.modelKey) private var modelText = ""

    @State private var isChecking = false
    @State private var checkResult: CheckResult?

    private enum CheckResult {
        case success
        case failure(String)
    }

    private var validURL: URL? { HomeAIConfig.validatedURL(urlText) }

    var body: some View {
        Form {
            Section {
                TextField("https://мой-пк.tail1234.ts.net", text: $urlText)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField(HomeAIConfig.defaultModel, text: $modelText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if !urlText.isEmpty && validURL == nil {
                    Text("Адрес должен начинаться с https://")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            } header: {
                Text("Сервер Ollama")
            } footer: {
                Text("Нужен https-адрес ПК в Tailscale (команда `tailscale serve`). Фото еды отправляется только на ваш ПК и в приложении не сохраняется.")
            }

            Section {
                Button("Проверить связь") {
                    check()
                }
                .disabled(validURL == nil || isChecking)

                if isChecking {
                    ProgressView()
                } else if let checkResult {
                    switch checkResult {
                    case .success:
                        Label("Связь есть, модель найдена", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    case .failure(let message):
                        Text(message)
                            .foregroundStyle(.red)
                    }
                }
            }

            Section("Как настроить") {
                Text("1. На ПК: установите Ollama и выполните `ollama pull qwen2.5vl:7b` (модель видит фото; обычный Qwen 14B — только текст).")
                Text("2. Установите Tailscale на ПК и на iPhone, войдите в один аккаунт.")
                Text("3. На ПК: `tailscale serve --bg 11434` — появится адрес https://….ts.net.")
                Text("4. Вставьте этот адрес сюда и нажмите «Проверить связь».")
                Text("Подробно — docs/HOME_AI_SETUP.md в репозитории.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .midnightList()
        .navigationTitle("AI на домашнем ПК")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func check() {
        guard let url = validURL else { return }
        let trimmedModel = modelText.trimmingCharacters(in: .whitespaces)
        let client = HomeAIClient(baseURL: url, model: trimmedModel.isEmpty ? HomeAIConfig.defaultModel : trimmedModel)
        isChecking = true
        checkResult = nil
        Task {
            do {
                try await client.checkConnection()
                checkResult = .success
            } catch {
                checkResult = .failure((error as? HomeAIError)?.errorDescription ?? error.localizedDescription)
            }
            isChecking = false
        }
    }
}
