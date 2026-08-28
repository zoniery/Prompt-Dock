import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = PromptStore()
    private let preferences = AppPreferences()
    private lazy var insertionService = InsertionService(preferences: preferences)

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let statusMenu = NSMenu()
    private var capturedTarget: InsertionTarget?
    private var managerWindowController: ManagerWindowController?
    private var feedbackResetWorkItem: DispatchWorkItem?
    private var latestFeedback: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "text.quote", accessibilityDescription: "PromptDock")
            button.imagePosition = .imageOnly
            button.toolTip = "PromptDock"
        }

        statusMenu.delegate = self
        statusMenu.autoenablesItems = false
        statusItem.menu = statusMenu
        _ = insertionService
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        capturedTarget = insertionService.captureTarget()
        rebuildMenu(menu)
    }

    @objc private func choosePrompt(_ sender: NSMenuItem) {
        guard let rawID = sender.representedObject as? String,
              let id = UUID(uuidString: rawID),
              let prompt = store.prompt(id: id) else { return }

        store.markUsed(id: id)
        insertionService.insert(text: prompt.body, into: capturedTarget) { [weak self] outcome in
            DispatchQueue.main.async {
                self?.handle(outcome)
            }
        }
    }

    @objc private func toggleAutomaticPaste() {
        preferences.autoPasteEnabled.toggle()
        showTransientFeedback(
            systemName: preferences.autoPasteEnabled ? "bolt.fill" : "doc.on.clipboard",
            message: preferences.autoPasteEnabled ? "已开启自动粘贴" : "已切换为只复制模式"
        )
    }

    @objc private func showManager() {
        showManagerWindow(selecting: .library)
    }

    @objc private func showSettings() {
        showManagerWindow(selecting: .settings)
    }

    @objc private func requestAccessibility() {
        _ = insertionService.requestAccessibilityPermission()
        insertionService.openAccessibilitySettings()
    }

    @objc private func quitApplication() {
        NSApp.terminate(nil)
    }

    private func rebuildMenu(_ menu: NSMenu) {
        menu.removeAllItems()

        let destinationTitle: String
        if let capturedTarget {
            destinationTitle = "准备粘贴到：\(capturedTarget.displayName)"
        } else {
            destinationTitle = "未找到可粘贴的目标应用"
        }
        let destinationItem = NSMenuItem(title: destinationTitle, action: nil, keyEquivalent: "")
        destinationItem.image = NSImage(systemSymbolName: "scope", accessibilityDescription: nil)
        destinationItem.isEnabled = false
        menu.addItem(destinationItem)

        if let latestFeedback {
            let feedbackItem = NSMenuItem(title: latestFeedback, action: nil, keyEquivalent: "")
            feedbackItem.isEnabled = false
            menu.addItem(feedbackItem)
        }
        menu.addItem(.separator())

        let favorites = store.library.prompts
            .filter(\.isFavorite)
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        addPromptSection(title: "收藏", systemImage: "star.fill", prompts: favorites, to: menu)

        let recent = store.library.prompts
            .filter { $0.lastUsedAt != nil }
            .sorted { ($0.lastUsedAt ?? .distantPast) > ($1.lastUsedAt ?? .distantPast) }
            .prefix(8)
        addPromptSection(title: "最近使用", systemImage: "clock", prompts: Array(recent), to: menu)

        if !favorites.isEmpty || !recent.isEmpty {
            menu.addItem(.separator())
        }

        var addedCategory = false
        for category in store.sortedCategories {
            let prompts = store.library.prompts
                .filter { $0.categoryID == category.id }
                .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            guard !prompts.isEmpty else { continue }
            addPromptSection(title: category.name, systemImage: "folder", prompts: prompts, to: menu)
            addedCategory = true
        }

        let uncategorized = store.library.prompts
            .filter { $0.categoryID == nil }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        if !uncategorized.isEmpty {
            addPromptSection(title: "未分类", systemImage: "tray", prompts: uncategorized, to: menu)
            addedCategory = true
        }

        if !addedCategory {
            let emptyItem = NSMenuItem(title: "暂无提示词", action: nil, keyEquivalent: "")
            emptyItem.isEnabled = false
            menu.addItem(emptyItem)
        }

        menu.addItem(.separator())

        let pasteModeItem = NSMenuItem(
            title: "自动粘贴",
            action: #selector(toggleAutomaticPaste),
            keyEquivalent: ""
        )
        pasteModeItem.target = self
        pasteModeItem.state = preferences.autoPasteEnabled ? .on : .off
        pasteModeItem.image = NSImage(systemSymbolName: "bolt", accessibilityDescription: nil)
        pasteModeItem.isEnabled = true
        menu.addItem(pasteModeItem)

        if preferences.autoPasteEnabled && !insertionService.isAccessibilityTrusted {
            let permissionItem = NSMenuItem(
                title: "授予辅助功能权限…",
                action: #selector(requestAccessibility),
                keyEquivalent: ""
            )
            permissionItem.target = self
            permissionItem.image = NSImage(systemSymbolName: "hand.raised", accessibilityDescription: nil)
            permissionItem.isEnabled = true
            menu.addItem(permissionItem)
        }

        menu.addItem(.separator())
        menu.addItem(actionItem("管理提示词…", systemImage: "square.grid.2x2", action: #selector(showManager), key: ""))
        menu.addItem(actionItem("设置…", systemImage: "gearshape", action: #selector(showSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(actionItem("退出 PromptDock", systemImage: "power", action: #selector(quitApplication), key: "q"))
    }

    private func addPromptSection(
        title: String,
        systemImage: String,
        prompts: [PromptTemplate],
        to menu: NSMenu
    ) {
        guard !prompts.isEmpty else { return }
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        parent.image = NSImage(systemSymbolName: systemImage, accessibilityDescription: nil)
        let submenu = NSMenu(title: title)
        for prompt in prompts {
            let item = NSMenuItem(
                title: shortened(prompt.title),
                action: #selector(choosePrompt(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = prompt.id.uuidString
            item.toolTip = prompt.body
            item.isEnabled = true
            if prompt.isFavorite {
                item.image = NSImage(systemSymbolName: "star.fill", accessibilityDescription: nil)
            }
            submenu.addItem(item)
        }
        parent.submenu = submenu
        parent.isEnabled = true
        menu.addItem(parent)
    }

    private func actionItem(_ title: String, systemImage: String, action: Selector, key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.image = NSImage(systemSymbolName: systemImage, accessibilityDescription: nil)
        item.isEnabled = true
        return item
    }

    private func showManagerWindow(selecting tab: ManagerTab) {
        if managerWindowController == nil {
            managerWindowController = ManagerWindowController(
                store: store,
                preferences: preferences,
                insertionService: insertionService
            )
        }
        managerWindowController?.selectedTab = tab
        NSApp.activate(ignoringOtherApps: true)
        managerWindowController?.showWindow(nil)
        managerWindowController?.window?.makeKeyAndOrderFront(nil)
    }

    private func handle(_ outcome: InsertionOutcome) {
        switch outcome {
        case .pasted:
            showTransientFeedback(systemName: "checkmark.circle.fill", message: "已粘贴")
        case .copied(let reason):
            showTransientFeedback(systemName: "doc.on.clipboard.fill", message: "已复制：\(reason)")
        case .failed(let reason):
            showTransientFeedback(systemName: "exclamationmark.triangle.fill", message: reason)
            NSSound.beep()
        }
    }

    private func showTransientFeedback(systemName: String, message: String) {
        feedbackResetWorkItem?.cancel()
        latestFeedback = message
        statusItem.button?.image = NSImage(systemSymbolName: systemName, accessibilityDescription: message)
        statusItem.button?.toolTip = message

        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.latestFeedback = nil
            self.statusItem.button?.image = NSImage(
                systemSymbolName: "text.quote",
                accessibilityDescription: "PromptDock"
            )
            self.statusItem.button?.toolTip = "PromptDock"
        }
        feedbackResetWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: workItem)
    }

    private func shortened(_ title: String) -> String {
        guard title.count > 44 else { return title }
        return String(title.prefix(43)) + "…"
    }
}
