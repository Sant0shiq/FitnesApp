import SwiftUI

private extension Color {
    init(_ rgb: (Double, Double, Double)) { self.init(red: rgb.0, green: rgb.1, blue: rgb.2) }
}

/// Аниме-аватар в своём стиле, нарисованный фигурами (без картинок и ИИ).
/// Украшения зависят от ранга: повязка, куртка, наплечники, плащ, аура.
struct HunterAvatarView: View {
    let style: AvatarStyle
    let rank: HunterRank
    var size: CGFloat = 120

    private func pick(_ palette: [(Double, Double, Double)], _ i: Int) -> Color {
        Color(palette[HunterAvatar.index(i, count: palette.count)])
    }

    var body: some View {
        let s = size
        let skin = pick(AvatarStyle.skinTones, style.skin)
        let hair = pick(AvatarStyle.hairColors, style.hairColor)
        let eyes = pick(AvatarStyle.eyeColors, style.eyeColor)
        let outfit = pick(AvatarStyle.outfits, style.outfit)
        let glow = HunterTheme.rankColor(rank)
        let shoulders = s * style.build.shoulders
        let waist = s * style.build.waist

        ZStack {
            Circle().fill(glow.opacity(rank >= .s ? 0.35 : 0.15))
            Circle().stroke(glow.opacity(0.7), lineWidth: rank >= .s ? 3 : 1.5)

            // Плащ (ранг A+)
            if rank >= .a {
                Torso(top: shoulders * 1.1, bottom: shoulders * 1.25)
                    .fill(glow.opacity(0.55))
                    .frame(width: shoulders * 1.25, height: s * 0.42)
                    .offset(y: s * 0.27)
            }
            // Длинные волосы и хвост — за головой
            if style.hair == .long {
                RoundedRectangle(cornerRadius: s * 0.1).fill(hair)
                    .frame(width: s * 0.38, height: s * 0.36).offset(y: -s * 0.04)
            }
            if style.hair == .ponytail {
                Capsule().fill(hair).frame(width: s * 0.1, height: s * 0.26)
                    .rotationEffect(.degrees(25)).offset(x: s * 0.17, y: -s * 0.08)
            }
            // Тело
            Torso(top: shoulders, bottom: waist)
                .fill(rank >= .c ? outfit : outfit.opacity(0.85))
                .frame(width: max(shoulders, waist), height: s * 0.36)
                .offset(y: s * 0.3)
            if rank >= .c {
                // Ворот куртки
                Torso(top: s * 0.14, bottom: s * 0.04).fill(glow.opacity(0.8))
                    .frame(width: s * 0.14, height: s * 0.14).offset(y: s * 0.19)
            }
            if rank >= .b {
                Capsule().fill(glow).frame(width: s * 0.16, height: s * 0.07).offset(x: -shoulders / 2 + s * 0.06, y: s * 0.14)
                Capsule().fill(glow).frame(width: s * 0.16, height: s * 0.07).offset(x: shoulders / 2 - s * 0.06, y: s * 0.14)
            }
            // Шея и голова
            Rectangle().fill(skin).frame(width: s * 0.09, height: s * 0.08).offset(y: s * 0.11)
            Ellipse().fill(skin).frame(width: s * 0.32, height: s * 0.36).offset(y: -s * 0.08)
            hairTop(hair: hair, s: s)
            if rank >= .d {
                Capsule().fill(glow).frame(width: s * 0.33, height: s * 0.04).offset(y: -s * 0.16)
            }
            // Глаза: крупные, с бликом
            ForEach([-1.0, 1.0], id: \.self) { side in
                ZStack {
                    Ellipse().fill(.white).frame(width: s * 0.075, height: s * 0.085)
                    Ellipse().fill(eyes).frame(width: s * 0.055, height: s * 0.075).offset(y: s * 0.004)
                    Circle().fill(.white).frame(width: s * 0.018).offset(x: -s * 0.01, y: -s * 0.015)
                }
                .offset(x: side * s * 0.07, y: -s * 0.06)
                Capsule().fill(hair).frame(width: s * 0.07, height: s * 0.012)
                    .rotationEffect(.degrees(side * -8))
                    .offset(x: side * s * 0.07, y: -s * 0.115)
            }
            Capsule().fill(Color.black.opacity(0.45)).frame(width: s * 0.05, height: s * 0.01).offset(y: s * 0.03)
        }
        .frame(width: s, height: s)
        .clipShape(Circle())
        .shadow(color: glow.opacity(rank >= .a ? 0.6 : 0.25), radius: rank >= .a ? 12 : 6)
        .accessibilityLabel("Аватар охотника, ранг \(rank.rawValue)")
    }

    @ViewBuilder
    private func hairTop(hair: Color, s: CGFloat) -> some View {
        switch style.hair {
        case .spiky:
            HStack(spacing: -s * 0.03) {
                ForEach(0..<5) { i in
                    Triangle().fill(hair).frame(width: s * 0.09, height: s * (i == 2 ? 0.16 : 0.12))
                }
            }
            .offset(y: -s * 0.26)
            Ellipse().fill(hair).frame(width: s * 0.34, height: s * 0.16).offset(y: -s * 0.21)
        case .short, .long, .ponytail:
            Ellipse().fill(hair).frame(width: s * 0.35, height: s * 0.2).offset(y: -s * 0.21)
            Triangle().fill(hair).frame(width: s * 0.14, height: s * 0.1).rotationEffect(.degrees(180)).offset(x: -s * 0.06, y: -s * 0.13)
        case .buzz:
            Ellipse().fill(hair.opacity(0.55)).frame(width: s * 0.33, height: s * 0.14).offset(y: -s * 0.22)
        }
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.closeSubpath()
        }
    }
}

/// Трапеция корпуса: ширина сверху (плечи) и снизу (талия), по центру рамки.
private struct Torso: Shape {
    let top: CGFloat
    let bottom: CGFloat
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.midX - top / 2, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX + top / 2, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX + bottom / 2, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.midX - bottom / 2, y: rect.maxY))
            p.closeSubpath()
        }
    }
}

/// Конструктор аватара: внешность выбирает сам пользователь.
struct HunterAvatarEditor: View {
    let rank: HunterRank
    let onSave: (AvatarStyle) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var style: AvatarStyle

    init(style: AvatarStyle?, rank: HunterRank, onSave: @escaping (AvatarStyle) -> Void) {
        self.rank = rank
        self.onSave = onSave
        _style = State(initialValue: style ?? AvatarStyle())
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HunterAvatarView(style: style, rank: rank, size: 180)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                } footer: {
                    if let next = HunterAvatar.nextUnlock(after: rank) {
                        Text("На ранге \(next.rank.rawValue) откроется: \(next.item).")
                    } else {
                        Text("Открыто всё: золотая аура ранга S.")
                    }
                }
                Section("Телосложение") {
                    Picker("Телосложение", selection: $style.build) {
                        ForEach(AvatarStyle.Build.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section("Причёска") {
                    Picker("Причёска", selection: $style.hair) {
                        ForEach(AvatarStyle.Hair.allCases) { Text($0.title).tag($0) }
                    }
                    swatches("Цвет волос", AvatarStyle.hairColors, $style.hairColor)
                }
                Section("Лицо и форма") {
                    swatches("Кожа", AvatarStyle.skinTones, $style.skin)
                    swatches("Глаза", AvatarStyle.eyeColors, $style.eyeColor)
                    swatches("Форма", AvatarStyle.outfits, $style.outfit)
                }
            }
            .navigationTitle("Твой аватар")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") { onSave(style); dismiss() }
                }
            }
        }
        .formaColorScheme()
    }

    private func swatches(_ title: String, _ palette: [(Double, Double, Double)], _ value: Binding<Int>) -> some View {
        HStack {
            Text(title)
            Spacer()
            ForEach(palette.indices, id: \.self) { i in
                Button { value.wrappedValue = i } label: {
                    Circle().fill(Color(palette[i]))
                        .frame(width: 26, height: 26)
                        .overlay(Circle().stroke(Theme.accent, lineWidth: value.wrappedValue == i ? 2.5 : 0))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(title) \(i + 1)")
            }
        }
    }
}
