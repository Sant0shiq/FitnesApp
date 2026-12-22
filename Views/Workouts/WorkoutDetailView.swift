import SwiftUI
import SwiftData

/// Прошлая тренировка: упражнения и все подходы (только просмотр, правка — кнопкой «Изменить»).
struct WorkoutDetailView: View {
    let workout: Workout

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Fmt.longDay(workout.date).capitalized)
                        .font(.headline)
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            ForEach(workout.orderedExercises) { item in
                Section {
                    if item.completedSets.isEmpty {
                        Text("Подходов нет")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(item.completedSets) { set in
                            HStack {
                                Text("\(set.setNumber)")
                                    .font(.subheadline.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 22, alignment: .leading)
                                Text(Fmt.setLine(weight: set.weight, reps: set.reps, rir: set.rir, unit: item.unit))
                                    .font(.body.monospacedDigit())
                            }
                        }
                    }
                    if ProgressionAdvisor.reachedTop(item) {
                        Label(ProgressionAdvisor.hintText, systemImage: "arrow.up.circle.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.green)
                    }
                    ExerciseHistoryLink(item: item)
                } header: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.exerciseName)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text("Цель: \(item.targetText) · \(item.muscleGroup)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .textCase(nil)
                }
            }

            if !workout.notes.isEmpty {
                Section("Заметка") {
                    Text(workout.notes)
                }
            }
        }
        .midnightList()
        .navigationTitle(workout.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink("Изменить") {
                    WorkoutSessionView(workout: workout)
                }
            }
        }
    }

    private var summary: String {
        var parts = ["Начало \(workout.date.formatted(date: .omitted, time: .shortened))"]
        if let minutes = workout.durationMinutes {
            parts.append("\(minutes) мин")
        }
        parts.append("подходов: \(workout.completedSetsCount)")
        return parts.joined(separator: " · ")
    }
}
