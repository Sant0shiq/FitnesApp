import SwiftUI

extension View {
    /// Подтверждение удаления по свайпу. Пока `pending` не nil, показывается вопрос;
    /// записи удаляются только после «Удалить», «Отмена» ничего не меняет.
    /// В `pending` кладутся сами записи (не номера строк), поэтому удаляется ровно то, что смахнули.
    func confirmDeletion<Item>(
        _ pending: Binding<[Item]?>,
        title: String,
        message: String = "Запись будет удалена без возможности восстановления.",
        perform: @escaping ([Item]) -> Void
    ) -> some View {
        confirmationDialog(
            title,
            isPresented: Binding(
                get: { pending.wrappedValue != nil },
                set: { if !$0 { pending.wrappedValue = nil } }
            ),
            titleVisibility: .visible,
            presenting: pending.wrappedValue
        ) { items in
            Button("Удалить", role: .destructive) {
                perform(items)
                pending.wrappedValue = nil
            }
            Button("Отмена", role: .cancel) {
                pending.wrappedValue = nil
            }
        } message: { _ in
            Text(message)
        }
    }
}
