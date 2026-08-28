import SwiftUI

struct ManagerRootView: View {
    @EnvironmentObject private var tabSelection: ManagerTabSelection
    let insertionService: InsertionService

    var body: some View {
        TabView(selection: $tabSelection.value) {
            PromptLibraryView()
                .tabItem {
                    Label("提示词", systemImage: "text.quote")
                }
                .tag(ManagerTab.library)

            SettingsView(insertionService: insertionService)
                .tabItem {
                    Label("设置", systemImage: "gearshape")
                }
                .tag(ManagerTab.settings)
        }
        .padding(.top, 4)
    }
}
