import SwiftUI
import UIKit

/// Съёмка фото прогресса камерой iPhone. Снимок сразу уходит в экран «Новое фото»
/// (ракурс и дата), в галерею не сохраняется — фото остаются только в приложении.
/// ghost — прошлое фото того же ракурса полупрозрачно поверх видоискателя, чтобы встать так же.
struct CameraPicker: UIViewControllerRepresentable {
    var ghost: UIImage?
    var onCapture: (Data) -> Void
    var onCancel: () -> Void

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        if let ghost {
            let overlay = UIImageView(image: ghost)
            overlay.contentMode = .scaleAspectFit
            overlay.alpha = 0.3
            overlay.isUserInteractionEnabled = false
            // Видоискатель — верхняя часть экрана, кнопки камеры — внизу.
            let bounds = UIScreen.main.bounds
            overlay.frame = CGRect(x: 0, y: 90, width: bounds.width, height: bounds.width * 4 / 3)
            picker.cameraOverlayView = overlay
        }
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker

        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage, let data = image.jpegData(compressionQuality: 0.9) {
                parent.onCapture(data)
            } else {
                parent.onCancel()
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onCancel()
        }
    }
}
