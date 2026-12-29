import PhotosUI
import SwiftUI
import UIKit

/// Presents the system photo picker and returns the selected image.
struct ImagePicker: UIViewControllerRepresentable {
    typealias Completion = (Result<UIImage?, Error>) -> Void

    let completion: Completion

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = 1

        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(completion: completion)
    }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let completion: Completion

        init(completion: @escaping Completion) {
            self.completion = completion
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            guard let provider = results.first?.itemProvider else {
                picker.dismiss(animated: true) {
                    self.completion(.success(nil))
                }
                return
            }

            guard provider.canLoadObject(ofClass: UIImage.self) else {
                picker.dismiss(animated: true) {
                    self.completion(.failure(ImagePickerError.imageUnavailable))
                }
                return
            }

            provider.loadObject(ofClass: UIImage.self) { [completion] object, error in
                DispatchQueue.main.async {
                    picker.dismiss(animated: true) {
                        if let error = error {
                            completion(.failure(error))
                        } else if let image = object as? UIImage {
                            completion(.success(image))
                        } else {
                            completion(.failure(ImagePickerError.imageUnavailable))
                        }
                    }
                }
            }
        }
    }
}

private enum ImagePickerError: LocalizedError {
    case imageUnavailable

    var errorDescription: String? {
        "The selected photo could not be loaded."
    }
}
