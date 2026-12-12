import AppKit
import ApplicationServices

@MainActor
enum SetupGuide {
    static let sessionKey = "readSessionEvents"
    static var completed: Bool { UserDefaults.standard.object(forKey: sessionKey) != nil }
    static var sessions: Bool { UserDefaults.standard.bool(forKey: sessionKey) }

    struct Choice {
        let sessions: Bool
        let frontend: Bool
        let promptAccessibility: Bool
    }

    static func present(current: Bool) -> Choice? {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "设置额度和宠物追逐"
        alert.informativeText = "组件会通过本机 Codex 查询额度。你可以在菜单栏「猫爪图标 → 使用引导与权限」随时更改以下选择。"
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 380, height: 324))
        func check(_ title: String, _ y: CGFloat, _ on: Bool) -> NSButton {
            let button = NSButton(checkboxWithTitle:title, target:nil, action:nil)
            button.state = on ? .on : .off
            button.frame = NSRect(x:0,y:y,width:380,height:24)
            box.addSubview(button)
            return button
        }
        func note(_ text: String, _ top: CGFloat, _ height: CGFloat) {
            let label = NSTextField(wrappingLabelWithString:text)
            label.font = .systemFont(ofSize:12)
            label.textColor = .secondaryLabelColor
            label.frame = NSRect(x:20,y:top-height,width:358,height:height)
            box.addSubview(label)
        }
        let live = check("读取本机会话事件，实时追逐", 300, completed ? sessions : true)
        note("对话开始时奔跑，结束时趴下，追逐距离跟随额度变化。会话文件可能包含聊天正文。组件只提取任务状态和额度，不另存或上传对话。", 296, 62)
        let trusted = AXIsProcessTrusted()
        let access = check(trusted ? "辅助功能已授权" : "请求辅助功能权限", 207, !trusted && !completed || trusted)
        access.isEnabled = !trusted
        note("用于跟随窗口并识别分栏。可在系统设置的「隐私与安全性 → 辅助功能」中管理。无法确定边界时，宠物会暂时隐藏。", 203, 56)
        let precise = check("允许前端精准定位", 122, current)
        note("允许后，组件会自动连接 Codex 已开放的本机调试端口，测量对话区和分栏位置。调试端口也可能允许其他本机程序读取或控制 Codex。", 118, 62)
        note("若未开放端口，可在退出 Codex 后选择「猫爪图标 → 以精准定位模式启动 Codex…」。取消授权会断开连接。", 52, 50)
        alert.accessoryView = box
        alert.addButton(withTitle:"保存设置")
        alert.addButton(withTitle:completed ? "取消" : "稍后设置")
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        return Choice(sessions:live.state == .on, frontend:precise.state == .on,
                      promptAccessibility:!trusted && access.state == .on)
    }
}
