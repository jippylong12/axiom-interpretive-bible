import AIBCore
import SwiftUI

@main
struct AIBBibleApp: App {
    var body: some Scene {
        WindowGroup {
            Text("Axiom Interpretive Bible")
                .font(AIBTheme.scriptureFont())
                .foregroundStyle(AIBTheme.ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AIBTheme.paper.ignoresSafeArea())
        }
    }
}
