import SwiftUI
import Combine

/// Переключатель дня: «‹ Сегодня ›», по нажатию на дату открывается календарь.
/// Будущие дни выбрать нельзя. Если был выбран «сегодня» и наступила полночь,
/// переключатель сам переходит на новый день.
struct DaySwitcher: View {
    @Binding var day: Date

    @Environment(\.scenePhase) private var scenePhase
    @State private var today = DayRange.start(of: .now)
    @State private var showCalendar = false

    var body: some View {
        HStack {
            Button {
                day = DayRange.shift(day, byDays: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.headline)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Предыдущий день")

            Spacer()

            Button {
                showCalendar = true
            } label: {
                VStack(spacing: 1) {
                    Text(DayRange.title(for: day))
                        .font(.headline)
                    Text(Fmt.longDay(day))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Открыть календарь")

            Spacer()

            Button {
                day = DayRange.shift(day, byDays: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.headline)
                    .frame(width: 44, height: 44)
            }
            .disabled(day >= today)
            .accessibilityLabel("Следующий день")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.bar)
        .sheet(isPresented: $showCalendar) {
            calendarSheet
        }
        .onChange(of: day) { _, newValue in
            // Всегда храним начало дня, чтобы сравнения дат были точными.
            let dayStart = DayRange.start(of: newValue)
            if dayStart != newValue {
                day = dayStart
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshToday() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            refreshToday()
        }
    }

    private var calendarSheet: some View {
        NavigationStack {
            DatePicker("Дата", selection: $day, in: ...Date.now, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .padding()
                .navigationTitle("Выбери день")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Сегодня") {
                            day = DayRange.start(of: .now)
                            showCalendar = false
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Готово") { showCalendar = false }
                    }
                }
        }
        .presentationDetents([.large])
    }

    /// Наступил новый календарный день: обновляем «сегодня».
    private func refreshToday() {
        let newToday = DayRange.start(of: .now)
        guard newToday != today else { return }
        if day == today {
            day = newToday
        }
        today = newToday
    }
}

#Preview {
    DaySwitcher(day: .constant(DayRange.start(of: .now)))
}
