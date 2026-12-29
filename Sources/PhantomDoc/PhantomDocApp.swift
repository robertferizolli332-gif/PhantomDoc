import SwiftUI
import UIKit

/// The application entry point.
@main
struct PhantomDocApp: App {
    init() {
        UITextView.appearance().backgroundColor = .clear
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
