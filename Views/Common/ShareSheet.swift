import SwiftUI
import UIKit

/// Системное меню «Поделиться» для готового файла: сохранить в Файлы, отправить в мессенджер, распечатать.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Файл, который нужно показать в меню «Поделиться».
struct SharedFile: Identifiable {
    let url: URL
    var id: URL { url }
}
