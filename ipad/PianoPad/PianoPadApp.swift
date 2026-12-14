import SwiftUI

@main
struct PianoPadApp: App {
    var body: some Scene {
        WindowGroup {
            PianoStudioView()
                .preferredColorScheme(.light)
        }
    }
}

