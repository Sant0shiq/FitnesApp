import SwiftUI
import SwiftData
import Combine

/// Вкладки нижнего меню.
enum AppTab: Hashable {
    case home
    case nutrition
    case workouts
    case progress
    case more
}

/// Нижнее меню приложения: Главная · Питание · Тренировки · Прогресс · Ещё.
struct RootTabView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection: AppTab = .home
    /// Siri: «Голосовой помощник в FitnessApp» — переходим на главную, она откроет помощника.
    @AppStorage(VoiceAssistantLauncher.pendingKey) private var assistantPending = false
    /// Нажали на уведомление со срочным заданием или штрафом — открываем «Систему».
    @AppStorage(NotificationRouter.openSystemKey) private var openSystem = false
    /// Начало текущего календарного дня. Меняется после полуночи.
    @State private var today: Date = DayRange.start(of: .now)

    var body: some View {
        TabView(selection: $selection) {
            DashboardView(today: today)
                .tabItem { Label("Главная", systemImage: "house.fill") }
                .tag(AppTab.home)

            NutritionView()
                .tabItem { Label("Питание", systemImage: "fork.knife") }
                .tag(AppTab.nutrition)

            WorkoutsView()
                .tabItem { Label("Тренировки", systemImage: "dumbbell.fill") }
                .tag(AppTab.workouts)

            NavigationStack {
                ProgressOverviewView()
            }
            .tabItem { Label("Прогресс", systemImage: "chart.line.uptrend.xyaxis") }
            .tag(AppTab.progress)

            MoreView()
                .tabItem { Label("Ещё", systemImage: "ellipsis.circle.fill") }
                .tag(AppTab.more)
        }
        .tint(Theme.accent)
        .task {
            // При первом запуске создаём запись с целями (2750 ккал, 200 г белка и т.д.).
            SettingsService.ensureSettings(in: context)
            // Добавляем встроенную базу продуктов (только недостающие, без дублей).
            FoodSeeder.seedIfNeeded(in: context)
            // Справочник упражнений для программ A/B/C (только недостающие).
            ExerciseSeeder.seedIfNeeded(in: context)
            // Справочник добавок по умолчанию (только недостающие).
            SupplementSeeder.seedIfNeeded(in: context)
            // Один раз: еженедельное напоминание взвеситься (вес убран с главного экрана).
            if !ProcessInfo.processInfo.arguments.contains("-ui-testing") {
                await WeightReminder.setUpOnceIfNeeded()
            }
            WidgetBridge.update(in: context)
            await ProteinReminder.refresh(in: context)
            // Apple Watch: подходы и вода с часов (если приложение FitLevel стоит на часах).
            PhoneWatchBridge.shared.activate(container: context.container)
        }
        // Приложение вернулось на экран (например, утром) — проверяем, не сменился ли день.
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                refreshToday()
                syncHealth()
            }
            // Уходим с экрана — обновляем цифры для виджета на экране «Домой».
            if newPhase == .background {
                WidgetBridge.update(in: context)
                PhoneWatchBridge.shared.push()
                Task { await ProteinReminder.refresh(in: context) }
            }
        }
        .sheet(isPresented: $openSystem) {
            NavigationStack {
                HunterSystemView()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Закрыть") { openSystem = false }
                        }
                    }
            }
        }
        .onChange(of: assistantPending) { _, pending in
            if pending { selection = .home }
        }
        // Полночь наступила, пока приложение открыто.
        .onReceive(
            NotificationCenter.default
                .publisher(for: .NSCalendarDayChanged)
                .receive(on: DispatchQueue.main)
        ) { _ in
            refreshToday()
        }
    }

    /// Подтянуть шаги и активные калории из Apple Health, если синхронизация включена.
    /// Ошибка не мешает работе: дневник работает и без Здоровья.
    private func syncHealth() {
        guard HealthSync.isEnabled else { return }
        Task { @MainActor in
            try? await HealthSync.sync(source: HealthKitSource(), in: context)
        }
    }

    /// Если наступил новый день — обновляем дату, и главный экран перечитывает данные «за сегодня».
    private func refreshToday() {
        let newToday = DayRange.start(of: .now)
        if newToday != today {
            today = newToday
        }
    }
}

#Preview {
    RootTabView()
        .modelContainer(for: AppSchema.models, inMemory: true)
        .formaColorScheme()
}
