import Foundation

/// Готовит список «Сегодня» для добавок и счётчик «3 / 6 приняты».
struct SupplementsTodayViewModel {
    struct Row: Identifiable {
        let supplement: Supplement
        /// Приёмы этой добавки за день, по времени.
        let intakes: [SupplementIntake]
        var id: String { supplement.key }
        var isTaken: Bool { !intakes.isEmpty }
    }

    let rows: [Row]
    let takenCount: Int
    let totalCount: Int

    /// supplements — все добавки; intakesToday — все приёмы за день.
    /// В список попадают только включённые добавки.
    init(supplements: [Supplement], intakesToday: [SupplementIntake]) {
        let grouped = Dictionary(grouping: intakesToday) { $0.supplementKey }
        let active = supplements
            .filter { $0.isActive }
            .sorted { $0.position < $1.position }
        rows = active.map { supplement in
            Row(
                supplement: supplement,
                intakes: (grouped[supplement.key] ?? []).sorted { $0.date < $1.date }
            )
        }
        takenCount = rows.filter { $0.isTaken }.count
        totalCount = rows.count
    }
}
