import Foundation
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct PickedFile {
    let data: Data
    let filename: String
}

/// Wraps the system photo picker and returns a selected image.
struct PhotoPicker: UIViewControllerRepresentable {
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
                    self.completion(.failure(PickerError.imageUnavailable))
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
                            completion(.failure(PickerError.imageUnavailable))
                        }
                    }
                }
            }
        }
    }
}

/// Opens selected files as copies and returns their bytes and original filename.
struct FilePicker: UIViewControllerRepresentable {
    typealias Completion = (Result<PickedFile?, Error>) -> Void

    let allowedContentTypes: [UTType]
    let completion: Completion

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: allowedContentTypes,
            asCopy: true
        )
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(completion: completion)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate, UINavigationControllerDelegate {
        private let completion: Completion

        init(completion: @escaping Completion) {
            self.completion = completion
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            completion(.success(nil))
        }

        func documentPicker(
            _ controller: UIDocumentPickerViewController,
            didPickDocumentsAt urls: [URL]
        ) {
            guard let url = urls.first else {
                completion(.success(nil))
                return
            }

            let completion = self.completion
            DispatchQueue.global(qos: .userInitiated).async {
                let hasSecurityScope = url.startAccessingSecurityScopedResource()
                defer {
                    if hasSecurityScope {
                        url.stopAccessingSecurityScopedResource()
                    }
                }

                do {
                    let data = try Data(contentsOf: url, options: .mappedIfSafe)
                    let pickedFile = PickedFile(data: data, filename: url.lastPathComponent)
                    DispatchQueue.main.async {
                        completion(.success(pickedFile))
                    }
                } catch {
                    DispatchQueue.main.async {
                        completion(.failure(error))
                    }
                }
            }
        }
    }
}

/// Renders a selected photo into a single-page PDF.
enum PhotoPDFRenderer {
    static func makePDF(from image: UIImage) -> Data? {
        let size: CGSize
        if let cgImage = image.cgImage {
            size = CGSize(width: cgImage.width, height: cgImage.height)
        } else {
            size = CGSize(
                width: image.size.width * image.scale,
                height: image.size.height * image.scale
            )
        }

        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
            return nil
        }

        let bounds = CGRect(origin: .zero, size: size)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)
        return renderer.pdfData { context in
            context.beginPage()
            image.draw(in: bounds)
        }
    }
}

private enum PickerError: LocalizedError {
    case imageUnavailable

    var errorDescription: String? {
        "The selected photo could not be loaded."
    }
}
