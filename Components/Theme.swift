import SwiftUI
import UIKit

/// Цвета и размеры приложения в одном месте.
/// Тема 2.0: фон «Midnight» (глубокий тёмно-синий), карточки из матового стекла,
/// главные кнопки белые. Зелёный остаётся только для мелких отметок «стало лучше».
enum Theme {
    /// Основной цвет элементов управления: почти белый (кнопки, переключатели, ссылки).
    static let accent = Color(red: 0.96, green: 0.97, blue: 1.0)
    /// Отметки «цель выполнена», «подход сделан», снижение веса.
    static let positive = Color(red: 0.25, green: 0.88, blue: 0.56)

    /// Однотонный фон Midnight (там, где градиент не нужен).
    static let background = Color(red: 0.07, green: 0.10, blue: 0.17)
    /// Верх и низ градиента Midnight.
    static let midnightTop = Color(red: 0.13, green: 0.19, blue: 0.31)
    static let midnightBottom = Color(red: 0.04, green: 0.055, blue: 0.094)

    /// Заливка стеклянной карточки поверх размытия.
    static let card = Color.white.opacity(0.06)
    /// Тонкая светлая граница стекла.
    static let glassStroke = Color.white.opacity(0.13)
    /// Текст на белой кнопке.
    static let onAccent = Color(red: 0.055, green: 0.075, blue: 0.125)

    static let cornerRadius: CGFloat = 22
    static let padding: CGFloat = 16

    static let calories = Color.orange
    static let protein = Color(red: 0.44, green: 0.66, blue: 1.0)
    static let fat = Color(red: 0.95, green: 0.79, blue: 0.30)
    static let carbs = Color(red: 0.71, green: 0.55, blue: 1.0)
    static let water = Color(red: 0.31, green: 0.82, blue: 0.91)
    static let waist = Color.pink
    static let steps = Color.mint

    /// Нижняя панель вкладок и панели навигации — полупрозрачное стекло поверх фона.
    /// Вызывается один раз при старте приложения.
    static func applyBarAppearance() {
        let tab = UITabBarAppearance()
        tab.configureWithTransparentBackground()
        tab.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        tab.backgroundColor = UIColor(red: 0.055, green: 0.08, blue: 0.13, alpha: 0.55)
        tab.shadowColor = UIColor.white.withAlphaComponent(0.08)
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab

        // Панель навигации: прозрачная над фоном Midnight, при прокрутке — стекло.
        let edge = UINavigationBarAppearance()
        edge.configureWithTransparentBackground()
        let standard = UINavigationBarAppearance()
        standard.configureWithTransparentBackground()
        standard.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        standard.backgroundColor = UIColor(red: 0.055, green: 0.08, blue: 0.13, alpha: 0.45)
        UINavigationBar.appearance().scrollEdgeAppearance = edge
        UINavigationBar.appearance().standardAppearance = standard
        UINavigationBar.appearance().compactAppearance = standard
    }
}

/// Фон Midnight: мягкий градиент сверху вниз, под стеклом он даёт глубину.
struct MidnightBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Theme.midnightTop, Theme.background, Theme.midnightBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Theme.midnightTop.opacity(0.6), .clear],
                center: .topLeading,
                startRadius: 0,
                endRadius: 420
            )
        }
        .ignoresSafeArea()
    }
}

/// Стеклянная подложка: размытие, лёгкая заливка, тонкая граница и блик сверху.
struct GlassBackground: ViewModifier {
    var cornerRadius: CGFloat = Theme.cornerRadius

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return content
            .background(.ultraThinMaterial, in: shape)
            .background(Theme.card, in: shape)
            .overlay(shape.strokeBorder(Theme.glassStroke, lineWidth: 1))
            .overlay(alignment: .top) {
                shape
                    .strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(0.18), .clear], startPoint: .top, endPoint: .center),
                        lineWidth: 1
                    )
                    .allowsHitTesting(false)
            }
    }
}

/// Карточка: стекло, скругление, отступы.
struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(Theme.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(GlassBackground())
    }
}

/// Главная кнопка: белая, тёмный текст.
struct FormaPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.onAccent)
            .padding(.vertical, 14)
            .padding(.horizontal, 18)
            .frame(minHeight: 50)
            .background(Theme.accent.opacity(isEnabled ? 1 : 0.35), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

/// Второстепенная кнопка: стекло, белый текст.
struct FormaGlassButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.primary)
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
            .modifier(GlassBackground(cornerRadius: 16))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

extension ButtonStyle where Self == FormaPrimaryButtonStyle {
    /// Белая главная кнопка темы 2.0.
    static var formaPrimary: FormaPrimaryButtonStyle { FormaPrimaryButtonStyle() }
}

extension ButtonStyle where Self == FormaGlassButtonStyle {
    /// Стеклянная второстепенная кнопка темы 2.0.
    static var formaGlass: FormaGlassButtonStyle { FormaGlassButtonStyle() }
}

extension View {
    /// Список или форма на фоне Midnight: системная серая подложка убирается, строки остаются читаемыми.
    func midnightList() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(MidnightBackground())
    }

    /// Оформить содержимое как карточку.
    func card() -> some View {
        modifier(CardModifier())
    }

    /// Стеклянная подложка без отступов.
    func glassCard(cornerRadius: CGFloat = Theme.cornerRadius) -> some View {
        modifier(GlassBackground(cornerRadius: cornerRadius))
    }
}
