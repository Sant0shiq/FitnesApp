import SwiftUI
import SwiftData

/// Компактная карточка для главного экрана: «Добавки сегодня · 3 / 6 приняты».
struct SupplementsTodayCard: View {
    @Query private var supplements: [Supplement]
    @Query private var intakesToday: [SupplementIntake]
    private let today: Date

    init(today: Date) {
        let start = DayRange.start(of: today)
        let end = DayRange.nextDayStart(after: today)
        self.today = start
        _intakesToday = Query(filter: #Predicate<SupplementIntake> { $0.date >= start && $0.date < end })
    }

    var body: some View {
        let model = SupplementsTodayViewModel(supplements: supplements, intakesToday: intakesToday)

        NavigationLink {
            SupplementsView(today: today)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Добавки сегодня", systemImage: "pills.fill")
                        .font(.headline)
                        .foregroundStyle(.purple)
                    Spacer()
                    Text("\(model.takenCount) / \(model.totalCount) приняты")
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                ProgressBar(
                    value: model.totalCount > 0 ? Double(model.takenCount) / Double(model.totalCount) : 0,
                    tint: .purple
                )
            }
            .card()
        }
        .buttonStyle(.plain)
    }
}
