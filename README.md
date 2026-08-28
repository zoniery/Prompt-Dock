# PromptDock

PromptDock 是一个离线、轻量的原生 macOS 菜单栏提示词工具。它让常用提示词停靠在菜单栏中，可以快速搜索、复制，或在获得辅助功能授权后粘贴到刚才使用的应用。

当前版本：`0.1.0` · 支持 macOS 13 及以上版本 · Swift / SwiftUI / AppKit

## 已实现

- 原生 `NSStatusItem + NSMenu` 菜单栏入口，无 Dock 图标；
- 收藏、最近使用、分类和未分类菜单；
- 新建、编辑、删除、复制、收藏、分类、标签和全文搜索；
- 版本化 JSON、本地原子写入、损坏文件保留和最近 5 份备份；
- JSON 导入/导出、20 MB 导入上限和完整数据校验；
- `.currentHostOnly` 剪贴板写入，不读取原剪贴板；
- 经辅助功能授权后，向已确认的原应用定向发送一次 `Command + V`；
- 目标变化、权限不足、应用退出或安全输入框场景下自动退化为只复制；
- `SMAppService.mainApp` 登录时启动；
- 无网络请求、无键盘监听、无本地服务器、无轮询定时器。

## 直接运行源码

1. 克隆仓库并打开 `PromptDock.xcodeproj`。
2. Scheme 选择 `PromptDock`，Destination 选择 `My Mac`。
3. 按 `Command + R`。

## 构建 Release 应用

双击：

```text
scripts/build_release.command
```

产物位于：

```text
dist/PromptDock.app
```

该脚本生成通用二进制，并进行本地 ad-hoc 签名。若要长期跨 Mac 分发且避免 Gatekeeper 警告，请按 `Documentation/SIGNING_AND_MIGRATION.md` 使用 Developer ID 签名和公证。

## 首次使用

1. 先在 TextEdit、ChatGPT 或浏览器输入框中点一下，让光标闪烁。
2. 点击顶部菜单栏中的引号图标，选择一条提示词。
3. 首次使用自动粘贴时，按系统提示授予辅助功能权限。
4. 如果暂不授权，PromptDock 仍会把提示词复制到剪贴板，可手动按 `Command + V`。

提示词库默认存放在：

```text
~/Library/Application Support/PromptDock/prompt-library.json
```

完整手工验收步骤见 `Documentation/TEST_CHECKLIST.md`。

## 数据与隐私

- 提示词库只保存在当前 Mac 的 `~/Library/Application Support/PromptDock/`；
- 个人提示词和资料库文件不属于源码仓库，也不会随 Git 提交；
- 应用不发起网络请求、不读取原剪贴板、不监听键盘；
- 自动粘贴仅在用户主动选择提示词后执行一次，并可随时关闭；
- 详细说明见 `Documentation/PRIVACY.md`。

## 项目结构

```text
PromptDock/
├── PromptDock/                 # 应用源码
│   ├── App/                    # 菜单栏生命周期与菜单
│   ├── Models/                 # 提示词和分类数据模型
│   ├── Services/               # 本地存储、偏好与定向粘贴
│   └── UI/                     # 管理器与设置界面
├── PromptDockTests/            # 单元测试
├── Documentation/              # 隐私、签名、迁移与验收文档
├── scripts/                    # Release 构建与交付脚本
└── PromptDock.xcodeproj/       # Xcode 工程
```

## 测试

在 Xcode 中运行 `PromptDock` Scheme 的测试，或执行：

```bash
xcodebuild test \
  -project PromptDock.xcodeproj \
  -scheme PromptDock \
  -destination 'platform=macOS'
```

## 设计原则

PromptDock 以离线优先、最小权限和可恢复为默认设计。提示词库采用带版本号的 JSON 格式，保存时原子写入并滚动保留备份；导入文件会先完成大小、结构和字段校验。
