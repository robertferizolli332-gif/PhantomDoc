import SwiftUI
import UIKit

/// Starts DocuFlow with the document library as its root.
@main
struct DocuFlowApp: App {
    init() {
        UITextView.appearance().backgroundColor = .clear
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
