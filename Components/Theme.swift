import SwiftUI

/// Цвета и размеры приложения в одном месте.
enum Theme {
    /// Основной акцентный цвет — спортивный зелёный.
    static let accent = Color(red: 0.25, green: 0.88, blue: 0.56)
    static let background = Color(.systemGroupedBackground)
    static let card = Color(.secondarySystemGroupedBackground)
    static let cornerRadius: CGFloat = 22
    static let padding: CGFloat = 16

    static let calories = Color.orange
    static let protein = Color(red: 0.36, green: 0.62, blue: 1.0)
    static let fat = Color.yellow
    static let carbs = Color.purple
    static let water = Color.cyan
    static let waist = Color.pink
    static let steps = Color.mint
}

/// Карточка: фон, скругление, отступы.
struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(Theme.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
    }
}

extension View {
    /// Оформить содержимое как карточку.
    func card() -> some View {
        modifier(CardModifier())
    }
}
