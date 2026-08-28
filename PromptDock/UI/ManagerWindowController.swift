import AppKit
import SwiftUI

enum ManagerTab: Hashable {
    case library
    case settings
}

final class ManagerWindowController: NSWindowController {
    private let tabSelection: ManagerTabSelection

    var selectedTab: ManagerTab {
        get { tabSelection.value }
        set { tabSelection.value = newValue }
    }

    init(store: PromptStore, preferences: AppPreferences, insertionService: InsertionService) {
        let tabSelection = ManagerTabSelection()
        self.tabSelection = tabSelection
        let rootView = ManagerRootView(insertionService: insertionService)
            .environmentObject(store)
            .environmentObject(preferences)
            .environmentObject(tabSelection)
        let hostingController = NSHostingController(rootView: rootView)
        let window = NSWindow(contentViewController: hostingController)
        window.title = "PromptDock"
        window.setContentSize(NSSize(width: 1_040, height: 680))
        window.minSize = NSSize(width: 820, height: 560)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.center()
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

final class ManagerTabSelection: ObservableObject {
    @Published var value: ManagerTab = .library
}
