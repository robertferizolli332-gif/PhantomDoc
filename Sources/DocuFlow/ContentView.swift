import PDFKit
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct LibraryPDF: Identifiable, Hashable {
    let url: URL

    var id: URL { url }
    var title: String { url.deletingPathExtension().lastPathComponent }
}

/// The PDF library, import actions, and protected notes tab.
struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var documents: [LibraryPDF] = []
    @State private var searchText = ""
    @State private var activePicker: LibraryPicker?
    @State private var isWorking = false
    @State private var isPrivacyCoverVisible = false
    @State private var alertMessage = ""
    @State private var isShowingAlert = false

    private var filteredDocuments: [LibraryPDF] {
        guard !searchText.isEmpty else { return documents }
        return documents.filter { $0.title.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        TabView {
            libraryTab
                .tabItem {
                    Label("Library", systemImage: "doc.text")
                }

            EncryptedNotesView(documents: documents)
                .tabItem {
                    Label("Encrypted Notes", systemImage: "lock.shield")
                }
        }
        .tint(Color(red: 0.18, green: 0.55, blue: 0.51))
        .onAppear(perform: refreshLibrary)
        .onChange(of: scenePhase) { phase in
            isPrivacyCoverVisible = phase != .active
        }
        .overlay {
            if isPrivacyCoverVisible {
                ZStack {
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .ignoresSafeArea()
                    Label("DocuFlow is locked", systemImage: "lock.fill")
                        .font(.headline)
                        .padding(20)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                }
            }
        }
        .sheet(item: $activePicker) { picker in
            switch picker {
            case .pdf:
                FilePicker(allowedContentTypes: [.pdf]) { result in
                    activePicker = nil
                    switch result {
                    case .success(let pickedFile):
                        if let pickedFile = pickedFile {
                            importPDF(pickedFile)
                        }
                    case .failure(let error):
                        showError("The PDF could not be opened: \(error.localizedDescription)")
                    }
                }
            case .photo:
                PhotoPicker { result in
                    activePicker = nil
                    switch result {
                    case .success(let image):
                        if let image = image {
                            createPDF(from: image)
                        }
                    case .failure(let error):
                        showError("The selected photo could not be loaded: \(error.localizedDescription)")
                    }
                }
            }
        }
        .alert(isPresented: $isShowingAlert) {
            Alert(
                title: Text("DocuFlow"),
                message: Text(alertMessage),
                dismissButton: .default(Text("OK"))
            )
        }
    }

    private var libraryTab: some View {
        NavigationView {
            ZStack {
                libraryBackground

                VStack(spacing: 16) {
                    if documents.isEmpty {
                        emptyLibrary
                    } else if filteredDocuments.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "magnifyingglass")
                                .font(.largeTitle)
                                .foregroundColor(.secondary)
                            Text("No matching PDFs")
                                .font(.headline)
                            Text("Try a different title.")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 12) {
                                ForEach(filteredDocuments) { document in
                                    NavigationLink(destination: PDFViewerScreen(url: document.url)) {
                                        documentRow(document)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                        }
                    }

                    if isWorking {
                        ProgressView("Preparing document…")
                            .padding(.bottom, 12)
                    }
                }
            }
            .navigationTitle("Documents")
            .searchable(text: $searchText, prompt: "Search your PDFs")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button {
                            activePicker = .pdf
                        } label: {
                            Label("Import PDF", systemImage: "doc.badge.plus")
                        }

                        Button {
                            activePicker = .photo
                        } label: {
                            Label("Create PDF from Photo", systemImage: "camera")
                        }
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                    .accessibilityLabel("Add document")
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private var libraryBackground: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()
            LinearGradient(
                colors: [
                    Color(red: 0.18, green: 0.55, blue: 0.51).opacity(0.13),
                    Color.clear,
                    Color.purple.opacity(0.05)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
        }
    }

    private var emptyLibrary: some View {
        VStack(spacing: 14) {
            Image(systemName: "doc.text.viewfinder")
                .font(.system(size: 42, weight: .light))
                .foregroundColor(Color(red: 0.18, green: 0.55, blue: 0.51))
            Text("Your documents, in one place")
                .font(.title3.weight(.semibold))
            Text("Import a PDF or create one from a photo to get started.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 10) {
                Button("Import PDF") {
                    activePicker = .pdf
                }
                .buttonStyle(.borderedProminent)

                Button("Scan Photo") {
                    activePicker = .photo
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, 4)
        }
        .padding(26)
        .frame(maxWidth: 420)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .padding(20)
    }

    private func documentRow(_ document: LibraryPDF) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "doc.richtext")
                .font(.system(size: 22))
                .foregroundColor(Color(red: 0.18, green: 0.55, blue: 0.51))
                .frame(width: 48, height: 48)
                .background(Color(red: 0.18, green: 0.55, blue: 0.51).opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 14))

            VStack(alignment: .leading, spacing: 4) {
                Text(document.title)
                    .font(.headline)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text("PDF document")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundColor(.secondary.opacity(0.65))
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.primary.opacity(0.07), lineWidth: 1)
        )
    }

    private func refreshLibrary() {
        do {
            let directory = try documentsDirectory()
            let urls = try FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
            documents = urls
                .filter { $0.pathExtension.lowercased() == "pdf" }
                .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
                .map(LibraryPDF.init(url:))
        } catch {
            showError("The document library could not be loaded: \(error.localizedDescription)")
        }
    }

    private func importPDF(_ pickedFile: PickedFile) {
        let data = pickedFile.data
        let filename = pickedFile.filename
        isWorking = true

        DispatchQueue.global(qos: .userInitiated).async {
            guard PDFDocument(data: data) != nil else {
                DispatchQueue.main.async {
                    isWorking = false
                    showError("The selected file is not a readable PDF.")
                }
                return
            }

            do {
                let destination = try uniqueDocumentURL(for: filename, fileExtension: "pdf")
                try data.write(to: destination, options: .atomic)
                DispatchQueue.main.async {
                    isWorking = false
                    refreshLibrary()
                }
            } catch {
                DispatchQueue.main.async {
                    isWorking = false
                    showError("The PDF could not be saved: \(error.localizedDescription)")
                }
            }
        }
    }

    private func createPDF(from image: UIImage) {
        isWorking = true
        DispatchQueue.global(qos: .userInitiated).async {
            guard let data = PhotoPDFRenderer.makePDF(from: image) else {
                DispatchQueue.main.async {
                    isWorking = false
                    showError("The selected photo could not be converted to PDF.")
                }
                return
            }

            do {
                let filename = "Scan-\(UUID().uuidString).pdf"
                let destination = try uniqueDocumentURL(for: filename, fileExtension: "pdf")
                try data.write(to: destination, options: .atomic)
                DispatchQueue.main.async {
                    isWorking = false
                    refreshLibrary()
                }
            } catch {
                DispatchQueue.main.async {
                    isWorking = false
                    showError("The scanned PDF could not be saved: \(error.localizedDescription)")
                }
            }
        }
    }

    private func documentsDirectory() throws -> URL {
        guard let directory = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first else {
            throw LibraryError.documentsDirectoryUnavailable
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func uniqueDocumentURL(for filename: String, fileExtension: String) throws -> URL {
        let directory = try documentsDirectory()
        let safeName = URL(fileURLWithPath: filename).lastPathComponent
        let baseName = URL(fileURLWithPath: safeName).deletingPathExtension().lastPathComponent
        var destination = directory
            .appendingPathComponent(baseName)
            .appendingPathExtension(fileExtension)

        if FileManager.default.fileExists(atPath: destination.path) {
            destination = directory
                .appendingPathComponent("\(baseName)-\(UUID().uuidString.prefix(8))")
                .appendingPathExtension(fileExtension)
        }
        return destination
    }

    private func showError(_ message: String) {
        alertMessage = message
        isShowingAlert = true
    }
}

private enum LibraryPicker: String, Identifiable {
    case pdf
    case photo

    var id: String { rawValue }
}

private enum LibraryError: LocalizedError {
    case documentsDirectoryUnavailable

    var errorDescription: String? {
        "The app's documents folder is unavailable."
    }
}
