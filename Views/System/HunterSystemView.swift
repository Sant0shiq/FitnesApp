import SwiftUI
import UIKit
import SwiftData

/// Цвет «Системы»: холодный синий свет, как у окна статуса.
enum HunterTheme {
    static let glow = Theme.dynamic(light: UIColor(red: 0.16, green: 0.42, blue: 0.90, alpha: 1),
                                    dark: UIColor(red: 0.36, green: 0.62, blue: 1.0, alpha: 1))
    static let penalty = Color(red: 1.0, green: 0.36, blue: 0.40)

    static func rankColor(_ rank: HunterRank) -> Color {
        switch rank {
        case .e: return .gray
        case .d: return Theme.dynamic(light: UIColor(red: 0.18, green: 0.55, blue: 0.33, alpha: 1),
                                      dark: UIColor(red: 0.55, green: 0.78, blue: 0.62, alpha: 1))
        case .c: return Color(red: 0.36, green: 0.62, blue: 1.0)
        case .b: return Color(red: 0.71, green: 0.55, blue: 1.0)
        case .a: return .orange
        case .s: return Theme.dynamic(light: UIColor(red: 0.78, green: 0.56, blue: 0.0, alpha: 1),
                                      dark: UIColor(red: 1.0, green: 0.84, blue: 0.30, alpha: 1))
        }
    }
}

/// Считает профиль «Системы» по всем записям. Обёртка для экранов, которым нужен профиль.
struct HunterProfileReader<Content: View>: View {
    @Query private var meals: [MealEntry]
    @Query private var water: [WaterEntry]
    @Query(filter: #Predicate<Workout> { $0.isFinished == true }) private var workouts: [Workout]
    @Query private var weights: [WeightEntry]
    @Query private var activity: [DailyActivity]
    @Query private var settings: [UserSettings]
    /// Меняется при правке настроек «Системы», чтобы экран пересчитался.
    private let revision: Int
    private let today: Date
    private let content: (HunterProfile) -> Content

    init(revision: Int = 0, today: Date = .now, @ViewBuilder content: @escaping (HunterProfile) -> Content) {
        self.revision = revision
        self.today = today
        self.content = content
    }

    var body: some View {
        content(profile)
    }

    private var profile: HunterProfile {
        _ = revision
        let items = HunterInputBuilder.workoutItems(from: workouts)
        let days = HunterInputBuilder.days(
            meals: meals.map { (date: $0.date, protein: $0.protein) },
            water: water.map { (date: $0.date, ml: $0.milliliters) },
            workouts: items,
            weighIns: weights.map(\.date),
            activity: activity.map { (day: $0.day, steps: $0.steps, cardioMinutes: $0.cardioMinutes) }
        )
        let config = HunterSettings.config(goals: Goals(settings: settings.first), now: today)
        return HunterSystem.evaluate(days: days, workouts: items, config: config, today: today)
    }
}

/// Карточка на главной: ранг, уровень, опыт и квест дня.
struct HunterCard: View {
    var body: some View {
        HunterProfileReader { profile in
            NavigationLink {
                HunterSystemView()
            } label: {
                content(profile)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("hunter-card")
            .task(id: HunterCard.alertKey(profile)) {
                await HunterAlerts.sync(profile: profile)
                // Свой результат в общий рейтинг — только с согласия и если сервер подключён.
                await LeaderboardSync.syncIfNeeded(hunter: profile)
            }
        }
    }

    /// Меняется, когда нужно пересобрать уведомления «Системы».
    static func alertKey(_ profile: HunterProfile) -> String {
        let day = Calendar.current.startOfDay(for: .now).timeIntervalSinceReferenceDate
        return "\(day)-\(profile.todayCleared)-\(profile.todayPaused)-\(profile.shields)"
    }

    private func content(_ profile: HunterProfile) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                HeroPortraitView(choice: HeroAvatars.load() ?? HeroChoice(heroID: HeroAvatars.all[0].id), rank: profile.rank, size: 56)
                    .overlay(alignment: .bottomTrailing) {
                        RankBadge(rank: profile.rank, size: 22)
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Уровень \(profile.level) · \(profile.title)")
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text("\(Fmt.int(profile.xpIntoLevel)) / \(Fmt.int(profile.xpForLevel)) опыта")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    if HeroAvatars.load() == nil {
                        Text("Нажмите, чтобы выбрать героя")
                            .font(.caption2)
                            .foregroundStyle(HunterTheme.glow)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            ProgressBar(value: profile.levelFraction, tint: HunterTheme.glow)
            if profile.penaltyTaskToday {
                Label("Штрафное задание ждёт выполнения", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(HunterTheme.penalty)
            }
            if profile.todayPaused {
                Label("Сегодня пауза: квестов и штрафов нет", systemImage: "pause.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 14) {
                    ForEach(profile.todayQuests) { quest in
                        Label {
                            Text(quest.kind.title)
                        } icon: {
                            Image(systemName: quest.isDone ? "checkmark.circle.fill" : quest.kind.systemImage)
                                .foregroundStyle(quest.isDone ? Theme.positive : .secondary)
                        }
                        .font(.caption)
                        .lineLimit(1)
                    }
                }
                .minimumScaleFactor(0.7)
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}

struct RankBadge: View {
    let rank: HunterRank
    var size: CGFloat = 56

    var body: some View {
        Text(rank.rawValue)
            .font(.system(size: size * 0.5, weight: .heavy, design: .rounded))
            .foregroundStyle(HunterTheme.rankColor(rank))
            .frame(width: size, height: size)
            .background(HunterTheme.rankColor(rank).opacity(0.15), in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .stroke(HunterTheme.rankColor(rank).opacity(0.6), lineWidth: 1.5))
            .shadow(color: HunterTheme.rankColor(rank).opacity(0.5), radius: 8)
            .accessibilityLabel("Ранг \(rank.rawValue)")
    }
}

/// Экран «Система»: окно статуса, характеристики, квест дня, журнал, награды и правила.
struct HunterSystemView: View {
    @State private var revision = 0
    @State private var enabled = HunterSettings.isEnabled()
    @State private var weekdays = HunterSettings.trainingWeekdays()
    @State private var confirmPause = false
    @State private var hero = HeroAvatars.load()
    @State private var editingAvatar = false
    @State private var urgentOn = HunterUrgent.isEnabled()
    @State private var penaltyOn = HunterUrgent.penaltyTaskEnabled()
    @State private var alarmOn = PenaltyAlarm.isEnabled()
    @State private var alarmDenied = false
    @State private var window = HunterUrgent.window()

    private let weekdayOrder = [2, 3, 4, 5, 6, 7, 1]
    private let weekdayNames = [2: "Пн", 3: "Вт", 4: "Ср", 5: "Чт", 6: "Пт", 7: "Сб", 1: "Вс"]

    var body: some View {
        HunterProfileReader(revision: revision) { profile in
            List {
                if enabled {
                    statusSection(profile)
                    if profile.penaltyTaskToday { penaltyTaskSection }
                    if urgentOn { urgentSection(profile) }
                    questSection(profile)
                    weekSection(profile)
                    statsSection(profile.stats)
                    rewardsSection(profile)
                    leaderboardSection
                    logSection(profile.events)
                }
                settingsSection(profile)
                rulesSection
            }
            .midnightList()
            .task(id: HunterCard.alertKey(profile) + "\(revision)") {
                await HunterAlerts.sync(profile: profile)
            }
        }
        .navigationTitle("Система")
    }

    private var leaderboardSection: some View {
        Section {
            NavigationLink {
                LeaderboardView()
            } label: {
                Label("Рейтинг охотников", systemImage: "trophy.fill")
            }
            .accessibilityIdentifier("hunter-leaderboard")
        } footer: {
            Text("Профиль игрока и таблица: все или по стране.")
        }
    }

    // MARK: - Штрафное и срочные задания

    private var penaltyTaskSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Label(HunterUrgent.penaltyTaskTitle, systemImage: "exclamationmark.triangle.fill")
                    .font(.headline)
                    .foregroundStyle(HunterTheme.penalty)
                ForEach(HunterUrgent.penaltyTaskSteps, id: \.self) { step in
                    Text("• \(step)")
                }
            }
            NavigationLink {
                if let flow = YogaFlows.all.first(where: { $0.id == "morning" }) {
                    YogaSessionView(flow: flow)
                }
            } label: {
                Label("Начать йогу «Утренняя»", systemImage: "figure.yoga")
            }
            Button("Штрафное задание выполнено") {
                HunterUrgent.markPenaltyTaskDone()
                revision += 1
            }
            .buttonStyle(.formaPrimary)
            .listRowBackground(Color.clear)
            .accessibilityIdentifier("hunter-penalty-done")
        } header: {
            Text("Штраф")
        } footer: {
            Text("Не выполните до полуночи — минус \(HunterUrgent.penaltyTaskMissXP) опыта. Если плохо себя чувствуете, поставьте паузу на сегодня.")
        }
    }

    private func urgentSection(_ profile: HunterProfile) -> some View {
        let now = Date.now
        let slots = profile.todayPaused ? [] : HunterUrgent.slots(for: now, window: window)
        let done = HunterUrgent.doneIDs()
        return Section {
            if slots.isEmpty {
                Text("Сегодня срочных заданий нет.").foregroundStyle(.secondary)
            }
            ForEach(slots) { slot in
                let isDone = done.contains(slot.id)
                let opened = slot.time <= now
                HStack {
                    Image(systemName: isDone ? "checkmark.circle.fill" : (opened ? "bolt.fill" : "lock.fill"))
                        .foregroundStyle(isDone ? Theme.positive : (opened ? HunterTheme.glow : .secondary))
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(opened ? slot.task.title : "Откроется в \(slot.time.formatted(date: .omitted, time: .shortened))")
                        if opened {
                            Text("\(slot.task.detail) +\(slot.task.xp) опыта")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if opened && !isDone {
                        Button("Сделал") {
                            _ = HunterUrgent.markDone(slot)
                            revision += 1
                        }
                        .buttonStyle(.formaGlass)
                    }
                }
            }
        } header: {
            Text("Срочные задания")
        } footer: {
            Text("Приходят уведомлением в случайное время с \(window.lowerBound):00 до \(window.upperBound):00. Необязательные: за пропуск штрафа нет, отметить можно только в тот же день.")
        }
    }

    // MARK: - Статус

    private func statusSection(_ profile: HunterProfile) -> some View {
        Section {
            HStack(spacing: 16) {
                Button { editingAvatar = true } label: {
                    HeroPortraitView(choice: hero ?? HeroChoice(heroID: HeroAvatars.all[0].id), rank: profile.rank, size: 84)
                        .overlay(alignment: .bottomTrailing) {
                            RankBadge(rank: profile.rank, size: 30)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hunter-avatar")
                .sheet(isPresented: $editingAvatar) {
                    HeroPickerView(choice: hero, rank: profile.rank) { choice in
                        HeroAvatars.save(choice)
                        hero = choice
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Уровень \(profile.level)")
                        .font(.title.weight(.bold))
                    Text(profile.title)
                        .font(.subheadline)
                        .foregroundStyle(HunterTheme.glow)
                    Text("Всего опыта: \(Fmt.int(profile.totalXP))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            if hero == nil {
                Button("Выбрать героя") { editingAvatar = true }
                    .buttonStyle(.formaGlass)
            }
            VStack(alignment: .leading, spacing: 6) {
                ProgressBar(value: profile.levelFraction, tint: HunterTheme.glow)
                Text("До уровня \(profile.level + 1): \(Fmt.int(profile.xpForLevel - profile.xpIntoLevel)) опыта")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func questSection(_ profile: HunterProfile) -> some View {
        Section {
            if profile.todayPaused {
                Label("Сегодня пауза. Квестов и штрафов нет.", systemImage: "pause.circle.fill")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(profile.todayQuests) { quest in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label(quest.kind.title, systemImage: quest.isDone ? "checkmark.circle.fill" : quest.kind.systemImage)
                                .foregroundStyle(quest.isDone ? Theme.positive : Color.primary)
                            Spacer()
                            Text(quest.progressText)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        ProgressBar(value: quest.fraction, tint: quest.isDone ? Theme.positive : HunterTheme.glow)
                    }
                }
                Text(profile.todayCleared
                     ? "Квест выполнен. Награда получена."
                     : "Не выполните до полуночи — за каждую цель минус \(HunterSystem.XP.penaltyPerQuest) опыта.")
                    .font(.caption)
                    .foregroundStyle(profile.todayCleared ? Theme.positive : HunterTheme.penalty)
            }
        } header: {
            Text("Ежедневный квест")
        } footer: {
            Text("Серия: \(ProgressStreak.daysText(profile.questStreak)), лучшая: \(ProgressStreak.daysText(profile.bestQuestStreak)).")
        }
    }

    private func weekSection(_ profile: HunterProfile) -> some View {
        Section {
            if let boss = profile.weekBoss {
                HStack(spacing: 12) {
                    Image(systemName: boss.isDefeated ? "checkmark.shield.fill" : "bolt.shield.fill")
                        .font(.title2)
                        .foregroundStyle(boss.isDefeated ? Theme.positive : HunterTheme.penalty)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Босс: \(boss.name)")
                            .font(.headline)
                        Text(boss.isDefeated ? "Повержен. Награда +\(HunterWeekly.bossXP) опыта."
                             : "Побейте свой лучший подход: \(boss.targetText). Награда +\(HunterWeekly.bossXP).")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Label("Босс появится, когда у упражнения с весом будет \(HunterWeekly.bossMinSessions) тренировки.",
                      systemImage: "bolt.shield")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(profile.weekQuests) { quest in
                HStack {
                    Image(systemName: quest.isDone ? "checkmark.circle.fill" : quest.systemImage)
                        .foregroundStyle(quest.isDone ? Theme.positive : HunterTheme.glow)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(quest.title)
                        Text(quest.detail).font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(verbatim: "\(quest.progress)/\(quest.target)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Неделя: побочные квесты и босс")
        } footer: {
            Text("Побочные квесты необязательные: каждый даёт +\(HunterWeekly.sideQuestXP) опыта, за провал штрафа нет. Новая неделя начинается в понедельник.")
        }
    }

    private func statsSection(_ stats: HunterStats) -> some View {
        Section("Характеристики") {
            statRow("Сила", "Тренировки и личные рекорды", stats.strength, "figure.strengthtraining.traditional", .orange)
            statRow("Выносливость", "Время тренировок, кардио, шаги", stats.endurance, "figure.run", Theme.steps)
            statRow("Дисциплина", "Выполненные квесты и лучшая серия", stats.discipline, "target", HunterTheme.glow)
            statRow("Живучесть", "Дни с нормой белка и воды", stats.vitality, "heart.fill", .pink)
        }
    }

    private func statRow(_ title: String, _ detail: String, _ value: Int, _ image: String, _ tint: Color) -> some View {
        HStack {
            Label {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                    Text(detail).font(.caption2).foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: image).foregroundStyle(tint)
            }
            Spacer()
            Text("\(value)")
                .font(.title3.weight(.bold).monospacedDigit())
        }
    }

    private func rewardsSection(_ profile: HunterProfile) -> some View {
        Section {
            HStack {
                Label("Щиты", systemImage: "shield.fill")
                    .foregroundStyle(HunterTheme.glow)
                Spacer()
                Text("\(profile.shields) из \(HunterSystem.maxShields)")
                    .monospacedDigit()
            }
            ForEach(profile.achievements) { item in
                HStack {
                    Image(systemName: item.unlocked ? item.systemImage : "lock.fill")
                        .foregroundStyle(item.unlocked ? HunterTheme.glow : .secondary)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.title)
                            .foregroundStyle(item.unlocked ? Color.primary : Color.secondary)
                        Text(item.detail).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text("Награды")
        } footer: {
            Text("Щит даётся за каждые \(HunterSystem.shieldEveryDays) дней подряд с выполненным квестом (не больше \(HunterSystem.maxShields)) и сам принимает следующий штраф.")
        }
    }

    private func logSection(_ events: [HunterEvent]) -> some View {
        Section("Журнал Системы") {
            if events.isEmpty {
                Text("Пока пусто. Первые записи появятся после завершения дня.")
                    .foregroundStyle(.secondary)
            }
            ForEach(events.prefix(20)) { event in
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(event.text)
                        Text(Fmt.longDay(event.day)).font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if event.xp != 0 {
                        Text(verbatim: event.xp > 0 ? "+\(event.xp)" : "\(event.xp)")
                            .font(.callout.weight(.semibold).monospacedDigit())
                            .foregroundStyle(event.xp > 0 ? Theme.positive : HunterTheme.penalty)
                    }
                }
            }
        }
    }

    // MARK: - Настройки и правила

    private func settingsSection(_ profile: HunterProfile) -> some View {
        Section {
            Toggle("Режим «Система»", isOn: Binding(get: { enabled }, set: { value in
                HunterSettings.setEnabled(value)
                enabled = value
                revision += 1
            }))
            .accessibilityIdentifier("hunter-enabled")
            if enabled {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Дни тренировок в квесте")
                    HStack(spacing: 6) {
                        ForEach(weekdayOrder, id: \.self) { day in
                            let on = weekdays.contains(day)
                            Button(weekdayNames[day] ?? "") {
                                if on { weekdays.remove(day) } else { weekdays.insert(day) }
                                HunterSettings.setTrainingWeekdays(weekdays)
                                revision += 1
                            }
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .background(on ? HunterTheme.glow.opacity(0.3) : Theme.card,
                                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .buttonStyle(.plain)
                        }
                    }
                }
                Toggle("Пауза сегодня (отдых, болезнь)", isOn: Binding(get: { profile.todayPaused }, set: { value in
                    HunterSettings.setPausedToday(value)
                    revision += 1
                }))
                Toggle("Срочные задания днём", isOn: Binding(get: { urgentOn }, set: { value in
                    UserDefaults.standard.set(value, forKey: HunterUrgent.enabledKey)
                    urgentOn = value
                    revision += 1
                }))
                .accessibilityIdentifier("hunter-urgent-enabled")
                if urgentOn {
                    Stepper("С \(window.lowerBound):00", value: Binding(get: { window.lowerBound }, set: { value in
                        HunterUrgent.setWindow(start: value, end: window.upperBound)
                        window = HunterUrgent.window()
                        revision += 1
                    }), in: 6...(window.upperBound - 2))
                    Stepper("До \(window.upperBound):00", value: Binding(get: { window.upperBound }, set: { value in
                        HunterUrgent.setWindow(start: window.lowerBound, end: value)
                        window = HunterUrgent.window()
                        revision += 1
                    }), in: (window.lowerBound + 2)...23)
                }
                Toggle("Штрафной подъём в 7:00", isOn: Binding(get: { penaltyOn }, set: { value in
                    UserDefaults.standard.set(value, forKey: HunterUrgent.penaltyEnabledKey)
                    penaltyOn = value
                    revision += 1
                }))
                .accessibilityIdentifier("hunter-penalty-enabled")
                if penaltyOn && PenaltyAlarm.isSupported {
                    Toggle("Будить настоящим будильником", isOn: Binding(get: { alarmOn }, set: { value in
                        Task { @MainActor in
                            if value {
                                let ok = await PenaltyAlarm.requestAuthorization()
                                alarmDenied = !ok
                                UserDefaults.standard.set(ok, forKey: PenaltyAlarm.enabledKey)
                                alarmOn = ok
                            } else {
                                UserDefaults.standard.set(false, forKey: PenaltyAlarm.enabledKey)
                                PenaltyAlarm.cancel()
                                alarmOn = false
                            }
                            revision += 1
                        }
                    }))
                    .accessibilityIdentifier("hunter-penalty-alarm")
                    if alarmDenied {
                        Text("Будильники для FitLevel запрещены. Разреши их в Настройках iPhone → FitLevel → Будильники.")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
            }
        } header: {
            Text("Настройки")
        } footer: {
            Text("Штрафной подъём: если квест дня не закрыт и нет щита, на 7:00 следующего утра ставится «ШТРАФ»: настоящий будильник (iOS 26 и новее, если включён) или уведомление, а в 21:00 приходит предупреждение. Закрыли квест — будильник снимается сам. Наутро — штрафное задание: йога и лёгкая зарядка. Пауза ставится только на сегодня. Выключенный режим не начисляет штрафов, а уже полученные не стирает. Дни тренировок можно поменять в любой момент: они влияют на квесты с сегодняшнего расчёта.")
        }
    }

    private var rulesSection: some View {
        Section("Правила") {
            Text("Опыт: тренировка +\(HunterSystem.XP.finishedWorkout) и до +\(HunterSystem.XP.setsCap) за подходы, личный рекорд +\(HunterSystem.XP.record), каждая цель квеста +\(HunterSystem.XP.quest) (тренировка +\(HunterSystem.XP.workoutQuest)), весь квест ещё +\(HunterSystem.XP.dayCleared), взвешивание +\(HunterSystem.XP.weighIn), норма шагов +\(HunterSystem.XP.steps).")
            Text("Неделя: побочный квест +\(HunterWeekly.sideQuestXP), босс недели (ваше самое частое упражнение с весом) +\(HunterWeekly.bossXP), если побить свой лучший подход.")
            Text("Штраф: за каждую невыполненную цель прошедшего дня минус \(HunterSystem.XP.penaltyPerQuest) опыта, за день совсем без записей ещё минус \(HunterSystem.XP.emptyDayPenalty). Серия обнуляется, уровень может понизиться. Характеристики и открытые награды не отнимаются.")
            Text("Срочные задания: 3 в день в случайное время, +10…20 опыта каждое, без штрафа за пропуск. Штрафное задание наутро после штрафа: не выполнено до полуночи — ещё минус \(HunterUrgent.penaltyTaskMissXP).")
            Text("Штраф — это только опыт в игре. Не наказывайте себя голодом или лишней тяжёлой тренировкой: если плохо себя чувствуете, поставьте паузу.")
                .foregroundStyle(.secondary)
        }
        .font(.footnote)
    }
}

#Preview {
    NavigationStack { HunterSystemView() }
        .modelContainer(for: AppSchema.models, inMemory: true)
}
