import SwiftUI

/// Экран «Техника выполнения»: движение по кадрам, схема мышц и подсказки.
struct ExerciseTechniqueView: View {
    let content: TechniqueContent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        List {
            if content.hasFrames {
                Section {
                    frames
                        .frame(maxWidth: .infinity)
                        .frame(height: 260)
                        .accessibilityElement()
                        .accessibilityLabel("Рисунок движения: \(content.title)")
                        .accessibilityIdentifier("technique-frames")
                }
            }

            Section("Какие мышцы работают") {
                Image(content.muscleImageName)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .frame(maxHeight: 320)
                    .accessibilityHidden(true)
                MuscleLegendRow(color: .red, title: "Работают", muscles: content.primaryMuscles)
                if !content.secondaryMuscles.isEmpty {
                    MuscleLegendRow(color: .orange, title: "Помогают", muscles: content.secondaryMuscles)
                }
            }

            if !content.cues.isEmpty {
                Section("Как делать") {
                    ForEach(Array(content.cues.enumerated()), id: \.offset) { index, cue in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(index + 1)")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.secondary)
                            Text(cue)
                        }
                    }
                }
            }

            Section {
                if content.hasFrames {
                    Text(TechniqueGuide.drawingsCredit)
                } else {
                    Text("Для своего упражнения показана схема мышц его группы.")
                }
                Text(TechniqueGuide.bodyMapCredit)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .midnightList()
        .navigationTitle(content.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var frames: some View {
        if reduceMotion {
            // Без анимации: кадры рядом, по порядку.
            HStack(spacing: 8) {
                ForEach(content.frameNames, id: \.self) { name in
                    frameImage(name)
                }
            }
        } else {
            TimelineView(.periodic(from: .now, by: 0.9)) { context in
                let loop = content.loop
                let index = Int(context.date.timeIntervalSinceReferenceDate / 0.9) % max(loop.count, 1)
                let current = loop.isEmpty ? "" : loop[index]
                // Все кадры лежат друг на друге, виден один: смена — плавным наплывом.
                ZStack {
                    ForEach(content.frameNames, id: \.self) { name in
                        frameImage(name)
                            .opacity(name == current ? 1 : 0)
                    }
                }
                .animation(.easeInOut(duration: 0.35), value: current)
            }
        }
    }

    private func frameImage(_ name: String) -> some View {
        Image(name)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .foregroundStyle(.primary)
    }
}

private struct MuscleLegendRow: View {
    let color: Color
    let title: String
    let muscles: [String]

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(muscles.joined(separator: ", "))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Строка «Техника выполнения» в тренировке. Ничего не показывает, если показывать нечего.
struct ExerciseTechniqueLink: View {
    let exerciseKey: String
    let exerciseName: String
    let muscleGroup: String

    var body: some View {
        if let content = TechniqueGuide.content(key: exerciseKey, name: exerciseName, muscleGroup: muscleGroup) {
            NavigationLink {
                ExerciseTechniqueView(content: content)
            } label: {
                Label("Техника выполнения", systemImage: "figure.strengthtraining.traditional")
                    .font(.subheadline)
            }
            .accessibilityIdentifier("exercise-technique-\(exerciseKey)")
        }
    }
}

/// «Источники»: авторы рисунков и данных, которые требуют указания по лицензии.
struct SourcesView: View {
    var body: some View {
        List {
            Section("Техника упражнений") {
                SourceRow(title: "Workout Guide", detail: "Рисунки упражнений. Bryl Lim, на основе Everkinetic. Лицензия CC BY-SA 4.0.", url: "https://github.com/bryllim/workout-guide")
                SourceRow(title: "Everkinetic", detail: "Исходные рисунки поз. Лицензия CC BY-SA 4.0.", url: "https://github.com/everkinetic/data")
                SourceRow(title: "react-native-body-highlighter", detail: "Контуры мышц для схемы. ELABBASSI Hicham. Лицензия MIT.", url: "https://www.npmjs.com/package/react-native-body-highlighter")
            }
            Section("Питание") {
                SourceRow(title: "Open Food Facts", detail: "Поиск продуктов по штрихкоду. Открытая база данных (ODbL).", url: "https://world.openfoodfacts.org")
            }
            Section("Тексты лицензий") {
                Text("CC BY-SA 4.0: https://creativecommons.org/licenses/by-sa/4.0/")
                DisclosureGroup("MIT: react-native-body-highlighter") {
                    Text(Self.bodyHighlighterLicense)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .midnightList()
        .navigationTitle("Источники")
    }

    static let bodyHighlighterLicense = """
MIT License

Copyright (c) 2022 ELABBASSI Hicham

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
"""
}

private struct SourceRow: View {
    let title: String
    let detail: String
    let url: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let link = URL(string: url) {
                Link(title, destination: link)
                    .font(.body.weight(.semibold))
            } else {
                Text(title).font(.body.weight(.semibold))
            }
            Text(detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
