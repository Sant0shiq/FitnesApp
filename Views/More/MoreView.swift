import SwiftUI

/// Вкладка «Ещё»: остальные разделы приложения.
struct MoreView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        WeightView()
                    } label: {
                        row("Вес", "scalemass.fill", Theme.accent)
                    }
                    NavigationLink {
                        WaistView()
                    } label: {
                        row("Талия", "ruler", Theme.waist)
                    }
                }

                Section {
                    NavigationLink {
                        HunterSystemView()
                    } label: {
                        row("Система", "bolt.shield.fill", HunterTheme.glow)
                    }
                    NavigationLink {
                        LeaderboardView()
                    } label: {
                        row("Рейтинг", "trophy.fill", .orange)
                    }
                    NavigationLink {
                        CoachChatView()
                    } label: {
                        row("AI-тренер", "sparkles", .indigo)
                    }
                }

                Section {
                    NavigationLink {
                        WeeklyMenuView()
                    } label: {
                        row("Меню на неделю", "fork.knife", .pink)
                    }
                    .accessibilityIdentifier("more-weekly-menu")
                    NavigationLink {
                        ShoppingView()
                    } label: {
                        row("Покупки", "cart.fill", .orange)
                    }
                    NavigationLink {
                        SupplementsView()
                    } label: {
                        row("Добавки", "pills.fill", .purple)
                    }
                    NavigationLink {
                        WaterView()
                    } label: {
                        row("Вода", "drop.fill", Theme.water)
                    }
                    NavigationLink {
                        PhotosView()
                    } label: {
                        row("Фото", "camera.fill", .blue)
                    }
                    NavigationLink {
                        RecoveryView()
                    } label: {
                        row("Сон и самочувствие", "moon.zzz.fill", .indigo)
                    }
                    NavigationLink {
                        LimitationsView()
                    } label: {
                        row("Ограничения", "bandage.fill", .red)
                    }
                }

                Section {
                    NavigationLink {
                        BackupsView()
                    } label: {
                        row("Резервные копии", "externaldrive.fill", .teal)
                    }
                    NavigationLink {
                        SettingsView()
                    } label: {
                        row("Настройки", "gearshape.fill", .gray)
                    }
                }
            }
            .midnightList()
            .navigationTitle("Ещё")
        }
    }

    private func row(_ title: String, _ systemImage: String, _ color: Color) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: systemImage)
                .font(.footnote.weight(.semibold))
                // На главном цвете темы (белый в тёмной, тёмно-синий в светлой) — контрастный значок.
                .foregroundStyle(color == Theme.accent ? Theme.onAccent : Color.white)
                .frame(width: 28, height: 28)
                .background(color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
    }
}

#Preview {
    MoreView()
        .modelContainer(for: AppSchema.models, inMemory: true)
}
