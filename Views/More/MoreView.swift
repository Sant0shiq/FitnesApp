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
                        ComingSoonView(title: "Покупки", systemImage: "cart.fill", stage: "после раздела «Питание»")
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
                        ComingSoonView(title: "Фото", systemImage: "camera.fill", stage: "после основных разделов")
                    } label: {
                        row("Фото", "camera.fill", .blue)
                    }
                }

                Section {
                    NavigationLink {
                        BackupsView()
                    } label: {
                        row("Резервные копии", "externaldrive.fill", .teal)
                    }
                    NavigationLink {
                        ComingSoonView(title: "Настройки", systemImage: "gearshape.fill", stage: "после основных разделов")
                    } label: {
                        row("Настройки", "gearshape.fill", .gray)
                    }
                }
            }
            .navigationTitle("Ещё")
        }
    }

    private func row(_ title: String, _ systemImage: String, _ color: Color) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: systemImage)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
    }
}

#Preview {
    MoreView()
        .modelContainer(for: AppSchema.models, inMemory: true)
}
