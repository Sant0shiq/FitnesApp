import SwiftUI

/// Портрет героя для текущего ранга: рамка и свечение по выбору игрока.
struct HeroPortraitView: View {
    let choice: HeroChoice
    let rank: HunterRank
    var size: CGFloat = 84

    private var glowColor: Color { Color(red: choice.glow.rgb.0, green: choice.glow.rgb.1, blue: choice.glow.rgb.2) }

    private var frameColor: Color {
        switch choice.frame {
        case .rank: return HunterTheme.rankColor(rank)
        case .glass: return Color.white.opacity(0.35)
        case .none: return .clear
        }
    }

    var body: some View {
        let radius = size * 0.24
        Image(HeroAvatars.imageName(choice, rank: rank))
            .resizable()
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(frameColor, lineWidth: max(1.5, size * 0.03))
            )
            .shadow(color: HeroAvatars.hasGlow(rank) ? glowColor.opacity(rank == .s ? 0.9 : 0.55) : .clear,
                    radius: rank == .s ? size * 0.18 : size * 0.1)
            .accessibilityLabel("Аватар: \(HeroAvatars.hero(choice.heroID).name), ранг \(rank.rawValue)")
    }
}

/// Выбор героя и стиля. Показывает, как герой меняется от ранга к рангу.
struct HeroPickerView: View {
    @Environment(\.dismiss) private var dismiss
    let rank: HunterRank
    let onSave: (HeroChoice) -> Void

    @State private var choice: HeroChoice

    init(choice: HeroChoice?, rank: HunterRank, onSave: @escaping (HeroChoice) -> Void) {
        self.rank = rank
        self.onSave = onSave
        _choice = State(initialValue: choice ?? HeroChoice(heroID: HeroAvatars.all[0].id))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Spacer()
                        HeroPortraitView(choice: choice, rank: rank, size: 180)
                            .padding(.vertical, 12)
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }

                Section("Герой") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(HeroAvatars.all) { hero in
                                Button {
                                    if choice.heroID != hero.id { choice.hair = 0 }
                                    choice.heroID = hero.id
                                } label: {
                                    VStack(spacing: 6) {
                                        HeroPortraitView(choice: HeroChoice(heroID: hero.id, frameRaw: choice.heroID == hero.id ? "rank" : "glass", glowRaw: choice.glowRaw),
                                                         rank: rank, size: 86)
                                        Text(hero.name).font(.caption.weight(.semibold))
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("hero-\(hero.id)")
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    Text(HeroAvatars.hero(choice.heroID).detail)
                        .font(.caption).foregroundStyle(.secondary)
                }

                if HeroAvatars.hero(choice.heroID).hairStyles.count > 1 {
                    Section("Причёска") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(Array(HeroAvatars.hero(choice.heroID).hairStyles.enumerated()), id: \.offset) { index, title in
                                    Button {
                                        choice.hair = index
                                    } label: {
                                        VStack(spacing: 6) {
                                            HeroPortraitView(choice: HeroChoice(heroID: choice.heroID,
                                                                                frameRaw: choice.hair == index ? "rank" : "glass",
                                                                                glowRaw: choice.glowRaw, hair: index),
                                                             rank: rank, size: 76)
                                            Text(title).font(.caption2.weight(.semibold))
                                                .lineLimit(1)
                                        }
                                        .frame(width: 92)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("hair-\(index)")
                                }
                            }
                            .padding(.vertical, 6)
                        }
                    }
                }

                Section {
                    Picker("Рамка", selection: Binding(get: { choice.frame }, set: { choice.frameRaw = $0.rawValue })) {
                        ForEach(HeroFrame.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Свечение", selection: Binding(get: { choice.glow }, set: { choice.glowRaw = $0.rawValue })) {
                        ForEach(HeroGlow.allCases) { Text($0.title).tag($0) }
                    }
                } header: {
                    Text("Стиль")
                } footer: {
                    Text(HeroAvatars.hasGlow(rank) ? "Свечение уже открыто." : "Свечение откроется на ранге B.")
                }

                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(HunterRank.allCases, id: \.self) { step in
                                VStack(spacing: 4) {
                                    HeroPortraitView(choice: choice, rank: step, size: 64)
                                        .opacity(step <= rank ? 1 : 0.45)
                                    Text(step.rawValue)
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(HunterTheme.rankColor(step))
                                }
                            }
                        }
                        .padding(.vertical, 8)
                    }
                } header: {
                    Text("Путь героя")
                } footer: {
                    Text("С каждым рангом герой растёт: от новичка в худи до героя со свечением. Ранг растёт от опыта за тренировки и квесты.")
                }
            }
            .midnightList()
            .navigationTitle("Аватар")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        onSave(choice)
                        dismiss()
                    }
                }
            }
        }
    }
}
