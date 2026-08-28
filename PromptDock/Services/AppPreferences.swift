import AppKit
import Combine
import ServiceManagement

final class AppPreferences: ObservableObject {
    private enum Keys {
        static let autoPasteEnabled = "autoPasteEnabled"
    }

    @Published var autoPasteEnabled: Bool {
        didSet { defaults.set(autoPasteEnabled, forKey: Keys.autoPasteEnabled) }
    }
    @Published private(set) var launchAtLoginStatus: SMAppService.Status
    @Published var errorMessage: String?

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if defaults.object(forKey: Keys.autoPasteEnabled) == nil {
            autoPasteEnabled = true
        } else {
            autoPasteEnabled = defaults.bool(forKey: Keys.autoPasteEnabled)
        }
        launchAtLoginStatus = SMAppService.mainApp.status
    }

    var launchAtLoginEnabled: Bool {
        launchAtLoginStatus == .enabled
    }

    var launchAtLoginDescription: String {
        switch launchAtLoginStatus {
        case .enabled:
            return "已开启"
        case .notRegistered:
            return "未开启"
        case .requiresApproval:
            return "等待你在系统设置中批准"
        case .notFound:
            return "当前应用位置不支持注册"
        @unknown default:
            return "状态未知"
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refreshLaunchAtLoginStatus()
        } catch {
            refreshLaunchAtLoginStatus()
            errorMessage = "无法更新登录时启动：\(error.localizedDescription)"
        }
    }

    func refreshLaunchAtLoginStatus() {
        launchAtLoginStatus = SMAppService.mainApp.status
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
