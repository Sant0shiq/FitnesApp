import SwiftUI
import SwiftData

/// Окно «Другой объём»: ввести любое количество миллилитров.
struct WaterAmountView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var amountText = ""
    @FocusState private var fieldFocused: Bool

    /// День, в который добавляется вода.
    let day: Date

    private var amount: Int? {
        guard let value = NumberParser.parse(amountText) else { return nil }
        let rounded = Int(value.rounded())
        return WaterService.amountRange.contains(rounded) ? rounded : nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        TextField("0", text: $amountText)
                            .keyboardType(.numberPad)
                            .font(.system(size: 56, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.center)
                            .focused($fieldFocused)
                            .frame(maxWidth: 220)
                        Text("мл")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                } footer: {
                    if !amountText.isEmpty && amount == nil {
                        Text("Введите объём от \(WaterService.amountRange.lowerBound) до \(Fmt.int(WaterService.amountRange.upperBound)) мл")
                            .foregroundStyle(.red)
                    } else {
                        Text("Добавится в день: \(DayRange.title(for: day).lowercased()), \(Fmt.shortDate(day))")
                    }
                }
            }
            .midnightList()
            .navigationTitle("Другой объём")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Добавить") {
                        if let amount, WaterService.add(amount, to: day, in: context) {
                            dismiss()
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(amount == nil)
                }
            }
            .onAppear { fieldFocused = true }
        }
        .presentationDetents([.medium])
    }
}

#Preview {
    WaterAmountView(day: .now)
        .modelContainer(for: AppSchema.models, inMemory: true)
}
