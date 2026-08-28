import AppKit
import ApplicationServices
import Foundation

struct InsertionTarget: Equatable {
    let processIdentifier: pid_t
    let bundleIdentifier: String?
    let displayName: String
}

enum InsertionOutcome: Equatable {
    case pasted
    case copied(reason: String)
    case failed(reason: String)
}

final class InsertionService {
    private let preferences: AppPreferences
    private let ownBundleIdentifier: String?
    private var activationObserver: NSObjectProtocol?
    private var lastExternalApplication: NSRunningApplication?

    init(preferences: AppPreferences, ownBundleIdentifier: String? = Bundle.main.bundleIdentifier) {
        self.preferences = preferences
        self.ownBundleIdentifier = ownBundleIdentifier

        recordIfExternal(NSWorkspace.shared.frontmostApplication)
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.recordIfExternal(application)
        }
    }

    deinit {
        if let activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(activationObserver)
        }
    }

    var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    func requestAccessibilityPermission() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }

    func captureTarget() -> InsertionTarget? {
        if let frontmost = NSWorkspace.shared.frontmostApplication, isExternal(frontmost) {
            lastExternalApplication = frontmost
        }
        return makeTarget(from: lastExternalApplication)
    }

    func insert(
        text: String,
        into target: InsertionTarget?,
        completion: @escaping (InsertionOutcome) -> Void
    ) {
        guard copyToLocalClipboard(text) else {
            completion(.failed(reason: "无法写入剪贴板。"))
            return
        }

        guard preferences.autoPasteEnabled else {
            completion(.copied(reason: "当前为只复制模式。"))
            return
        }

        guard let target else {
            completion(.copied(reason: "无法确认原来的目标应用。"))
            return
        }

        guard isAccessibilityTrusted else {
            _ = requestAccessibilityPermission()
            completion(.copied(reason: "需要先授予辅助功能权限。"))
            return
        }

        guard let application = runningApplication(for: target), !application.isTerminated else {
            completion(.copied(reason: "原来的目标应用已经退出。"))
            return
        }

        if let frontmost = NSWorkspace.shared.frontmostApplication,
           isExternal(frontmost),
           frontmost.processIdentifier != target.processIdentifier {
            completion(.copied(reason: "菜单打开后目标应用发生了变化。"))
            return
        }

        if isSecureInput(processIdentifier: target.processIdentifier) {
            completion(.copied(reason: "检测到安全输入框，已停止自动粘贴。"))
            return
        }

        let activated = application.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
        guard activated else {
            completion(.copied(reason: "无法重新激活目标应用。"))
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in
            guard let self else { return }
            guard let frontmost = NSWorkspace.shared.frontmostApplication,
                  frontmost.processIdentifier == target.processIdentifier else {
                completion(.copied(reason: "目标应用没有恢复到前台。"))
                return
            }

            if self.isSecureInput(processIdentifier: target.processIdentifier) {
                completion(.copied(reason: "检测到安全输入框，已停止自动粘贴。"))
                return
            }

            guard self.postPasteShortcut(to: target.processIdentifier) else {
                completion(.copied(reason: "无法发送粘贴快捷键。"))
                return
            }
            completion(.pasted)
        }
    }

    private func copyToLocalClipboard(_ text: String) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.prepareForNewContents(with: [.currentHostOnly])
        return pasteboard.setString(text, forType: .string)
    }

    private func postPasteShortcut(to processIdentifier: pid_t) -> Bool {
        guard let source = CGEventSource(stateID: .combinedSessionState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: false) else {
            return false
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.postToPid(processIdentifier)
        keyUp.postToPid(processIdentifier)
        return true
    }

    private func isSecureInput(processIdentifier: pid_t) -> Bool {
        let applicationElement = AXUIElementCreateApplication(processIdentifier)
        var focusedValue: CFTypeRef?
        let focusedResult = AXUIElementCopyAttributeValue(
            applicationElement,
            kAXFocusedUIElementAttribute as CFString,
            &focusedValue
        )
        guard focusedResult == .success, let focusedValue else { return false }

        let focusedElement = unsafeBitCast(focusedValue, to: AXUIElement.self)
        var subroleValue: CFTypeRef?
        let subroleResult = AXUIElementCopyAttributeValue(
            focusedElement,
            kAXSubroleAttribute as CFString,
            &subroleValue
        )
        if subroleResult == .success,
           let subrole = subroleValue as? String,
           subrole.localizedCaseInsensitiveContains("secure") {
            return true
        }

        var roleDescriptionValue: CFTypeRef?
        let descriptionResult = AXUIElementCopyAttributeValue(
            focusedElement,
            kAXRoleDescriptionAttribute as CFString,
            &roleDescriptionValue
        )
        if descriptionResult == .success,
           let roleDescription = roleDescriptionValue as? String {
            let normalized = roleDescription.localizedLowercase
            return normalized.contains("password") || normalized.contains("密码")
        }
        return false
    }

    private func runningApplication(for target: InsertionTarget) -> NSRunningApplication? {
        NSRunningApplication(processIdentifier: target.processIdentifier)
    }

    private func recordIfExternal(_ application: NSRunningApplication?) {
        guard let application, isExternal(application), !application.isTerminated else { return }
        lastExternalApplication = application
    }

    private func isExternal(_ application: NSRunningApplication) -> Bool {
        if let ownBundleIdentifier, application.bundleIdentifier == ownBundleIdentifier {
            return false
        }
        return application.processIdentifier != ProcessInfo.processInfo.processIdentifier
    }

    private func makeTarget(from application: NSRunningApplication?) -> InsertionTarget? {
        guard let application, !application.isTerminated else { return nil }
        let name = application.localizedName ?? application.bundleIdentifier ?? "未知应用"
        return InsertionTarget(
            processIdentifier: application.processIdentifier,
            bundleIdentifier: application.bundleIdentifier,
            displayName: name
        )
    }
}
