import CryptoKit
import Foundation
import Security

/// Protects companion note files with an installation-specific Keychain key.
enum PDFCryptoService {
    private static let keyAccount = "notes-encryption-key"
    private static let pinVerifierAccount = "notes-pin-verifier"
    private static let pinAttemptAccount = "notes-pin-attempt-state"
    private static let noteFormat = "com.productivity.docuflow.encrypted-note"
    private static let noteVersion = 1
    private static let associatedData = Data("DocuFlow encrypted note v1".utf8)
    private static let keychainService = Bundle.main.bundleIdentifier ?? "com.productivity.docuflow"

    static func hasPIN() throws -> Bool {
        try readKeychainData(account: pinVerifierAccount) != nil
    }

    static func setPIN(_ pin: String) throws {
        guard isValidPIN(pin) else {
            throw PDFCryptoError.invalidPINFormat
        }

        let key = try encryptionKey()
        let verifier = Data(
            HMAC<SHA256>.authenticationCode(
                for: pinMessage(pin),
                using: key
            )
        )
        try writeKeychainData(verifier, account: pinVerifierAccount)
        try writeKeychainData(
            JSONEncoder().encode(PINAttemptState()),
            account: pinAttemptAccount
        )
    }

    static func verifyPIN(_ pin: String) throws -> PINVerificationResult {
        guard isValidPIN(pin),
              let storedVerifier = try readKeychainData(account: pinVerifierAccount) else {
            return .incorrect
        }

        var attemptState = try readPINAttemptState()
        if let lockedUntil = attemptState.lockedUntil, lockedUntil > Date() {
            return .locked(until: lockedUntil)
        }

        let key = try encryptionKey()
        let candidate = Data(
            HMAC<SHA256>.authenticationCode(
                for: pinMessage(pin),
                using: key
            )
        )
        guard candidate == storedVerifier else {
            attemptState.failures += 1
            if attemptState.failures >= 5 {
                let exponent = min(attemptState.failures - 5, 5)
                let delay = min(15 * 60, 30 * (1 << exponent))
                let lockedUntil = Date().addingTimeInterval(TimeInterval(delay))
                attemptState.lockedUntil = lockedUntil
                try writeKeychainData(
                    JSONEncoder().encode(attemptState),
                    account: pinAttemptAccount
                )
                return .locked(until: lockedUntil)
            }
            try writeKeychainData(
                JSONEncoder().encode(attemptState),
                account: pinAttemptAccount
            )
            return .incorrect
        }

        try writeKeychainData(
            JSONEncoder().encode(PINAttemptState()),
            account: pinAttemptAccount
        )
        return .accepted
    }

    /// Returns a versioned, clearly identified encrypted companion-file payload.
    static func encryptNote(_ note: String) throws -> Data {
        guard !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PDFCryptoError.emptyNote
        }

        let sealedBox = try AES.GCM.seal(
            Data(note.utf8),
            using: encryptionKey(),
            authenticating: associatedData
        )
        guard let combined = sealedBox.combined else {
            throw PDFCryptoError.encryptionFailed
        }

        let envelope = NoteEnvelope(
            format: noteFormat,
            version: noteVersion,
            encryptedPayload: combined
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(envelope)
    }

    static func decryptNote(from data: Data) throws -> String {
        let envelope: NoteEnvelope
        do {
            envelope = try JSONDecoder().decode(NoteEnvelope.self, from: data)
        } catch {
            throw PDFCryptoError.invalidNoteFile
        }

        guard envelope.format == noteFormat else {
            throw PDFCryptoError.invalidNoteFile
        }
        guard envelope.version == noteVersion else {
            throw PDFCryptoError.unsupportedNoteVersion
        }

        let sealedBox: AES.GCM.SealedBox
        do {
            sealedBox = try AES.GCM.SealedBox(combined: envelope.encryptedPayload)
        } catch {
            throw PDFCryptoError.invalidNoteFile
        }

        let cleartext: Data
        do {
            cleartext = try AES.GCM.open(
                sealedBox,
                using: encryptionKey(),
                authenticating: associatedData
            )
        } catch {
            throw PDFCryptoError.authenticationFailed
        }

        guard let note = String(data: cleartext, encoding: .utf8) else {
            throw PDFCryptoError.invalidNoteFile
        }
        return note
    }

    static func isValidPIN(_ pin: String) -> Bool {
        let scalars = Array(pin.unicodeScalars)
        return scalars.count == 6 && scalars.allSatisfy { (48...57).contains($0.value) }
    }

    private static func pinMessage(_ pin: String) -> Data {
        Data("DocuFlow PIN verifier v1:\(pin)".utf8)
    }

    private static func readPINAttemptState() throws -> PINAttemptState {
        guard let data = try readKeychainData(account: pinAttemptAccount) else {
            return PINAttemptState()
        }
        do {
            return try JSONDecoder().decode(PINAttemptState.self, from: data)
        } catch {
            throw PDFCryptoError.invalidPINAttemptState
        }
    }

    private static func encryptionKey() throws -> SymmetricKey {
        if let storedKey = try readKeychainData(account: keyAccount) {
            guard storedKey.count == 32 else {
                throw PDFCryptoError.invalidKeychainKey
            }
            return SymmetricKey(data: storedKey)
        }

        var keyData = Data(repeating: 0, count: 32)
        let randomStatus = keyData.withUnsafeMutableBytes { buffer -> OSStatus in
            guard let baseAddress = buffer.baseAddress else {
                return errSecParam
            }
            return SecRandomCopyBytes(kSecRandomDefault, buffer.count, baseAddress)
        }
        guard randomStatus == errSecSuccess else {
            throw PDFCryptoError.randomGenerationFailed
        }

        do {
            try writeKeychainData(keyData, account: keyAccount)
        } catch PDFCryptoError.keychain(let status) where status == errSecDuplicateItem {
            if let storedKey = try readKeychainData(account: keyAccount), storedKey.count == 32 {
                keyData = storedKey
            } else {
                throw PDFCryptoError.keychain(status)
            }
        }
        return SymmetricKey(data: keyData)
    }

    private static func readKeychainData(account: String) throws -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let data = result as? Data else {
            throw PDFCryptoError.keychain(status)
        }
        return data
    }

    private static func writeKeychainData(_ data: Data, account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account
        ]
        let updates: [String: Any] = [kSecValueData as String: data]

        let updateStatus = SecItemUpdate(query as CFDictionary, updates as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        guard updateStatus == errSecItemNotFound else {
            throw PDFCryptoError.keychain(updateStatus)
        }

        var newItem = query
        newItem[kSecValueData as String] = data
        newItem[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let addStatus = SecItemAdd(newItem as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw PDFCryptoError.keychain(addStatus)
        }
    }
}

private struct NoteEnvelope: Codable {
    let format: String
    let version: Int
    let encryptedPayload: Data
}

private struct PINAttemptState: Codable {
    var failures = 0
    var lockedUntil: Date?
}

enum PINVerificationResult {
    case accepted
    case incorrect
    case locked(until: Date)
}

enum PDFCryptoError: LocalizedError {
    case invalidPINFormat
    case emptyNote
    case encryptionFailed
    case invalidNoteFile
    case unsupportedNoteVersion
    case authenticationFailed
    case invalidKeychainKey
    case randomGenerationFailed
    case invalidPINAttemptState
    case keychain(OSStatus)

    var errorDescription: String? {
        switch self {
        case .invalidPINFormat:
            return "The PIN must contain exactly six digits."
        case .emptyNote:
            return "Enter a note before saving."
        case .encryptionFailed:
            return "The note could not be encrypted."
        case .invalidNoteFile:
            return "This is not a valid DocuFlow note file."
        case .unsupportedNoteVersion:
            return "This note file was created with an unsupported format version."
        case .authenticationFailed:
            return "This note cannot be decrypted with this device's vault key."
        case .invalidKeychainKey:
            return "The saved vault key is invalid. The encrypted notes cannot be opened."
        case .randomGenerationFailed:
            return "A secure encryption key could not be generated."
        case .invalidPINAttemptState:
            return "The secure PIN lockout state could not be read."
        case .keychain(let status):
            return "Secure Keychain storage failed (OSStatus \(status))."
        }
    }
}
