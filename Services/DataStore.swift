import Foundation
import OSLog
import SwiftData
import UIKit

/// Сохранение изменений в базе с понятной реакцией на ошибку.
///
/// Раньше большинство экранов сохраняли через `try? context.save()`: если SwiftData не смог
/// сохранить, ошибка терялась, а экран вёл себя так, будто всё записано.
/// Теперь ошибка пишется в лог и показывается пользователю, а изменения действия откатываются,
/// чтобы повторное нажатие «Сохранить» не создало дубль.
enum DataStore {
    static let logger = Logger(subsystem: "com.fitnessapp.personaltracker", category: "persistence")

    /// Граница транзакции, общая для всех разделов:
    /// 1) сохраняются уже сделанные правки — при ошибке они остаются в контексте, действие не выполняется;
    /// 2) действие и его сохранение — одним шагом; при любой ошибке `rollback()` убирает всё действие.
    static func commit<T>(_ context: ModelContext, action: String, _ change: () throws -> T) throws -> T {
        try save(context, reason: "pending edits before \(action)")
        do {
            let result = try change()
            try save(context, reason: action)
            return result
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Сохраняет несохранённые правки. Ошибка пишется в лог и пробрасывается.
    static func save(_ context: ModelContext, reason: String) throws {
        guard context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            logger.error("Save failed (\(reason, privacy: .public)): \(String(describing: error), privacy: .public)")
            throw error
        }
    }

    /// Выполняет действие и сохраняет его. При ошибке действие откатывается, пользователь видит
    /// сообщение `failure`. Возвращает true, если всё сохранено.
    @discardableResult
    static func perform(
        _ context: ModelContext,
        action: String,
        failure: String,
        _ change: () throws -> Void
    ) -> Bool {
        do {
            try commit(context, action: action, change)
            return true
        } catch {
            SaveErrorPresenter.report(failure)
            return false
        }
    }
}

/// Показывает ошибку сохранения поверх любого экрана, в том числе открытого листа (sheet).
enum SaveErrorPresenter {
    static let title = "Не удалось сохранить"

    static func report(_ message: String) {
        Task { @MainActor in
            present(message)
        }
    }

    @MainActor
    private static func present(_ message: String) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow),
              var top = window.rootViewController else { return }   // нет окна (unit-тесты) — только лог
        while let presented = top.presentedViewController {
            top = presented
        }
        // Уже показана ошибка — вторую не накладываем.
        if let alert = top as? UIAlertController, alert.title == title { return }
        let alert = UIAlertController(
            title: title,
            message: message + " Данные не записаны, попробуйте ещё раз.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "OK", style: .cancel))
        top.present(alert, animated: true)
    }
}
