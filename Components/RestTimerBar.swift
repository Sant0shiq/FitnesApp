import SwiftUI

/// Панель отдыха внизу экрана тренировки: кнопки 60/90/120/180 сек или обратный отсчёт.
struct RestTimerBar: View {
    let timer: RestTimerModel

    var body: some View {
        VStack(spacing: 8) {
            if timer.isRunning {
                HStack(spacing: 12) {
                    Image(systemName: "timer")
                        .foregroundStyle(Theme.accent)
                    Text("Отдых")
                        .font(.subheadline.weight(.medium))
                    Text(RestTimerModel.format(timer.remaining))
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .monospacedDigit()
                    Spacer()
                    Button("+30 с") { timer.add(seconds: 30) }
                        .buttonStyle(.bordered)
                    Button {
                        timer.stop()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Остановить таймер")
                }
                ProgressBar(value: timer.progress, tint: Theme.accent)
            } else {
                HStack(spacing: 8) {
                    if timer.justFinished {
                        Label("Отдых окончен", systemImage: "bell.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                    } else {
                        Label("Отдых", systemImage: "timer")
                            .font(.subheadline.weight(.medium))
                    }
                    Spacer()
                    ForEach(RestTimerModel.presets, id: \.self) { seconds in
                        Button("\(seconds)") {
                            timer.start(seconds: seconds)
                        }
                        .buttonStyle(.bordered)
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .accessibilityLabel("Отдых \(seconds) секунд")
                    }
                }
            }
        }
        .padding(.horizontal, Theme.padding)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

#Preview {
    VStack {
        Spacer()
        RestTimerBar(timer: RestTimerModel())
    }
}
