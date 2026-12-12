import SwiftUI

@main
@MainActor
struct PianoPadApp: App {
    @StateObject private var practice = PianoPractice()

    var body: some Scene {
        WindowGroup {
            PianoPadView(practice: practice)
                .preferredColorScheme(.light)
        }
    }
}

