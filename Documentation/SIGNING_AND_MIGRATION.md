# 签名与迁移

## 自己这台 Mac 使用

`scripts/build_release.command` 会生成本地 ad-hoc 签名的 `dist/PromptDock.app`。把它固定放到 `~/Applications` 或 `/Applications` 后再授予辅助功能权限，不要频繁更换应用路径、Bundle ID 或签名。

ad-hoc 签名适合本机测试，但每次重新构建后代码身份可能变化，macOS 可能要求重新授权辅助功能权限。

## 迁移到自己的另一台 Mac

1. 将 `PromptDock.app` 和通过管理器导出的 JSON 提示词库复制到新 Mac；
2. 把 App 放到稳定位置；
3. 首次打开时按 macOS 提示确认；
4. 在管理器中导入 JSON；
5. 在新 Mac 上重新授予辅助功能权限；
6. 如需开机启动，在 PromptDock 设置中重新开启。

## 稳定外部分发

若希望把 App 交给更多 Mac 使用，并避免 Gatekeeper 的“开发者无法验证”提示，需要：

1. 加入 Apple Developer Program；
2. 保持 `com.zoniery.PromptDock` Bundle ID 稳定，或在首次正式签名前换成你控制的反向域名并从此固定；
3. 使用 Developer ID Application 证书构建 Archive；
4. 向 Apple 提交公证；
5. 将公证票据 stapler 到 App；
6. 对最终产物运行 `codesign --verify --deep --strict` 和 `spctl --assess`。

不要把开发证书、私钥、Apple ID 密码或公证凭据写入项目文件或脚本。
