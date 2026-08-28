import AppKit
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var preferences: AppPreferences
    @EnvironmentObject private var store: PromptStore
    let insertionService: InsertionService

    @State private var accessibilityTrusted = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                settingsHeader
                insertionCard
                launchCard
                storageCard
                privacyCard
                aboutCard
            }
            .frame(maxWidth: 720)
            .padding(28)
            .frame(maxWidth: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            accessibilityTrusted = insertionService.isAccessibilityTrusted
            preferences.refreshLaunchAtLoginStatus()
        }
        .alert("设置失败", isPresented: preferencesErrorPresented) {
            Button("好") { preferences.errorMessage = nil }
        } message: {
            Text(preferences.errorMessage ?? "发生未知错误。")
        }
    }

    private var settingsHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("设置")
                .font(.largeTitle.weight(.bold))
            Text("PromptDock 默认离线运行，只在你主动选择提示词时执行一次复制或粘贴。")
                .foregroundStyle(.secondary)
        }
    }

    private var insertionCard: some View {
        SettingsCard(title: "插入方式", systemImage: "text.cursor") {
            Toggle("选择提示词后自动粘贴", isOn: $preferences.autoPasteEnabled)
                .toggleStyle(.switch)

            Divider()

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("辅助功能权限")
                    Label(
                        accessibilityTrusted ? "已授权" : "未授权；自动粘贴会安全退化为只复制",
                        systemImage: accessibilityTrusted ? "checkmark.circle.fill" : "exclamationmark.circle"
                    )
                    .font(.caption)
                    .foregroundStyle(accessibilityTrusted ? .green : .secondary)
                }
                Spacer()
                Button("刷新") {
                    accessibilityTrusted = insertionService.isAccessibilityTrusted
                }
                if accessibilityTrusted {
                    Button("打开系统设置") {
                        insertionService.openAccessibilitySettings()
                    }
                } else {
                    Button("授予权限…") {
                        _ = insertionService.requestAccessibilityPermission()
                        insertionService.openAccessibilitySettings()
                        accessibilityTrusted = insertionService.isAccessibilityTrusted
                    }
                    .buttonStyle(.borderedProminent)
                }
            }

            Text("PromptDock 不申请输入监控权限，不监听你的键盘。辅助功能权限只用于重新激活原应用并定向发送一次 Command + V。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var launchCard: some View {
        SettingsCard(title: "登录时启动", systemImage: "power") {
            Toggle(
                "登录 Mac 后自动运行 PromptDock",
                isOn: Binding(
                    get: { preferences.launchAtLoginEnabled },
                    set: { preferences.setLaunchAtLogin($0) }
                )
            )
            .toggleStyle(.switch)

            HStack {
                Text("状态：\(preferences.launchAtLoginDescription)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("刷新") { preferences.refreshLaunchAtLoginStatus() }
                if preferences.launchAtLoginStatus == .requiresApproval {
                    Button("打开登录项设置") { preferences.openLoginItemsSettings() }
                }
            }
        }
    }

    private var storageCard: some View {
        SettingsCard(title: "本地存储与迁移", systemImage: "externaldrive") {
            VStack(alignment: .leading, spacing: 5) {
                Text("提示词库")
                    .font(.subheadline.weight(.medium))
                Text(store.persistence.libraryURL.path)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            HStack {
                Button("在 Finder 中显示") {
                    NSWorkspace.shared.activateFileViewerSelecting([store.persistence.libraryURL])
                }
                Spacer()
                Text("迁移时导出 JSON，在另一台 Mac 导入；辅助功能权限需要重新授予。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var privacyCard: some View {
        SettingsCard(title: "隐私与安全", systemImage: "hand.raised") {
            Label("剪贴板内容仅限当前 Mac，不经由通用剪贴板同步", systemImage: "checkmark")
            Label("不读取或恢复你原来的剪贴板", systemImage: "checkmark")
            Label("无网络请求、无后台服务器、无键盘监听", systemImage: "checkmark")
            Label("识别到安全输入框或目标变化时只复制，不自动输入", systemImage: "checkmark")
            Text("请不要把密码、API Key 或其他高敏感凭据保存为普通提示词。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var aboutCard: some View {
        SettingsCard(title: "关于", systemImage: "info.circle") {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("PromptDock")
                        .font(.headline)
                    Text("版本 \(appVersion) · 原生 macOS 菜单栏提示词工具")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("⌘, 打开设置")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    }

    private var preferencesErrorPresented: Binding<Bool> {
        Binding(
            get: { preferences.errorMessage != nil },
            set: { if !$0 { preferences.errorMessage = nil } }
        )
    }
}

private struct SettingsCard<Content: View>: View {
    let title: String
    let systemImage: String
    let content: Content

    init(title: String, systemImage: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Label(title, systemImage: systemImage)
                .font(.headline)
            content
        }
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color(nsColor: .separatorColor).opacity(0.65), lineWidth: 1)
        }
    }
}
