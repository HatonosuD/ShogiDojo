import SwiftUI
import ShogiCore

@main
struct ShogiDojoApp: App {
    @State private var progress = ProgressStore()
    var body: some Scene {
        WindowGroup {
            RootView().environment(progress).tint(Theme.accent)
                .environment(\.locale, Locale(identifier: "ja_JP"))
        }
    }
}

struct RootView: View {
    @State private var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            Tab("稽古", systemImage: "book.fill", value: 0) { HomeView(tab: $tab) }
            Tab("詰将棋", systemImage: "puzzlepiece.fill", value: 1) { TsumeListView() }
            Tab("対局", systemImage: "square.grid.3x3.fill", value: 2) { PlaySetupView() }
            Tab("用語", systemImage: "character.book.closed.fill.ja", value: 3) { GlossaryView() }
        }
    }
}
