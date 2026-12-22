import WidgetKit
import SwiftUI
import ActivityKit

/// Виджет «Питание сегодня»: сколько калорий осталось, БЖУ и вода.
/// Цифры берутся из сводки, которую приложение кладёт в App Group. Виджет ничего не записывает.
@main
struct FormaWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        RestLiveActivityWidget()
    }
}

struct TodayEntry: TimelineEntry {
    let date: Date
    /// nil — приложение ещё не передало цифры (или App Group недоступна).
    let snapshot: WidgetSnapshot?
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: .now, snapshot: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(at: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let now = Date.now
        let calendar = Calendar.current
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now.addingTimeInterval(3600)
        // После полуночи съеденное обнуляется; приложение обновит цифры, когда его откроют.
        let entries = [entry(at: now), entry(at: midnight)]
        completion(Timeline(entries: entries, policy: .after(midnight)))
    }

    private func entry(at date: Date) -> TodayEntry {
        let day = Calendar.current.startOfDay(for: date)
        return TodayEntry(date: date, snapshot: WidgetSnapshot.load()?.forDay(day))
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "FormaToday", provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(
                        colors: [Color(red: 0.13, green: 0.19, blue: 0.31), Color(red: 0.04, green: 0.055, blue: 0.094)],
                        startPoint: .top, endPoint: .bottom
                    )
                }
        }
        .configurationDisplayName("Питание сегодня")
        .description("Сколько калорий осталось, БЖУ и вода.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

enum WidgetColors {
    static let calories = Color.orange
    static let protein = Color(red: 0.44, green: 0.66, blue: 1.0)
    static let fat = Color(red: 0.95, green: 0.79, blue: 0.30)
    static let carbs = Color(red: 0.71, green: 0.55, blue: 1.0)
    static let water = Color(red: 0.31, green: 0.82, blue: 0.91)
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TodayEntry

    var body: some View {
        if let snapshot = entry.snapshot {
            content(snapshot)
        } else {
            empty
        }
    }

    @ViewBuilder
    private func content(_ s: WidgetSnapshot) -> some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: WidgetSnapshot.fraction(s.kcal, of: s.kcalGoal)) {
                Image(systemName: "flame.fill")
            } currentValueLabel: {
                Text(leftNumber(s)).font(.system(size: 12, weight: .semibold)).minimumScaleFactor(0.6)
            }
            .gaugeStyle(.accessoryCircularCapacity)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text(leftTitle(s)).font(.headline).minimumScaleFactor(0.7)
                Text("Б \(int(s.protein))/\(s.proteinGoal) · Ж \(int(s.fat)) · У \(int(s.carbs))").font(.caption2)
                Gauge(value: WidgetSnapshot.fraction(s.kcal, of: s.kcalGoal)) { EmptyView() }
                    .gaugeStyle(.accessoryLinearCapacity)
            }
        case .accessoryInline:
            Text("🔥 \(leftTitle(s))")
        case .systemMedium:
            HStack(spacing: 16) {
                ring(s).frame(width: 110, height: 110)
                VStack(alignment: .leading, spacing: 8) {
                    bar("Белок", s.protein, s.proteinGoal, "г", WidgetColors.protein)
                    bar("Жиры", s.fat, s.fatGoal, "г", WidgetColors.fat)
                    bar("Углеводы", s.carbs, s.carbsGoal, "г", WidgetColors.carbs)
                    bar("Вода", Double(s.waterMl), s.waterGoal, "мл", WidgetColors.water)
                }
            }
        default:
            VStack(spacing: 6) {
                ring(s)
                Text("Б \(int(s.protein)) · Ж \(int(s.fat)) · У \(int(s.carbs))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
    }

    private func ring(_ s: WidgetSnapshot) -> some View {
        ZStack {
            Circle().stroke(.white.opacity(0.12), lineWidth: 9)
            Circle()
                .trim(from: 0, to: WidgetSnapshot.fraction(s.kcal, of: s.kcalGoal))
                .stroke(WidgetColors.calories, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(leftNumber(s))
                    .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.6)
                Text(s.kcalLeft >= 0 ? "ккал осталось" : "ккал сверх")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(10)
        }
    }

    private func bar(_ title: String, _ value: Double, _ goal: Int, _ unit: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text("\(int(value))/\(goal) \(unit)").monospacedDigit()
            }
            .font(.caption2)
            .foregroundStyle(.white.opacity(0.85))
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.12))
                    Capsule().fill(color).frame(width: proxy.size.width * WidgetSnapshot.fraction(value, of: goal))
                }
            }
            .frame(height: 4)
        }
    }

    private var empty: some View {
        VStack(spacing: 6) {
            Image(systemName: "fork.knife")
                .font(.title3)
            Text("Откройте Forma, чтобы показать цифры")
                .font(.caption2)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.white.opacity(0.8))
    }

    private func int(_ value: Double) -> String { String(Int(value.rounded())) }
    private func leftNumber(_ s: WidgetSnapshot) -> String { int(abs(s.kcalLeft)) }
    private func leftTitle(_ s: WidgetSnapshot) -> String {
        s.kcalLeft >= 0 ? "Осталось \(leftNumber(s)) ккал" : "Сверх нормы \(leftNumber(s)) ккал"
    }
}

extension WidgetSnapshot {
    static let preview = WidgetSnapshot(
        day: Calendar.current.startOfDay(for: .now),
        kcal: 1520, kcalGoal: 2750,
        protein: 118, proteinGoal: 200,
        fat: 52, fatGoal: 80,
        carbs: 160, carbsGoal: 290,
        waterMl: 1500, waterGoal: 3000,
        updatedAt: .now
    )
}

// MARK: - Таймер отдыха (Live Activity)

struct RestLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestActivityAttributes.self) { context in
            RestLockScreenView(context: context)
                .activityBackgroundTint(Color(red: 0.07, green: 0.10, blue: 0.17))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("Отдых", systemImage: "timer")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.8))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    countdown(context.state.endDate)
                        .font(.title2.bold().monospacedDigit())
                        .foregroundStyle(WidgetColors.water)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ProgressView(timerInterval: Date.now...max(context.state.endDate, Date.now), countsDown: true) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .tint(WidgetColors.water)
                }
            } compactLeading: {
                Image(systemName: "timer").foregroundStyle(WidgetColors.water)
            } compactTrailing: {
                countdown(context.state.endDate)
                    .monospacedDigit()
                    .frame(maxWidth: 44)
            } minimal: {
                Image(systemName: "timer").foregroundStyle(WidgetColors.water)
            }
        }
    }
}

/// Обратный отсчёт до `end`; после окончания показывает 0:00.
private func countdown(_ end: Date) -> Text {
    Text(timerInterval: Date.now...max(end, Date.now), countsDown: true)
}

struct RestLockScreenView: View {
    let context: ActivityViewContext<RestActivityAttributes>

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "timer")
                .font(.title2)
                .foregroundStyle(WidgetColors.water)
            VStack(alignment: .leading, spacing: 4) {
                Text(context.attributes.title)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                countdown(context.state.endDate)
                    .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
            }
            Spacer()
        }
        .padding(16)
    }
}
