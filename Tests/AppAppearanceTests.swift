import XCTest
import SwiftUI
import UIKit
@testable import FitnessApp

final class AppAppearanceTests: XCTestCase {
    func testDefaultIsDarkAndMapping() {
        XCTAssertEqual(AppAppearance(rawValue: "dark")?.colorScheme, .dark)
        XCTAssertEqual(AppAppearance.light.colorScheme, .light)
        XCTAssertNil(AppAppearance.system.colorScheme)
        XCTAssertNil(AppAppearance(rawValue: "unknown"))
        XCTAssertEqual(AppAppearance.allCases.map(\.title), ["Тёмная", "Светлая", "Как в системе"])
    }

    func testAccentChangesWithStyle() {
        let ui = UIColor(Theme.accent)
        let dark = ui.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        let light = ui.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        var d: CGFloat = 0, l: CGFloat = 0
        dark.getWhite(&d, alpha: nil)
        light.getWhite(&l, alpha: nil)
        XCTAssertGreaterThan(d, 0.9, "в тёмной теме главные кнопки белые")
        XCTAssertLessThan(l, 0.3, "в светлой теме главные кнопки тёмные")
    }
}
