import SwiftUI
import UniformTypeIdentifiers

/// A PIN-gated editor for visibly separate, locally encrypted companion files.
struct EncryptedNotesView: View {
    @Environment(\.scenePhase) private var scenePhase
    let documents: [LibraryPDF]

    @State private var selectedPDFURL: URL?
    @State private var noteText = ""
    @State private var pinIsConfigured = false
    @State private var isLoading = true
    @State private var isUnlocked = false
    @State private var presentation: NotesPresentation?
    @State private var statusMessage: String?
    @State private var alertMessage = ""
    @State private var isShowingAlert = false

    private var companionURL: URL? {
        selectedPDFURL?.deletingPathExtension().appendingPathExtension("docuflow-note")
    }

    var body: some View {
        NavigationView {
            ZStack {
                notesBackground

                if isLoading {
                    ProgressView("Preparing secure notes…")
                } else if isUnlocked {
                    unlockedContent
                } else {
                    lockedContent
                }
            }
            .navigationTitle("Encrypted Notes")
            .toolbar {
                if isUnlocked {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Menu {
                            Button {
                                presentation = .setPIN
                            } label: {
                                Label("Change PIN", systemImage: "number")
                            }
                            Button {
                                lockVault()
                            } label: {
                                Label("Lock Notes", systemImage: "lock")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .accessibilityLabel("Vault options")
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
        .onAppear(perform: loadPINState)
        .onChange(of: documents.map(\.id)) { updatedIDs in
            if selectedPDFURL == nil {
                selectedPDFURL = documents.first?.url
            } else if let selectedPDFURL, !updatedIDs.contains(selectedPDFURL) {
                self.selectedPDFURL = documents.first?.url
            }
        }
        .onChange(of: selectedPDFURL) { _ in
            if isUnlocked {
                loadCompanionNote()
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active {
                lockVault()
            }
        }
        .sheet(item: $presentation) { route in
            switch route {
            case .setPIN:
                PINEntrySheet(mode: .setup) { pin in
                    presentation = nil
                    configurePIN(pin)
                }
            case .unlock:
                PINEntrySheet(mode: .unlock) { pin in
                    verifyPIN(pin)
                }
            case .importNote:
                FilePicker(
                    allowedContentTypes: [
                        UTType(filenameExtension: "docuflow-note", conformingTo: .data) ?? .data
                    ]
                ) { result in
                    presentation = nil
                    handleImportedNote(result)
                }
            }
        }
        .alert(isPresented: $isShowingAlert) {
            Alert(
                title: Text("Encrypted Notes"),
                message: Text(alertMessage),
                dismissButton: .default(Text("OK"))
            )
        }
    }

    private var lockedContent: some View {
        VStack(spacing: 18) {
            Image(systemName: "lock.shield")
                .font(.system(size: 48, weight: .light))
                .foregroundColor(Color(red: 0.18, green: 0.55, blue: 0.51))
            Text("Your notes stay on this device")
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            Text("A six-digit PIN gates this screen. Note files are encrypted with a random key protected by this device's Keychain.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                presentation = pinIsConfigured ? .unlock : .setPIN
            } label: {
                Label(pinIsConfigured ? "Unlock Notes" : "Set Up PIN", systemImage: "lock.open")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 4)
        }
        .padding(26)
        .frame(maxWidth: 430)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .padding(20)
    }

    private var unlockedContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if documents.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "doc.text")
                            .font(.largeTitle)
                            .foregroundColor(.secondary)
                        Text("No PDFs yet")
                            .font(.headline)
                        Text("Import a PDF in Library before creating a companion note.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 220)
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        sectionLabel("PDF DOCUMENT")
                        Picker("PDF document", selection: $selectedPDFURL) {
                            ForEach(documents) { document in
                                Text(document.title).tag(Optional(document.url))
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            sectionLabel("PRIVATE NOTE")
                            Spacer()
                            Text("\(noteText.count)/10000")
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.secondary)
                        }

                        TextEditor(text: $noteText)
                            .frame(minHeight: 180)
                            .padding(8)
                            .background(Color.primary.opacity(0.04))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                            )
                            .onChange(of: noteText) { newValue in
                                if newValue.count > 10_000 {
                                    noteText = String(newValue.prefix(10_000))
                                }
                            }

                        Text("Saved as a clearly named .docuflow-note companion file. It is not embedded in or hidden inside the PDF.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    HStack(spacing: 10) {
                        Button(action: saveNote) {
                            Label("Save Encrypted Note", systemImage: "lock.doc")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(selectedPDFURL == nil || noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Button {
                            presentation = .importNote
                        } label: {
                            Image(systemName: "square.and.arrow.down")
                                .frame(width: 46, height: 44)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Import encrypted note file")
                    }

                    if let companionURL {
                        VStack(alignment: .leading, spacing: 6) {
                            sectionLabel("COMPANION FILE")
                            Text(companionURL.lastPathComponent)
                                .font(.subheadline.monospaced())
                                .foregroundColor(.primary)
                                .textSelection(.enabled)
                            Text("The Keychain encryption key is device-only; a copied companion file cannot be opened on another device.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                    }
                }

                if let statusMessage {
                    Label(statusMessage, systemImage: "checkmark.circle")
                        .font(.footnote)
                        .foregroundColor(Color(red: 0.12, green: 0.45, blue: 0.34))
                }
            }
            .padding(18)
        }
    }

    private var notesBackground: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()
            LinearGradient(
                colors: [
                    Color(red: 0.18, green: 0.55, blue: 0.51).opacity(0.12),
                    Color.clear,
                    Color.blue.opacity(0.05)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
        }
    }

    private func sectionLabel(_ value: String) -> some View {
        Text(value)
            .font(.caption.weight(.bold))
            .tracking(1.1)
            .foregroundColor(.secondary)
    }

    private func loadPINState() {
        do {
            pinIsConfigured = try PDFCryptoService.hasPIN()
            isLoading = false
            if selectedPDFURL == nil {
                selectedPDFURL = documents.first?.url
            }
        } catch {
            isLoading = false
            showError("Secure storage could not be accessed: \(error.localizedDescription)")
        }
    }

    private func configurePIN(_ pin: String) {
        do {
            try PDFCryptoService.setPIN(pin)
            pinIsConfigured = true
            isUnlocked = true
            statusMessage = "The local vault is ready."
            loadCompanionNote()
        } catch {
            showError("The PIN could not be saved: \(error.localizedDescription)")
        }
    }

    private func verifyPIN(_ pin: String) {
        do {
            switch try PDFCryptoService.verifyPIN(pin) {
            case .accepted:
                presentation = nil
                isUnlocked = true
                statusMessage = nil
                loadCompanionNote()
            case .incorrect:
                presentation = nil
                showError("That PIN is incorrect.")
            case .locked(let until):
                presentation = nil
                let seconds = max(1, Int(ceil(until.timeIntervalSinceNow)))
                showError("Too many incorrect attempts. Try again in \(seconds) seconds.")
            }
        } catch {
            showError("The PIN could not be checked: \(error.localizedDescription)")
        }
    }

    private func lockVault() {
        isUnlocked = false
        noteText = ""
        statusMessage = nil
        presentation = nil
    }

    private func saveNote() {
        guard let companionURL, !noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showError("Choose a PDF and enter a note before saving.")
            return
        }

        do {
            let encryptedFile = try PDFCryptoService.encryptNote(noteText)
            try encryptedFile.write(to: companionURL, options: .atomic)
            statusMessage = "Encrypted companion saved."
        } catch {
            showError("The encrypted note could not be saved: \(error.localizedDescription)")
        }
    }

    private func loadCompanionNote() {
        guard let companionURL,
              FileManager.default.fileExists(atPath: companionURL.path) else {
            noteText = ""
            statusMessage = "No companion note exists for this PDF yet."
            return
        }

        do {
            let data = try Data(contentsOf: companionURL, options: .mappedIfSafe)
            noteText = try PDFCryptoService.decryptNote(from: data)
            statusMessage = "Existing encrypted companion opened."
        } catch {
            noteText = ""
            showError("The companion note could not be opened: \(error.localizedDescription)")
        }
    }

    private func handleImportedNote(_ result: Result<PickedFile?, Error>) {
        switch result {
        case .success(let pickedFile):
            guard let pickedFile else { return }
            do {
                noteText = try PDFCryptoService.decryptNote(from: pickedFile.data)
                statusMessage = "Imported \(pickedFile.filename)."
            } catch {
                showError("The note could not be opened with this device's vault key: \(error.localizedDescription)")
            }
        case .failure(let error):
            showError("The note file could not be read: \(error.localizedDescription)")
        }
    }

    private func showError(_ message: String) {
        alertMessage = message
        isShowingAlert = true
    }
}

private enum NotesPresentation: String, Identifiable {
    case setPIN
    case unlock
    case importNote

    var id: String { rawValue }
}

private enum PINEntryMode: Equatable {
    case setup
    case unlock
}

private struct PINEntrySheet: View {
    @Environment(\.presentationMode) private var presentationMode
    let mode: PINEntryMode
    let onComplete: (String) -> Void

    @State private var currentEntry = ""
    @State private var firstEntry = ""
    @State private var isConfirming = false
    @State private var inlineMessage: String?

    private var title: String {
        if mode == .unlock {
            return "Unlock Encrypted Notes"
        }
        return isConfirming ? "Confirm Your PIN" : "Create a 6-Digit PIN"
    }

    private var prompt: String {
        if mode == .unlock {
            return "Enter your six-digit vault PIN."
        }
        return isConfirming ? "Enter the same six digits again." : "Choose a PIN to gate this device's notes."
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Button("Cancel") {
                    presentationMode.wrappedValue.dismiss()
                }
                Spacer()
                Text(mode == .setup ? "SETUP" : "UNLOCK")
                    .font(.caption.weight(.bold))
                    .tracking(1.4)
                    .foregroundColor(.secondary)
                Spacer()
                Color.clear
                    .frame(width: 52, height: 1)
                    .accessibilityHidden(true)
            }

            Image(systemName: mode == .setup ? "key.horizontal" : "lock.shield")
                .font(.system(size: 34, weight: .light))
                .foregroundColor(Color(red: 0.18, green: 0.55, blue: 0.51))

            Text(title)
                .font(.title2.weight(.semibold))
            Text(prompt)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 14) {
                ForEach(0..<6, id: \.self) { index in
                    Circle()
                        .fill(index < currentEntry.count
                              ? Color(red: 0.18, green: 0.55, blue: 0.51)
                              : Color.secondary.opacity(0.2))
                        .frame(width: 12, height: 12)
                }
            }
            .padding(.vertical, 8)
            .accessibilityLabel("\(currentEntry.count) of 6 digits entered")

            if let inlineMessage {
                Text(inlineMessage)
                    .font(.footnote)
                    .foregroundColor(.red)
            }

            keypad

            Button(mode == .unlock ? "Unlock" : (isConfirming ? "Save PIN" : "Continue")) {
                continueEntry()
            }
            .fontWeight(.semibold)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .buttonStyle(.borderedProminent)
            .disabled(currentEntry.count != 6)
        }
        .padding(24)
        .frame(maxWidth: 420)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28))
        .padding(16)
        .background(Color.black.opacity(0.25).ignoresSafeArea())
    }

    private var keypad: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
            ForEach(1...9, id: \.self) { digit in
                digitButton(digit)
            }

            Color.clear
                .frame(height: 58)
                .accessibilityHidden(true)
            digitButton(0)
            Button {
                if !currentEntry.isEmpty {
                    currentEntry.removeLast()
                }
            } label: {
                Image(systemName: "delete.left")
                    .font(.title3)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete last digit")
        }
    }

    private func digitButton(_ digit: Int) -> some View {
        Button {
            guard currentEntry.count < 6 else { return }
            currentEntry.append(String(digit))
            inlineMessage = nil
        } label: {
            Text(String(digit))
                .font(.system(size: 24, weight: .medium, design: .monospaced))
                .frame(maxWidth: .infinity, minHeight: 58)
                .background(Color.primary.opacity(0.05), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Digit \(digit)")
    }

    private func continueEntry() {
        guard currentEntry.count == 6 else { return }

        if mode == .unlock {
            onComplete(currentEntry)
            return
        }

        if !isConfirming {
            firstEntry = currentEntry
            currentEntry = ""
            isConfirming = true
            inlineMessage = nil
        } else if currentEntry == firstEntry {
            onComplete(firstEntry)
        } else {
            currentEntry = ""
            firstEntry = ""
            isConfirming = false
            inlineMessage = "The PINs didn't match. Start again."
        }
    }
}
