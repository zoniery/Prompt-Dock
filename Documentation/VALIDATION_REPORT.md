# PromptDock 0.1.0 校验报告

## 自动化结果

- Xcode Debug 编译：通过；
- XCTest：7/7 通过；
- JSON 编码/解码回环：通过；
- 数据损坏保留与恢复：通过；
- 分类删除迁移到未分类：通过；
- 重复 ID 和无效分类引用拒绝：通过；
- 最近五份备份上限：通过；
- Release 通用二进制构建：由 `scripts/build_release.command` 执行；
- App 签名与包结构校验：由 `scripts/build_release.command` 执行；
- 网络、键盘监听、服务器和轮询代码扫描：由交付验收执行。

## 仍需人工完成

辅助功能授权、跨应用焦点恢复、密码框识别、登录时启动和不同应用各 20 次真实粘贴，必须在用户实际桌面会话中按 `TEST_CHECKLIST.md` 完成。任何错误目标粘贴都会触发退出条件。
