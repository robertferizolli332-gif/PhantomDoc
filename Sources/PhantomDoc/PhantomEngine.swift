import CryptoKit
import CoreGraphics
import Foundation
import UIKit

/// Creates photo PDFs with an encrypted payload appended after the PDF EOF marker.
struct PhantomEngine {
    private static let payloadMarker = Data("PHANTOM_START".utf8)
    private static let pdfEOFMarker = Data("%%EOF".utf8)

    /// Generates a full-page photo PDF and appends the AES-GCM message payload.
    static func createPhantomPDF(image: UIImage, message: String, password: String) -> Data? {
        guard !message.isEmpty, !password.isEmpty else {
            return nil
        }

        let key = makeKey(password: password)
        let encryptedPayload: Data
        do {
            let sealedBox = try AES.GCM.seal(Data(message.utf8), using: key)
            guard let combined = sealedBox.combined else {
                return nil
            }
            encryptedPayload = combined
        } catch {
            return nil
        }

        let pixelSize: CGSize
        if let cgImage = image.cgImage {
            pixelSize = CGSize(width: cgImage.width, height: cgImage.height)
        } else {
            pixelSize = CGSize(
                width: image.size.width * image.scale,
                height: image.size.height * image.scale
            )
        }

        guard pixelSize.width.isFinite,
              pixelSize.height.isFinite,
              pixelSize.width > 0,
              pixelSize.height > 0 else {
            return nil
        }

        let pageBounds = CGRect(origin: .zero, size: pixelSize)
        let renderer = UIGraphicsPDFRenderer(bounds: pageBounds)
        let pdfData = renderer.pdfData { context in
            context.beginPage()
            image.draw(in: pageBounds)
        }

        guard pdfData.range(of: pdfEOFMarker, options: .backwards) != nil else {
            return nil
        }

        var result = pdfData
        result.append(payloadMarker)
        result.append(encryptedPayload)
        return result
    }

    /// Finds and decrypts the trailing payload, returning nil for invalid data or passwords.
    static func extractSecret(password: String, pdfData: Data) -> String? {
        guard !password.isEmpty,
              let markerRange = pdfData.range(of: payloadMarker, options: .backwards),
              markerRange.upperBound < pdfData.endIndex else {
            return nil
        }

        let encryptedPayload = pdfData.subdata(in: markerRange.upperBound..<pdfData.endIndex)
        guard !encryptedPayload.isEmpty,
              let sealedBox = try? AES.GCM.SealedBox(combined: encryptedPayload),
              let cleartext = try? AES.GCM.open(sealedBox, using: makeKey(password: password)) else {
            return nil
        }

        return String(data: cleartext, encoding: .utf8)
    }

    private static func makeKey(password: String) -> SymmetricKey {
        let digest = SHA256.hash(data: Data(password.utf8))
        return SymmetricKey(data: Data(digest))
    }
}
