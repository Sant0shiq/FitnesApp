import SwiftUI

/// «Система → Рейтинг охотников»: свой профиль игрока и общая таблица (все или по стране).
struct LeaderboardView: View {
    var body: some View {
        HunterProfileReader { hunter in
            LeaderboardContent(hunter: hunter)
        }
        .navigationTitle("Рейтинг")
    }
}

private struct LeaderboardContent: View {
    let hunter: HunterProfile
    private let client = LeaderboardClient.live

    @State private var competitor = CompetitorStore.load()
    @State private var editing = false
    @State private var confirmSharing = false
    @State private var confirmDelete = false
    @State private var onlyCountry = false
    @State private var period: LeaderboardPeriod = .week
    @State private var page: LeaderboardPage?
    @State private var loading = false
    @State private var errorText: String?

    private var heroChoice: HeroChoice { HeroAvatars.load() ?? HeroChoice(heroID: HeroAvatars.all[0].id) }

    private var scope: LeaderboardScope {
        if onlyCountry, let code = competitor?.countryCode { return .country(code) }
        return .world
    }

    private var reloadKey: String {
        "\(onlyCountry)-\(period.rawValue)-\(competitor?.sharing == true)-\(competitor?.countryCode ?? "")"
    }

    var body: some View {
        List {
            profileSection
            if competitor != nil { sharingSection }
            if client.isConfigured {
                boardSection
            } else {
                Section {
                    Label("Общий рейтинг включится в одном из обновлений, когда будет запущен сервер. Профиль уже сохранён на телефоне, ничего никуда не отправляется.",
                          systemImage: "clock.badge.exclamationmark")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            rulesSection
        }
        .midnightList()
        .sheet(isPresented: $editing) {
            CompetitorEditor(profile: competitor) { saved in
                CompetitorStore.save(saved)
                competitor = saved
            }
        }
        .confirmationDialog("Участвовать в общем рейтинге?", isPresented: $confirmSharing, titleVisibility: .visible) {
            Button("Участвовать") { setSharing(true) }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text(Self.sharedDataText)
        }
        .confirmationDialog("Удалить вас из рейтинга?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Удалить с сервера", role: .destructive) { Task { await deleteFromServer() } }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Ваша строка пропадёт из общей таблицы. Дневник, уровень и опыт на телефоне не меняются.")
        }
        .task(id: reloadKey) { await reload(force: false) }
        .refreshable { await reload(force: true) }
    }

    static let sharedDataText = "На сервер уйдут только: ник, страна, выбранный герой, уровень, ранг, опыт и серия дней. Вес, еда, фото, замеры и данные Здоровья остаются на телефоне. Выйти можно в любой момент."

    // MARK: - Профиль

    private var profileSection: some View {
        Section {
            if let competitor {
                HStack(spacing: 14) {
                    HeroPortraitView(choice: heroChoice, rank: hunter.rank, size: 64)
                        .overlay(alignment: .bottomTrailing) { RankBadge(rank: hunter.rank, size: 24) }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(competitor.nickname).font(.headline)
                        Text("\(CountryList.flag(competitor.countryCode)) \(CountryList.name(competitor.countryCode))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("Уровень \(hunter.level) · \(Fmt.int(hunter.totalXP)) опыта")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(HunterTheme.glow)
                    }
                    Spacer()
                }
                Button("Изменить ник или страну") { editing = true }
                    .accessibilityIdentifier("leaderboard-edit")
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Соревнуйтесь с другими охотниками")
                        .font(.headline)
                    Text("Создайте профиль игрока: ник и страна. Уровень и опыт возьмутся из «Системы», герой — тот, что вы выбрали.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Button("Создать профиль игрока") { editing = true }
                    .buttonStyle(.formaPrimary)
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier("leaderboard-create")
            }
        } header: {
            Text("Мой профиль")
        }
    }

    private var sharingSection: some View {
        Section {
            Toggle("Участвовать в общем рейтинге", isOn: Binding(
                get: { competitor?.sharing == true },
                set: { newValue in
                    if newValue { confirmSharing = true } else { setSharing(false) }
                }
            ))
            .accessibilityIdentifier("leaderboard-sharing")
            if competitor?.sharing == true, client.isConfigured {
                Button("Удалить меня из рейтинга", role: .destructive) { confirmDelete = true }
            }
        } footer: {
            Text(Self.sharedDataText)
        }
    }

    // MARK: - Таблица

    private var boardSection: some View {
        Section {
            Picker("Кто", selection: $onlyCountry) {
                Text("Все").tag(false)
                Text(competitor.map { "\(CountryList.flag($0.countryCode)) \(CountryList.name($0.countryCode))" } ?? "Моя страна")
                    .tag(true)
            }
            .pickerStyle(.segmented)
            .disabled(competitor == nil)
            Picker("Период", selection: $period) {
                ForEach(LeaderboardPeriod.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)

            if loading && page == nil {
                HStack { Spacer(); ProgressView(); Spacer() }
            } else if let errorText {
                Label(errorText, systemImage: "wifi.exclamationmark")
                    .foregroundStyle(.secondary)
            } else if let page {
                if page.entries.isEmpty {
                    Text("Пока никого нет. Станьте первым!").foregroundStyle(.secondary)
                }
                ForEach(page.entries) { entry in
                    LeaderboardRow(entry: entry, period: period, isMe: entry.id == competitor?.id)
                }
                if let me = page.me, !page.entries.contains(where: { $0.id == me.id }) {
                    LeaderboardRow(entry: me, period: period, isMe: true)
                }
            }
        } header: {
            Text("Таблица")
        } footer: {
            if let page {
                Text("Участников: \(Fmt.int(page.total)). Неделя считается с понедельника. Потяните вниз, чтобы обновить.")
            }
        }
    }

    private var rulesSection: some View {
        Section {
            Text("Место — по опыту «Системы»: за неделю или за всё время. Штрафы уменьшают опыт и здесь.")
            Text("Без профиля или без согласия вы видите таблицу, но вас в ней нет.")
        } header: {
            Text("Как считается")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }

    // MARK: - Действия

    private func setSharing(_ on: Bool) {
        guard var updated = competitor else { return }
        updated.sharing = on
        CompetitorStore.save(updated)
        competitor = updated
        if !on, client.isConfigured { Task { await deleteFromServer() } }
    }

    private func reload(force: Bool) async {
        guard client.isConfigured else { return }
        loading = true
        defer { loading = false }
        if let error = await LeaderboardSync.syncIfNeeded(hunter: hunter, client: client, force: force) {
            errorText = error.errorDescription
        }
        do {
            page = try await client.fetch(scope: scope, period: period,
                                          me: competitor?.sharing == true ? competitor?.id : nil)
            errorText = nil
        } catch {
            errorText = (error as? LeaderboardError)?.errorDescription ?? LeaderboardError.network.errorDescription
        }
    }

    private func deleteFromServer() async {
        guard var updated = competitor else { return }
        do {
            try await client.deletePlayer(id: updated.id, secret: CompetitorStore.secret())
            updated.sharing = false
            CompetitorStore.save(updated)
            competitor = updated
            UserDefaults.standard.removeObject(forKey: CompetitorStore.lastSentKey)
            await reload(force: false)
        } catch {
            errorText = (error as? LeaderboardError)?.errorDescription
        }
    }
}

private struct LeaderboardRow: View {
    let entry: LeaderboardEntry
    let period: LeaderboardPeriod
    let isMe: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text("\(entry.place)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(entry.place <= 3 ? HunterTheme.rankColor(.s) : .secondary)
                .frame(minWidth: 30, alignment: .trailing)
            HeroPortraitView(choice: HeroChoice(heroID: entry.heroID, frameRaw: HeroFrame.rank.rawValue),
                             rank: entry.hunterRank, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(isMe ? "\(entry.nickname) (вы)" : entry.nickname)
                    .font(.subheadline.weight(isMe ? .bold : .regular))
                    .lineLimit(1)
                Text("\(CountryList.flag(entry.country)) Ур. \(entry.level) · ранг \(entry.rank)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(Fmt.int(period == .week ? entry.weekXP : entry.totalXP))
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .foregroundStyle(HunterTheme.glow)
        }
        .listRowBackground(isMe ? HunterTheme.glow.opacity(0.15) : nil)
        .accessibilityElement(children: .combine)
    }
}

/// Создание и правка профиля игрока: ник и страна.
struct CompetitorEditor: View {
    @Environment(\.dismiss) private var dismiss
    let profile: CompetitorProfile?
    let onSave: (CompetitorProfile) -> Void

    @State private var nickname: String
    @State private var country: String

    init(profile: CompetitorProfile?, onSave: @escaping (CompetitorProfile) -> Void) {
        self.profile = profile
        self.onSave = onSave
        _nickname = State(initialValue: profile?.nickname ?? "")
        _country = State(initialValue: profile?.countryCode ?? CountryList.defaultCode())
    }

    private var problem: NicknameRule.Problem? { NicknameRule.problem(nickname) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Ник", text: $nickname)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("leaderboard-nickname")
                } header: {
                    Text("Ник")
                } footer: {
                    if !nickname.isEmpty, let problem {
                        Text(NicknameRule.message(problem)).foregroundStyle(HunterTheme.penalty)
                    } else {
                        Text("Его увидят другие игроки. Не пишите настоящее имя и фамилию, если не хотите.")
                    }
                }
                Section("Страна") {
                    Picker("Страна", selection: $country) {
                        ForEach(CountryList.all(), id: \.self) { code in
                            Text("\(CountryList.flag(code)) \(CountryList.name(code))").tag(code)
                        }
                    }
                    .pickerStyle(.navigationLink)
                }
            }
            .midnightList()
            .navigationTitle(profile == nil ? "Профиль игрока" : "Изменить профиль")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        var saved = profile ?? CompetitorProfile.new(nickname: "", countryCode: country)
                        saved.nickname = NicknameRule.normalize(nickname)
                        saved.countryCode = country
                        onSave(saved)
                        dismiss()
                    }
                    .disabled(problem != nil)
                    .accessibilityIdentifier("leaderboard-save")
                }
            }
        }
    }
}
