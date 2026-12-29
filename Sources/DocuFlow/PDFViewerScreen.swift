import PDFKit
import SwiftUI
import UIKit

/// Displays a PDF with page navigation, text search, and native sharing.
struct PDFViewerScreen: View {
    let url: URL

    @State private var pdfView: PDFView?
    @State private var pageEntry = "1"
    @State private var searchText = ""
    @State private var isSharing = false
    @State private var alertMessage = ""
    @State private var isShowingAlert = false

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                TextField("Page", text: $pageEntry)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 92)

                Button("Go") {
                    goToPage()
                }
                .buttonStyle(.borderedProminent)

                Spacer()

                if let pageCount = pdfView?.document?.pageCount {
                    Text("\(pageCount) pages")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField("Search in document", text: $searchText)
                    .submitLabel(.search)
                    .onSubmit(searchDocument)
                Button("Find", action: searchDocument)
                    .disabled(searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal)

            PDFKitView(url: url, pdfView: $pdfView)
                .background(Color(uiColor: .secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
        }
        .background(Color(uiColor: .systemBackground))
        .navigationTitle(url.deletingPathExtension().lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    isSharing = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Share PDF")
            }
        }
        .sheet(isPresented: $isSharing) {
            ShareSheet(fileURL: url)
        }
        .alert(isPresented: $isShowingAlert) {
            Alert(
                title: Text("DocuFlow"),
                message: Text(alertMessage),
                dismissButton: .default(Text("OK"))
            )
        }
    }

    private func goToPage() {
        guard let pageNumber = Int(pageEntry),
              let document = pdfView?.document,
              pageNumber > 0,
              pageNumber <= document.pageCount,
              let page = document.page(at: pageNumber - 1) else {
            showError("Enter a page number between 1 and the document's page count.")
            return
        }
        pdfView?.go(to: page)
    }

    private func searchDocument() {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, let document = pdfView?.document else {
            return
        }

        guard let selection = document.findString(query, withOptions: .caseInsensitive).first else {
            showError("No matching text was found in this PDF.")
            return
        }
        pdfView?.go(to: selection)
    }

    private func showError(_ message: String) {
        alertMessage = message
        isShowingAlert = true
    }
}

private struct PDFKitView: UIViewRepresentable {
    let url: URL
    @Binding var pdfView: PDFView?

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = .secondarySystemBackground
        view.document = PDFDocument(url: url)
        DispatchQueue.main.async {
            pdfView = view
        }
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document?.documentURL != url {
            view.document = PDFDocument(url: url)
        }
        view.autoScales = true
    }
}

private struct ShareSheet: UIViewControllerRepresentable {
    let fileURL: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
