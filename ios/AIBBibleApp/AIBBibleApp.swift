import AIBCore
import SwiftUI

@main
struct AIBBibleApp: App {
    @State private var container = AppContainer.liveOrUITest()

    var body: some Scene {
        WindowGroup {
            RootTabView(container: container)
        }
    }
}
