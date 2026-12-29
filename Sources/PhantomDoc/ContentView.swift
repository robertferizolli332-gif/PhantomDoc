import SwiftUI
import UIKit

/// The create and decrypt workflows for PhantomDoc.
struct ContentView: View {
    @State private var message = ""
    @State private var createPassword = ""
    @State private var decryptPassword = ""
    @State private var selectedImage: UIImage?
    @State private var selectedPDFData: Data?
    @State private var extractedSecret: String?
    @State private var shareURL: URL?
    @State private var activeSheet: ActiveSheet?
    @State private var isGenerating = false
    @State private var isShowingAlert = false
    @State private var alertMessage = ""

    var body: some View {
        TabView {
            createTab
                .tabItem {
                    Label("CREATE", systemImage: "plus.square")
                }

            decryptTab
                .tabItem {
                    Label("DECRYPT", systemImage: "lock.open")
                }
        }
        .accentColor(Color(red: 0.35, green: 0.88, blue: 0.70))
        .preferredColorScheme(.dark)
        .sheet(item: $activeSheet, onDismiss: cleanUpSharedFile) { sheet in
            switch sheet {
            case .imagePicker:
                ImagePicker { result in
                    activeSheet = nil
                    switch result {
                    case .success(let image):
                        if let image = image {
                            selectedImage = image
                        }
                    case .failure(let error):
                        showError("Could not load the selected photo: \(error.localizedDescription)")
                    }
                }
            case .documentPicker:
                DocumentPicker { result in
                    activeSheet = nil
                    switch result {
                    case .success(let data):
                        selectedPDFData = data
                        extractedSecret = nil
                    case .failure(let error):
                        showError("Could not read the selected PDF: \(error.localizedDescription)")
                    }
                }
            case .share:
                if let shareURL = shareURL {
                    ShareSheet(fileURL: shareURL)
                } else {
                    EmptyView()
                }
            }
        }
        .alert(isPresented: $isShowingAlert) {
            Alert(
                title: Text("PhantomDoc"),
                message: Text(alertMessage),
                dismissButton: .default(Text("OK"))
            )
        }
    }

    private var createTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header(
                    eyebrow: "SECURE DOCUMENT STUDIO",
                    title: "Create a Phantom",
                    subtitle: "Hide an encrypted message inside an ordinary-looking photo PDF."
                )

                VStack(alignment: .leading, spacing: 12) {
                    fieldLabel("SECRET MESSAGE")
                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.white.opacity(0.06))
                        if message.isEmpty {
                            Text("Write the message to conceal…")
                                .foregroundColor(.white.opacity(0.35))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 16)
                        }
                        TextEditor(text: $message)
                            .foregroundColor(.white)
                            .padding(6)
                            .frame(minHeight: 150)
                    }
                    .frame(minHeight: 150)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.white.opacity(0.10), lineWidth: 1)
                    )

                    fieldLabel("ENCRYPTION PASSWORD")
                    SecureField("Enter a strong password", text: $createPassword)
                        .textFieldStyle(PhantomTextFieldStyle())

                    fieldLabel("COVER PHOTO")
                    Button {
                        activeSheet = .imagePicker
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: selectedImage == nil ? "photo.badge.plus" : "checkmark")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(accentColor)
                            Text(selectedImage == nil ? "Select Photo" : "Photo Selected")
                                .fontWeight(.semibold)
                                .foregroundColor(.white)
                            Spacer()
                            if selectedImage == nil {
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(.white.opacity(0.4))
                            }
                        }
                        .padding(14)
                        .background(Color.white.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.white.opacity(0.10), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)

                    if let image = selectedImage {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 190)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
                            )
                    }
                }
                .padding(18)
                .background(panelColor)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )

                Button(action: createPDF) {
                    HStack(spacing: 10) {
                        if isGenerating {
                            ProgressView()
                                .tint(Color.black)
                        } else {
                            Image(systemName: "doc.badge.plus")
                        }
                        Text(isGenerating ? "Preparing PDF…" : "Generate Phantom PDF")
                            .fontWeight(.bold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .foregroundColor(Color(red: 0.04, green: 0.10, blue: 0.09))
                    .background(accentColor)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .disabled(!canGenerate || isGenerating)
                .opacity(canGenerate && !isGenerating ? 1 : 0.5)

                footerNote
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 28)
        }
        .background(backgroundColor.ignoresSafeArea())
    }

    private var decryptTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header(
                    eyebrow: "SECURE DOCUMENT READER",
                    title: "Extract a Secret",
                    subtitle: "Open a Phantom PDF and decrypt its concealed message."
                )

                VStack(alignment: .leading, spacing: 14) {
                    fieldLabel("PHANTOM PDF")
                    Button {
                        activeSheet = .documentPicker
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: selectedPDFData == nil ? "doc.badge.arrow.up" : "doc.text")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(accentColor)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(selectedPDFData == nil ? "Choose a PDF file" : "PDF ready to decrypt")
                                    .fontWeight(.semibold)
                                    .foregroundColor(.white)
                                if let data = selectedPDFData {
                                    Text(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file))
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.45))
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundColor(.white.opacity(0.4))
                        }
                        .padding(14)
                        .background(Color.white.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.white.opacity(0.10), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)

                    fieldLabel("DECRYPTION PASSWORD")
                    SecureField("Enter the password used to create it", text: $decryptPassword)
                        .textFieldStyle(PhantomTextFieldStyle())
                }
                .padding(18)
                .background(panelColor)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )

                Button(action: extractSecret) {
                    HStack(spacing: 10) {
                        Image(systemName: "lock.open")
                        Text("Extract Secret")
                            .fontWeight(.bold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .foregroundColor(Color(red: 0.04, green: 0.10, blue: 0.09))
                    .background(accentColor)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .disabled(selectedPDFData == nil || decryptPassword.isEmpty)
                .opacity(selectedPDFData != nil && !decryptPassword.isEmpty ? 1 : 0.5)

                if let extractedSecret = extractedSecret {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.shield.fill")
                                .foregroundColor(accentColor)
                            fieldLabel("DECRYPTED MESSAGE")
                        }
                        Text(extractedSecret)
                            .font(.body)
                            .foregroundColor(.white)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(18)
                    .background(panelColor)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18)
                            .stroke(accentColor.opacity(0.35), lineWidth: 1)
                    )
                }

                footerNote
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 28)
        }
        .background(backgroundColor.ignoresSafeArea())
    }

    private var canGenerate: Bool {
        !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !createPassword.isEmpty
            && selectedImage != nil
    }

    private var backgroundColor: Color {
        Color(red: 0.035, green: 0.045, blue: 0.06)
    }

    private var panelColor: Color {
        Color(red: 0.075, green: 0.09, blue: 0.11)
    }

    private var accentColor: Color {
        Color(red: 0.35, green: 0.88, blue: 0.70)
    }

    private var footerNote: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.fill")
                .font(.caption)
            Text("Encryption happens locally on this device.")
                .font(.caption)
        }
        .foregroundColor(.white.opacity(0.4))
        .frame(maxWidth: .infinity)
        .padding(.top, 2)
    }

    private func header(eyebrow: String, title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle()
                    .fill(accentColor)
                    .frame(width: 7, height: 7)
                Text(eyebrow)
                    .font(.caption.weight(.bold))
                    .tracking(1.5)
                    .foregroundColor(accentColor)
            }
            Text(title)
                .font(.system(size: 31, weight: .bold, design: .rounded))
                .foregroundColor(.white)
            Text(subtitle)
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .tracking(1.2)
            .foregroundColor(.white.opacity(0.58))
    }

    private func createPDF() {
        guard let image = selectedImage, canGenerate else {
            return
        }

        let message = message
        let password = createPassword
        isGenerating = true
        DispatchQueue.global(qos: .userInitiated).async {
            guard let pdfData = PhantomEngine.createPhantomPDF(
                image: image,
                message: message,
                password: password
            ) else {
                DispatchQueue.main.async {
                    isGenerating = false
                    showError("The PDF could not be created. Check the image and try again.")
                }
                return
            }

            let fileURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("PhantomDoc-\(UUID().uuidString)")
                .appendingPathExtension("pdf")

            do {
                try pdfData.write(to: fileURL, options: .atomic)
                DispatchQueue.main.async {
                    isGenerating = false
                    shareURL = fileURL
                    activeSheet = .share
                }
            } catch {
                DispatchQueue.main.async {
                    isGenerating = false
                    showError("The PDF could not be saved for sharing: \(error.localizedDescription)")
                }
            }
        }
    }

    private func extractSecret() {
        guard let pdfData = selectedPDFData, !decryptPassword.isEmpty else {
            return
        }

        guard let secret = PhantomEngine.extractSecret(password: decryptPassword, pdfData: pdfData) else {
            extractedSecret = nil
            showError("No secret was found, or the password is incorrect.")
            return
        }

        extractedSecret = secret
    }

    private func showError(_ message: String) {
        alertMessage = message
        isShowingAlert = true
    }

    private func cleanUpSharedFile() {
        if let shareURL = shareURL {
            if FileManager.default.fileExists(atPath: shareURL.path) {
                do {
                    try FileManager.default.removeItem(at: shareURL)
                } catch {
                    showError("The shared PDF could not be removed from temporary storage.")
                }
            }
            self.shareURL = nil
        }
    }
}

private enum ActiveSheet: String, Identifiable {
    case imagePicker
    case documentPicker
    case share

    var id: String { rawValue }
}

private struct PhantomTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .padding(14)
            .background(Color.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.white.opacity(0.10), lineWidth: 1)
            )
    }
}
