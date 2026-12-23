import SwiftUI
import SwiftData
import Charts

/// Полукруглая шкала: сколько калорий осталось на день.
struct KcalGauge: View {
    let eaten: Double
    let goal: Int

    private var progress: Double { goal > 0 ? min(1, eaten / Double(goal)) : 0 }
    private var left: Double { Double(goal) - eaten }

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                ArcShape().stroke(Color.primary.opacity(0.12), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                ArcShape().trim(from: 0, to: progress)
                    .stroke(left < 0 ? Theme.calories : Theme.accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                VStack(spacing: 0) {
                    Text(Fmt.int(abs(left)))
                        .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Label(left < 0 ? "сверх нормы" : "осталось", systemImage: "flame.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .labelStyle(.titleAndIcon)
                }
                .padding(.top, 26)
            }
            .frame(height: 96)
            HStack {
                Text(Fmt.int(eaten))
                Spacer()
                Text(Fmt.int(goal))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(left < 0
            ? "Сверх нормы \(Fmt.int(-left)) ккал"
            : "Осталось \(Fmt.int(left)) ккал из \(Fmt.int(goal))")
    }

    /// Дуга 180° снизу слева через верх направо.
    private struct ArcShape: Shape {
        func path(in rect: CGRect) -> Path {
            let radius = min(rect.width / 2, rect.height) - 6
            let center = CGPoint(x: rect.midX, y: rect.maxY - 2)
            var path = Path()
            path.addArc(center: center, radius: radius, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            return path
        }
    }
}

/// Блок «Питание»: шкала калорий, БЖУ и плитки приёмов пищи с быстрым «+».
struct NutritionOverview: View {
    let meals: [MealEntry]
    let goals: Goals
    let onAdd: (MealType) -> Void

    private var total: NutritionValues {
        meals.reduce(NutritionValues.zero) { $0 + $1.nutrition }
    }

    var body: some View {
        let byType = ActivityWeek.kcalByMealType(meals)
        VStack(alignment: .leading, spacing: 12) {
            Text("Питание").font(.title3.bold())
            HStack(alignment: .top, spacing: 12) {
                KcalGauge(eaten: total.kcal, goal: goals.calories)
                    .padding(14)
                    .frame(maxWidth: .infinity)
                    .glassCard()
                VStack(spacing: 12) {
                    MacroRow(title: "Белки", current: total.protein, goal: goals.protein, tint: Theme.protein)
                    MacroRow(title: "Жиры", current: total.fat, goal: goals.fat, tint: Theme.fat)
                    MacroRow(title: "Углеводы", current: total.carbs, goal: goals.carbs, tint: Theme.carbs)
                }
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .glassCard()
            }
            .fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(MealType.allCases) { type in
                    mealTile(type, kcal: byType[type] ?? 0)
                }
            }
        }
    }

    private func mealTile(_ type: MealType, kcal: Double) -> some View {
        Button {
            onAdd(type)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: type.systemImage)
                    .font(.headline)
                    .frame(width: 34, height: 34)
                    .background(Color.primary.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(type.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text("\(Fmt.int(kcal)) ккал")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "plus")
                    .font(.caption.weight(.bold))
                    .frame(width: 26, height: 26)
                    .background(Color.primary.opacity(0.16), in: Circle())
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(cornerRadius: 18)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(type.title): \(Fmt.int(kcal)) ккал. Добавить")
        .accessibilityIdentifier("meal-tile-\(type.rawValue)")
    }
}

/// Блок «Активность»: активные минуты за 7 дней, шаги и активные калории выбранного дня.
struct ActivityWeekCard: View {
    @Query private var workouts: [Workout]
    @Query private var activity: [DailyActivity]
    private let day: Date

    init(day: Date) {
        let end = DayRange.nextDayStart(after: day)
        let start = DayRange.shift(DayRange.start(of: day), byDays: -6)
        self.day = DayRange.start(of: day)
        _workouts = Query(filter: #Predicate<Workout> { $0.date >= start && $0.date < end })
        _activity = Query(filter: #Predicate<DailyActivity> { $0.day >= start && $0.day < end })
    }

    var body: some View {
        let week = ActivityWeek.make(endingAt: day, workouts: workouts, activity: activity)
        let selected = week.last
        VStack(alignment: .leading, spacing: 12) {
            Text("Активность").font(.title3.bold())
            VStack(alignment: .leading, spacing: 12) {
                if ActivityWeek.isEmpty(week) {
                    Text("Запишите тренировку или шаги — здесь появится график активности за неделю.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Chart(week) { stat in
                        BarMark(
                            x: .value("День", stat.day, unit: .day),
                            y: .value("Минуты", stat.activeMinutes)
                        )
                        .foregroundStyle(Calendar.current.isDate(stat.day, inSameDayAs: day) ? Theme.accent : Theme.accent.opacity(0.45))
                        .cornerRadius(5)
                        if stat.hasWorkout {
                            PointMark(
                                x: .value("День", stat.day, unit: .day),
                                y: .value("Минуты", stat.activeMinutes)
                            )
                            .symbol { Image(systemName: "dumbbell.fill").font(.system(size: 9)) }
                            .offset(y: -12)
                        }
                    }
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .day)) { _ in
                            AxisValueLabel(format: .dateTime.weekday(.narrow))
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading) { value in
                            AxisGridLine().foregroundStyle(Color.primary.opacity(0.08))
                            AxisValueLabel()
                        }
                    }
                    .frame(height: 150)
                }
                HStack {
                    metric("Активно", "\(selected?.activeMinutes ?? 0) мин")
                    metric("Шаги", (selected?.steps ?? 0) > 0 ? Fmt.int(selected?.steps ?? 0) : "—")
                    metric("Акт. ккал", (selected?.activeKcal ?? 0) > 0 ? Fmt.int(selected?.activeKcal ?? 0) : "—")
                }
            }
            .padding(14)
            .glassCard()
        }
        .accessibilityIdentifier("activity-card")
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline.monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
