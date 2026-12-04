import SwiftUI

extension PaceStatus {
    var color: Color {
        switch self {
        case .onTrack: return Theme.positive
        case .tooSlow: return .yellow
        case .tooFast: return .red
        case .notEnoughData: return .gray
        }
    }
}

/// Плашка «🟢 Цель выполняется».
struct PaceBadge: View {
    let status: PaceStatus

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(status.color)
                .frame(width: 8, height: 8)
            Text(status.title)
                .font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(status.color.opacity(0.15), in: Capsule())
        .foregroundStyle(status.color)
    }
}

#Preview {
    VStack {
        PaceBadge(status: .onTrack)
        PaceBadge(status: .tooSlow)
        PaceBadge(status: .tooFast)
        PaceBadge(status: .notEnoughData)
    }
    .padding()
}
