import AppKit
import ApplicationServices
import WebKit

final class CompanionPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

final class Companion: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    private let demo = CommandLine.arguments.contains("--demo")
    private let web: WKWebView
    private let panel: CompanionPanel
    private var monitor: QuotaMonitor?
    private var snapshot = QuotaSnapshot()
    private var loaded = false
    private var timer: Timer?
    private var hitRegions: [NSRect] = []
    private var status: NSStatusItem?
    private var sourceItem: NSMenuItem?
    private var startupWindow: NSWindow?
    private let baseHeight: CGFloat = 108
    private var popoverOpen = false
    private var outsideMonitors: [Any] = []

    private func watchOutsideClicks(_ open: Bool) {
        outsideMonitors.forEach { NSEvent.removeMonitor($0) }
        outsideMonitors.removeAll()
        guard open else { return }
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        // Click-through areas deliver events directly to the underlying app.
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            self?.dismissSettings()
        }) { outsideMonitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            if let self, event.window !== self.panel { self.dismissSettings() }
            return event
        }) { outsideMonitors.append(local) }
    }

    private func dismissSettings() {
        guard popoverOpen else { return }
        web.evaluateJavaScript("if (popOpen) toggleSettingsPop(false)", completionHandler: nil)
    }
    private var restartInProgress = false
    private var currentHeight: CGFloat { popoverOpen ? 256 : baseHeight }
    private var trackedApp: AXUIElement?
    private var trackedWindow: AXUIElement?
    private var trackedPID: pid_t?
    private var trackedAXPID: pid_t?
    private var nextWindowLookup: TimeInterval = 0
    private var nextStackCheck: TimeInterval = 0
    private var nextTitleBarCheck: TimeInterval = 0
    private let layoutQueue = DispatchQueue(label: "codex.conversation-layout")
    private var layoutScanInFlight = false
    private var nextLayoutScan: TimeInterval = 0
    private struct PaneBoundary {
        let element: AXUIElement
        let isTab: Bool
    }
    private var conversationDivider: PaneBoundary?
    private var sidebarDivider: AXUIElement?
    // Horizontal extent of Codex's message composer, relative to the window's left edge.
    // The composer sits centred in the conversation pane, so it tells us where the pane ends.
    private var composerEdges: (left: CGFloat, right: CGFloat)?
    private var actualLedge: Int?
    private var lastInsetLayout: Bool?
    private var lastSplitLayout: Bool?
    private var previousQuotaRail: Bool?
    private var fallbackWindowID: Int?
    private var fallbackFrame: NSRect?
    private var nextFallbackCheck: TimeInterval = 0
    private let ledge: CGFloat = 47
    private var demoUsed = 24.0

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        web = WKWebView(frame: .zero, configuration: config)
        panel = CompanionPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: true)
        super.init()
        web.configuration.userContentController.add(self, name: "hitRegions")
        web.configuration.userContentController.add(self, name: "popoverOpen")
        web.configuration.userContentController.add(self, name: "preferenceChanged")
        web.configuration.userContentController.add(self, name: "restartCompanion")
        web.navigationDelegate = self
        web.underPageBackgroundColor = .clear
        web.setValue(false, forKey: "drawsBackground")
        panel.contentView = web
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = demo ? .floating : .normal
        panel.isFloatingPanel = demo
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMenu()
        guard let resources = Bundle.main.resourceURL else { return }
        web.loadFileURL(resources.appendingPathComponent("overlay.html"), allowingReadAccessTo: resources)
        if !demo && UserDefaults.standard.object(forKey:SetupGuide.sessionKey) == nil {
            showGuide()
        }
        startMonitor()
        startFrames()
    }

    private func startMonitor() {
        monitor?.onChange = nil
        monitor?.stop()
        monitor = nil
        snapshot.active = false
        if !demo, let executable = Self.codexBinary() {
            let monitor = QuotaMonitor(executable: executable, sessionsEnabled: UserDefaults.standard.bool(forKey:SetupGuide.sessionKey))
            monitor.onChange = { [weak self] snapshot in
                self?.snapshot = snapshot
                self?.publish()
            }
            monitor.start()
            self.monitor = monitor
        } else if demo {
            updateDemo()
        } else {
            sourceItem?.title = "Codex 或内置 CLI 缺失或验签失败"
        }
    }

    @objc private func showGuide() {
        guard let choice = SetupGuide.present() else { return }
        let changed = SetupGuide.sessions != choice.sessions
        UserDefaults.standard.set(choice.sessions, forKey:SetupGuide.sessionKey)
        if changed && monitor != nil { startMonitor(); publish() }
        if choice.promptAccessibility { promptAccessibility() }
    }

    private func startFrames() {
        let frameTimer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            self?.positionPanel()
        }
        RunLoop.main.add(frameTimer, forMode: .common)
        timer = frameTimer

    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showStartup()
        return true
    }

    private var layoutStatus = "正在查找 Codex 窗口。"

    @objc private func showStartup() {
        let trusted = AXIsProcessTrusted()
        if let startupWindow {
            startupWindow.close()
            self.startupWindow = nil
        }
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 385, height: 155),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "Codex 额度组件"
        let permission = trusted ? "辅助功能已授权" : "辅助功能未授权"
        let message = NSTextField(wrappingLabelWithString:
            "\(permission) · \(frontend.status)\n\(layoutStatus)")
        message.frame = CGRect(x: 22, y: 60, width: 341, height: 72)
        let close = NSButton(title: "关闭", target: window, action: #selector(NSWindow.performClose(_:)))
        close.frame = CGRect(x: 279, y: 22, width: 84, height: 32)
        window.contentView?.addSubview(message)
        window.contentView?.addSubview(close)
        if !trusted {
            let allow = NSButton(title: "授权辅助功能", target: self, action: #selector(promptAccessibility))
            allow.frame = CGRect(x: 134, y: 22, width: 140, height: 32)
            window.contentView?.addSubview(allow)
        }
        startupWindow = window
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        watchOutsideClicks(false)
        timer?.invalidate()
        monitor?.stop()
        web.configuration.userContentController.removeScriptMessageHandler(forName: "hitRegions")
        web.configuration.userContentController.removeScriptMessageHandler(forName: "popoverOpen")
        web.configuration.userContentController.removeScriptMessageHandler(forName: "preferenceChanged")
        web.configuration.userContentController.removeScriptMessageHandler(forName: "restartCompanion")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loaded = true
        for key in ["skin", "percentStyle", "timeStyle", "period", "quotaRail"] {
            if let value = UserDefaults.standard.string(forKey: key) { sendPreference(key, value) }
        }
        publish()
    }

    private func isOverlay(_ url:URL?) -> Bool {
        guard let url, url.isFileURL, let resource = Bundle.main.url(forResource:"overlay", withExtension:"html") else { return false }
        return url.standardizedFileURL == resource.standardizedFileURL
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(isOverlay(action.request.url) ? .allow : .cancel)
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, isOverlay(message.frameInfo.request.url), isOverlay(web.url) else { return }
        if message.name == "hitRegions", let regions = message.body as? [[Double]] {
            guard regions.count <= 5 else { return }
            hitRegions = regions.compactMap {
                guard $0.count == 4, $0.allSatisfy(\.isFinite), $0[2] > 0, $0[2] <= 320, $0[3] > 0, $0[3] <= 256 else { return nil }
                return NSRect(x: $0[0], y: $0[1], width: $0[2], height: $0[3])
            }
        } else if message.name == "popoverOpen", let open = message.body as? Bool {
            popoverOpen = open
            watchOutsideClicks(open)
            positionPanel()
        } else if message.name == "restartCompanion" {
            restartCompanion()
        } else if message.name == "preferenceChanged", let pair = message.body as? [String], pair.count == 2 {
            let allowed = ["skin":["cat","dog"], "period":["short","week"], "percentStyle":["remaining","used","both"], "timeStyle":["countdown","deadline","both"]]
            guard allowed[pair[0]]?.contains(pair[1]) == true else { return }
            UserDefaults.standard.set(pair[1], forKey: pair[0])
            if pair[0] == "period" { updatePaw() }
            if pair[0] == "quotaRail" { nextTitleBarCheck = 0 }
        }
    }

    private func positionPanel() {
        guard loaded else { return }
        let target: NSRect?
        if demo {
            target = NSScreen.main.map { screen in
                let frame = screen.visibleFrame
                return NSRect(x: frame.midX - 400, y: frame.midY, width: 800, height: 100)
            }
        } else {
            target = focusedCodexWindow()
        }
        guard let target, target.width >= 350 else {
            layoutStatus = target == nil ? "未找到可用的 Codex 窗口。" : "Codex 窗口太窄。"
            if panel.isVisible { panel.orderOut(nil) }
            panel.ignoresMouseEvents = true
            return
        }
        let lane = demo ? (left: CGFloat.zero, right: target.width) : conversationLane(in: target)
        guard let lane, lane.right - lane.left >= 270 else {
            if lane != nil { layoutStatus = "主对话区宽度不足 270 pt。" }
            panel.ignoresMouseEvents = true
            if panel.isVisible { panel.orderOut(nil) }
            return
        }
        let contentWidth = lane.right - lane.left
        layoutStatus = "已定位主对话区（\(Int(contentWidth)) pt）。"
        let split = lane.right < target.width - 2
        if split != lastSplitLayout {
            lastSplitLayout = split
            web.evaluateJavaScript("window.useSplitLayout(\(split))", completionHandler: nil)
        }
        let h = currentHeight
        let screen = NSScreen.screens.max { first, second in
            func overlap(_ screen: NSScreen) -> CGFloat {
                let intersection = screen.frame.intersection(target)
                return intersection.isNull ? 0 : intersection.width * intersection.height
            }
            return overlap(first) < overlap(second)
        }
        let usableTop = screen?.visibleFrame.maxY ?? target.maxY
        let isFullscreen = screen.map {
            abs(target.width - $0.frame.width) < 4 && abs(target.height - $0.frame.height) < 4
        } ?? false
        let inset = isFullscreen || usableTop - target.maxY < ledge
        let upperEdge = inset ? min(target.maxY, screen?.frame.maxY ?? target.maxY) : target.maxY + ledge
        let frame = NSRect(x: target.minX + lane.left, y: upperEdge - h,
                           width: contentWidth, height: h)
        if !demo {
            let targetLevel: NSWindow.Level = isFullscreen ? .floating : .normal
            if panel.level != targetLevel {
                panel.level = targetLevel
                panel.isFloatingPanel = isFullscreen
            }
        }
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        let visibleFrame = panel.frame
        let offset = Int((visibleFrame.maxY - target.maxY).rounded())
        if offset != actualLedge || inset != lastInsetLayout {
            actualLedge = offset
            lastInsetLayout = inset
            web.evaluateJavaScript("window.updateTitleOffset(\(offset), \(inset))", completionHandler: nil)
        }
        if demo {
            if !panel.isVisible { panel.orderFrontRegardless() }
        } else {
            let now = ProcessInfo.processInfo.systemUptime
            if now >= nextStackCheck {
                nextStackCheck = now + 0.18
                orderPanel(above: target)
            }
            if now >= nextTitleBarCheck {
                nextTitleBarCheck = now + 2
                let chosen = UserDefaults.standard.string(forKey: "quotaRail")
                let oldRail: Bool
                if (chosen == "existing" || chosen == "auto"), AXIsProcessTrusted(), let trackedWindow {
                    oldRail = findOldQuotaRail(in: trackedWindow, near: target)
                } else {
                    oldRail = false
                }
                if oldRail != previousQuotaRail {
                    previousQuotaRail = oldRail
                    web.evaluateJavaScript("window.useExistingQuotaRail(\(oldRail))", completionHandler: nil)
                }
            }
        }
        let mouse = NSEvent.mouseLocation
        let local = NSPoint(x: mouse.x - visibleFrame.minX, y: visibleFrame.maxY - mouse.y)
        // Protect the host menu even while WebKit is updating its hit rectangles.
        let protectedWidth = titleEdge > 0 ? CGFloat(titleEdge + 8) : min(260, contentWidth * 0.5)
        let overTitle = local.y >= CGFloat(offset) && local.y < CGFloat(offset + 42) && local.x < protectedWidth
        panel.ignoresMouseEvents = overTitle || !visibleFrame.contains(mouse) ||
            local.x >= contentWidth || !hitRegions.contains { $0.contains(local) }
    }

    private func axValue(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private func axFrame(_ element: AXUIElement) -> CGRect? {
        guard let position = axValue(element, kAXPositionAttribute),
              let dimensions = axValue(element, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(dimensions) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
              AXValueGetValue(dimensions as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: point, size: size)
    }

    private var approvedHost: NSRunningApplication?
    private func trustedHost(_ app:NSRunningApplication) -> Bool {
        if let known = approvedHost, !known.isTerminated, known == app { return true }
        guard let url = app.bundleURL, Trust.host(url) else { return false }
        approvedHost = app
        return true
    }

    private func focusedCodexWindow() -> NSRect? {
        guard let desktopTop = NSScreen.screens.first?.frame.maxY else { return nil }
        guard AXIsProcessTrusted() else { return fallbackCodexWindow(desktopTop: desktopTop) }
        let now = ProcessInfo.processInfo.systemUptime
        let front = NSWorkspace.shared.frontmostApplication
        if now >= nextWindowLookup {
            nextWindowLookup = now + 0.2
            let codex = front?.bundleIdentifier == "com.openai.codex"
                ? front : NSRunningApplication.runningApplications(withBundleIdentifier: "com.openai.codex").first
            if let codex, trustedHost(codex) {
                if trackedAXPID != codex.processIdentifier {
                    trackedAXPID = codex.processIdentifier
                    trackedApp = AXUIElementCreateApplication(codex.processIdentifier)
                    trackedWindow = nil
                    if let trackedApp {
                        AXUIElementSetMessagingTimeout(trackedApp, 0.08)
                        // Electron only builds its accessibility tree once an AX client asks for it.
                        AXUIElementSetAttributeValue(trackedApp, "AXManualAccessibility" as CFString, kCFBooleanTrue)
                    }
                }
                if let trackedApp, trackedWindow == nil || codex.isActive,
                   let window = axValue(trackedApp, kAXFocusedWindowAttribute) ?? axValue(trackedApp, kAXMainWindowAttribute),
                   CFGetTypeID(window) == AXUIElementGetTypeID() {
                    let next = window as! AXUIElement
                    if trackedWindow.map({ !CFEqual($0, next) }) ?? true {
                        trackedWindow = next
                        nextStackCheck = 0
                        nextTitleBarCheck = 0
                        nextLayoutScan = 0
                        conversationDivider = nil
                        sidebarDivider = nil
                        composerEdges = nil
                    }
                }
            } else {
                trackedAXPID = nil
                trackedApp = nil
                trackedWindow = nil
            }
        }
        guard let trackedWindow,
              (axValue(trackedWindow, kAXMinimizedAttribute) as? Bool) != true,
              let frame = axFrame(trackedWindow), frame.width >= 350, frame.height >= 160 else {
            return fallbackCodexWindow(desktopTop: desktopTop)
        }
        trackedPID = trackedAXPID
        return NSRect(x: frame.minX, y: desktopTop - frame.maxY, width: frame.width, height: frame.height)
    }

    private func fallbackCodexWindow(desktopTop: CGFloat) -> NSRect? {
        let now = ProcessInfo.processInfo.systemUptime
        guard now >= nextFallbackCheck else { return fallbackFrame }
        nextFallbackCheck = now + 0.12
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "com.openai.codex")
        let pids = Set(apps.filter { trustedHost($0) }.map(\.processIdentifier))
        let front = NSWorkspace.shared.frontmostApplication
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], 0) as? [[String: Any]] ?? []
        let candidates = windows.compactMap { row -> (pid_t, Int, CGRect)? in
            guard let pid = (row[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  pids.contains(pid), (row[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let id = (row[kCGWindowNumber as String] as? NSNumber)?.intValue,
                  let box = row[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: box as CFDictionary),
                  rect.width >= 350, rect.height >= 160 else { return nil }
            return (pid, id, rect)
        }
        let selection = front?.bundleIdentifier == "com.openai.codex"
            ? candidates.first(where: { $0.0 == front?.processIdentifier })
            : candidates.first(where: { $0.1 == fallbackWindowID }) ?? candidates.first
        guard let (pid, id, rect) = selection else {
            fallbackFrame = nil
            return nil
        }
        trackedPID = pid
        fallbackWindowID = id
        let frame = NSRect(x: rect.minX, y: desktopTop - rect.maxY, width: rect.width, height: rect.height)
        fallbackFrame = frame
        return frame
    }

    private func orderPanel(above target: NSRect) {
        guard let pid = trackedPID, let desktopTop = NSScreen.screens.first?.frame.maxY,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], 0) as? [[String: Any]] else { return }
        let reference = CGRect(x: target.minX, y: desktopTop - target.maxY, width: target.width, height: target.height)
        guard let index = windows.firstIndex(where: { info in
            guard (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
                  (info[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let bounds = info[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return false }
            return abs(rect.minX - reference.minX) < 12 && abs(rect.minY - reference.minY) < 12 &&
                   abs(rect.width - reference.width) < 16 && abs(rect.height - reference.height) < 16
        }), let windowNumber = (windows[index][kCGWindowNumber as String] as? NSNumber)?.intValue else {
            if panel.isVisible { panel.orderOut(nil) }
            return
        }
        let overlayIndex = windows.firstIndex {
            ($0[kCGWindowNumber as String] as? NSNumber)?.intValue == panel.windowNumber
        }
        if panel.level == .floating {
            if !panel.isVisible { panel.orderFrontRegardless() }
        } else if !panel.isVisible || overlayIndex != index - 1 {
            panel.order(.above, relativeTo: windowNumber)
        }
    }

    private let frontend = Frontend()
    private var frontendItem: NSMenuItem?
    private var freeSpace = -1
    private var titleEdge = -1
    @objc private func startFrontend() {
        let alert = NSAlert()
        let id = "com.openai.codex"
        guard NSRunningApplication.runningApplications(withBundleIdentifier:id).isEmpty else {
            alert.messageText = "请先保存工作并退出 Codex，再点此项启动。"
            alert.runModal()
            return
        }
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier:id),
              Trust.host(app), let executable = Bundle(url:app)?.executableURL else {
            alert.messageText = "找不到 Codex 或签名验证失败"
            alert.runModal()
            return
        }
        do {
            try frontend.launch(executable)
            frontendItem?.title = frontend.status
        } catch { NSAlert(error:error).runModal() }
    }

    private func conversationLane(in target: CGRect) -> (left: CGFloat, right: CGFloat)? {
        let now = ProcessInfo.processInfo.systemUptime
        guard let screenTop = NSScreen.screens.first?.frame.maxY else { return nil }
        let windowBounds = CGRect(x: target.minX, y: screenTop - target.maxY,
                                  width: target.width, height: target.height)
        var navEdge: CGFloat?
        if let divider = sidebarDivider, let f = axFrame(divider),
           f.height >= 120, f.width < 44, f.minX >= target.minX, f.maxX <= target.maxX - 270 {
            navEdge = ceil(f.maxX - target.minX)
        }
        let geometry = frontend.read(windowBounds,now:now,owner:trackedPID)
        let free = geometry.map { Int($0[6]) } ?? -1
        let edge = geometry.map { Int(ceil($0[7])) } ?? -1
        if free != freeSpace || edge != titleEdge {
            titleEdge = edge
            freeSpace = free
            web.evaluateJavaScript("window.titleFree = \(free); window.titleEdge = \(edge)",completionHandler:nil)
        }
        if let g = geometry {
            frontendItem?.title = "私有管道已连接 · 对话区 \(Int(g[5]-g[4])) pt"
            return (max(navEdge ?? 0, ceil(g[4])), floor(g[5]))
        }
        frontendItem?.title = frontend.status
        guard AXIsProcessTrusted(), trackedPID == trackedAXPID, let window = trackedWindow else {
            layoutStatus = "已找到窗口，但尚未取得辅助功能窗口或管道布局。"
            return nil
        }
        let left = navEdge ?? 0
        if !layoutScanInFlight && now >= nextLayoutScan {
            layoutScanInFlight = true
            nextLayoutScan = now + 0.45
            let app = trackedApp
            layoutQueue.async { [weak self] in
                guard let self else { return }
                if let app {
                    // Chromium builds the web accessibility tree only after an AX client asks for it.
                    _ = AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
                    _ = AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
                }
                let result = self.findConversationDivider(in: window, bounds: windowBounds)
                let composer = self.findComposer(in: window, bounds: windowBounds)
                DispatchQueue.main.async {
                    self.layoutScanInFlight = false
                    guard let current = self.trackedWindow, CFEqual(current, window) else { return }
                    self.sidebarDivider = result.sidebar
                    self.conversationDivider = result.right
                    self.composerEdges = composer

                }
            }
        }
        var paneLeft = left
        var paneRight = target.width
        if let divider = conversationDivider, let frame = axFrame(divider.element) {
            let edge = divider.isTab ? Self.tabBoundary(frame, inside: windowBounds, minX: left + 270)
                : Self.dividerWidth(frame, inside: windowBounds, minX: left + 270).map(floor)
            if let edge { paneRight = min(edge, target.width) }
        }
        if let composer = composerEdges, composer.left >= left, composer.right <= paneRight,
           composer.right - composer.left >= 220 {
            let margin = min(composer.left-left,paneRight-composer.right)
            paneLeft = navEdge == nil ? composer.left : composer.left-margin
            paneRight = navEdge == nil ? composer.right : composer.right+margin
        } else if navEdge == nil {
            layoutStatus = "辅助功能已读取窗口，但未识别到输入框或导航分隔线。"
            return nil
        }
        let lane = (left: max(left,ceil(paneLeft)), right: floor(paneRight))
        return lane
    }

    private func findComposer(in window: AXUIElement, bounds: CGRect) -> (left: CGFloat, right: CGFloat)? {
        var queue = [window]
        var index = 0
        var best: CGRect?
        while index < queue.count && index < 700 {
            let element = queue[index]
            index += 1
            let role = axValue(element, kAXRoleAttribute) as? String ?? ""
            if role == "AXTextArea" || role == "AXTextField" || role == "AXComboBox" {
                if let frame = axFrame(element), frame.width >= 220, frame.height >= 18,
                   frame.minY > bounds.minY + bounds.height * 0.5, frame.maxY <= bounds.maxY + 2,
                   frame.maxY > (best?.maxY ?? -.infinity) { best = frame }
                continue
            }
            if role == "AXStaticText" || role == "AXImage" { continue }
            if let children = axValue(element, kAXChildrenAttribute) as? [AXUIElement] {
                queue.append(contentsOf: children.prefix(120))
            }
        }
        return best.map { ($0.minX - bounds.minX, $0.maxX - bounds.minX) }
    }

    private static func dividerWidth(_ frame: CGRect, inside window: CGRect, minX: CGFloat = 420) -> CGFloat? {
        let x = frame.midX - window.minX
        guard frame.width < 44, frame.height >= 18,
              frame.minY <= window.minY + 105, frame.maxY > window.minY + 22,
              x >= max(420, minX), x <= window.width - 180 else { return nil }
        return x
    }

    private static func tabBoundary(_ frame: CGRect, inside window: CGRect, minX: CGFloat = 420) -> CGFloat? {
        let x = frame.minX - window.minX - 8
        guard frame.width > 19, frame.height >= 15, frame.minY >= window.minY - 2,
              frame.minY <= window.minY + 43, x >= max(420, minX), x <= window.width - 160 else { return nil }
        return floor(x)
    }

    private func findConversationDivider(in window: AXUIElement, bounds: CGRect) -> (sidebar: AXUIElement?, right: PaneBoundary?) {
        var queue = [window]
        var index = 0
        var sidebar: (AXUIElement, CGFloat)?
        var separator: (AXUIElement, CGFloat)?
        var firstTab: (AXUIElement, CGFloat)?
        while index < queue.count && index < 240 {
            let element = queue[index]
            index += 1
            let role = axValue(element, kAXRoleAttribute) as? String ?? ""
            if role == "AXSplitter" || role == "AXSeparator" || role == "AXSlider" {
                if let frame = axFrame(element) {
                    let x = frame.midX - bounds.minX
                    let label = [kAXDescriptionAttribute, kAXTitleAttribute, kAXHelpAttribute].compactMap {
                        axValue(element, $0) as? String
                    }.joined(separator: " ").lowercased()
                    let isWorkspace = label.contains("resize workspace panes") || label.contains("工作区窗格") || label.contains("工作区面板")
                    if !isWorkspace && frame.width < 44 && frame.height >= 120 && x >= 140 && x <= 380 && x < bounds.width * 0.42 {
                        if sidebar == nil || x < sidebar!.1 { sidebar = (element, x) }
                    }
                    let minRightX = max(420, (sidebar?.1 ?? 0) + 270)
                    if let width = Self.dividerWidth(frame, inside: bounds, minX: minRightX) {
                        if isWorkspace {
                            return (sidebar?.0, PaneBoundary(element: element, isTab: false))
                        }
                        let tall = frame.height >= min(150, bounds.height * 0.45)
                        if (role == "AXSplitter" || label.contains("resize panels") ||
                            (tall && label.contains("调整"))),
                           width > (separator?.1 ?? 0) {
                            separator = (element, width)
                        }
                    }
                }
            } else if role == "AXTab" || role == "AXRadioButton" || role == "AXTabGroup",
                      let frame = axFrame(element),
                      let width = Self.tabBoundary(frame, inside: bounds, minX: max(420, (sidebar?.1 ?? 0) + 270)),
                      width < (firstTab?.1 ?? .infinity) {
                firstTab = (element, width)
            }
            if ["AXGroup", "AXScrollArea", "AXLayoutArea"].contains(role),
               let frame = axFrame(element), frame.minY > bounds.minY + 114 { continue }
            if let children = axValue(element, kAXChildrenAttribute) as? [AXUIElement] {
                queue.append(contentsOf: children.prefix(105))
            }
        }
        if let separator { return (sidebar?.0, PaneBoundary(element: separator.0, isTab: false)) }
        return (sidebar?.0, firstTab.map { PaneBoundary(element: $0.0, isTab: true) })
    }

    private func findOldQuotaRail(in window: AXUIElement, near target: NSRect) -> Bool {
        guard let desktopTop = NSScreen.screens.first?.frame.maxY else { return false }
        let titleTop = desktopTop - target.maxY
        var queue = [window]
        var index = 0
        while index < queue.count && index < 110 {
            let element = queue[index]
            index += 1
            if let bounds = axFrame(element), bounds.minY > titleTop + 64 { continue }
            let role = axValue(element, kAXRoleAttribute) as? String
            if role == (kAXButtonRole as String) {
                let label = axValue(element, kAXDescriptionAttribute) as? String
                    ?? axValue(element, kAXTitleAttribute) as? String
                if label == "查看剩余额度", let bounds = axFrame(element),
                   bounds.width > 30, bounds.minY >= titleTop - 2, bounds.minY < titleTop + 45 { return true }
            }
            if let children = axValue(element, kAXChildrenAttribute) as? [AXUIElement] {
                queue.append(contentsOf: children.prefix(110))
            }
        }
        return false
    }

    private func updatePaw() {
        guard let button = status?.button else { return }
        let weekly = UserDefaults.standard.string(forKey:"period") == "week"
        let state = PawStatus.display(snapshot, weekly:weekly)
        button.image = PawStatus.image(remaining:state.remaining)
        button.toolTip = state.tip
        button.setAccessibilityLabel("额度，" + state.tip)
    }

    private func publish() {
        updatePaw()
        switch snapshot.source {
        case "push": sourceItem?.title = "额度来源：Codex 推送"
        case "read": sourceItem?.title = "额度来源：Codex 查询"
        case "session": sourceItem?.title = "额度来源：本机 Codex 会话"
        case "demo": sourceItem?.title = "演示数据"
        default: break
        }
        guard loaded, let data = try? JSONEncoder().encode(snapshot),
              let json = String(data: data, encoding: .utf8) else { return }
        web.evaluateJavaScript("window.receiveQuota(\(json))", completionHandler: nil)
    }

    private func installMenu() {
        let menu = NSMenu()
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.imagePosition = .imageOnly
        statusItem.menu = menu
        let source = menu.addItem(withTitle: "等待 Codex 额度", action: nil, keyEquivalent: "")
        sourceItem = source
        if !demo {
            menu.addItem(withTitle:"使用引导与权限…",action:#selector(showGuide),keyEquivalent:"").target = self
        }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        menu.addItem(withTitle: "General Usage Visualizer · " + version, action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        addPreference(menu, "布偶猫", key: "skin", value: "cat")
        addPreference(menu, "西高地", key: "skin", value: "dog")
        let periods = NSMenu()
        addPreference(periods, "5 小时额度", key: "period", value: "short")
        addPreference(periods, "每周额度", key: "period", value: "week")
        menu.addItem(withTitle: "跑道周期", action: nil, keyEquivalent: "").submenu = periods
        let placement = NSMenu()
        addPreference(placement, "沿用旧额度条", key: "quotaRail", value: "existing")
        addPreference(placement, "显示伴侣额度条", key: "quotaRail", value: "native")
        addPreference(placement, "自动识别", key: "quotaRail", value: "auto")
        menu.addItem(withTitle: "标题栏额度", action: nil, keyEquivalent: "").submenu = placement
        frontendItem = menu.addItem(withTitle:frontend.status,action:nil,keyEquivalent:"")
        frontend.onStatus = { [weak self] text in self?.frontendItem?.title = text }
        menu.addItem(withTitle:"以私有管道启动 Codex…",action:#selector(startFrontend),keyEquivalent:"").target = self
        let percent = NSMenu()
        addPreference(percent, "剩余百分比", key: "percentStyle", value: "remaining")
        addPreference(percent, "已用百分比", key: "percentStyle", value: "used")
        addPreference(percent, "剩余和已用", key: "percentStyle", value: "both")
        menu.addItem(withTitle: "百分比显示", action: nil, keyEquivalent: "").submenu = percent
        let time = NSMenu()
        addPreference(time, "距重置", key: "timeStyle", value: "countdown")
        addPreference(time, "截止时刻", key: "timeStyle", value: "deadline")
        addPreference(time, "同时显示", key: "timeStyle", value: "both")
        menu.addItem(withTitle: "重置时间显示", action: nil, keyEquivalent: "").submenu = time
        if demo {
            menu.addItem(withTitle: "模拟开始对话", action: #selector(startDemoTurn), keyEquivalent: "").target = self
            menu.addItem(withTitle: "模拟结束对话", action: #selector(endDemoTurn), keyEquivalent: "").target = self
            menu.addItem(withTitle: "测试模型消耗", action: #selector(consumeDemo), keyEquivalent: "").target = self
            menu.addItem(withTitle: "重置演示额度", action: #selector(resetDemo), keyEquivalent: "").target = self
        } else {
            menu.addItem(withTitle: "授权辅助功能…", action: #selector(promptAccessibility), keyEquivalent: "").target = self
        }
        menu.addItem(withTitle: "打开组件状态", action: #selector(showStartup), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "重启组件", action: #selector(restartCompanion), keyEquivalent: "").target = self
        menu.addItem(withTitle: "退出额度组件", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        status = statusItem
        updatePaw()
    }

    @objc private func restartCompanion() {
        guard !restartInProgress else { return }
        if let stream = frontend.inheritedStream, let executable = Bundle.main.executableURL {
            let replacement = Process()
            replacement.executableURL = executable
            replacement.arguments = ["--layout-stream"]
            replacement.standardInput = stream
            do {
                try replacement.run()
                NSApp.terminate(nil)
            } catch { NSAlert(error:error).runModal() }
            return
        }
        restartInProgress = true
        web.evaluateJavaScript("window.showRestartState(true)", completionHandler: nil)
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.activates = false
        configuration.arguments = CommandLine.arguments.dropFirst().filter { $0 == "--demo" }
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { [weak self] app, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier, error == nil {
                    NSApp.terminate(nil)
                } else {
                    self.restartInProgress = false
                    self.web.evaluateJavaScript("window.showRestartState(false)", completionHandler: nil)
                    let alert = NSAlert()
                    alert.messageText = "无法重启额度组件"
                    alert.informativeText = error?.localizedDescription ?? "macOS 没有启动新的组件进程。当前组件仍在运行。"
                    alert.addButton(withTitle: "好")
                    NSApp.activate(ignoringOtherApps: true)
                    alert.runModal()
                }
            }
        }
    }

    private func addPreference(_ menu: NSMenu, _ title: String, key: String, value: String) {
        let item = menu.addItem(withTitle: title, action: #selector(changePreference(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = [key, value]
    }

    @objc private func changePreference(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? [String], pair.count == 2 else { return }
        UserDefaults.standard.set(pair[1], forKey: pair[0])
        if pair[0] == "period" { updatePaw() }
        if pair[0] == "quotaRail" { nextTitleBarCheck = 0 }
        sendPreference(pair[0], pair[1])
    }

    private func sendPreference(_ key: String, _ value: String) {
        guard loaded, let data = try? JSONEncoder().encode([key, value]),
              let string = String(data: data, encoding: .utf8) else { return }
        web.evaluateJavaScript("window.preference(...\(string))", completionHandler: nil)
    }

    @objc private func promptAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    @objc private func startDemoTurn() { snapshot.active = true; publish() }
    @objc private func endDemoTurn() { snapshot.active = false; publish() }
    @objc private func consumeDemo() { demoUsed = min(100, demoUsed + 12); updateDemo() }
    @objc private func resetDemo() { demoUsed = 0; updateDemo() }

    private func updateDemo() {
        snapshot = QuotaSnapshot(
            short: Quota(["usedPercent": demoUsed, "resetsAt": Date().timeIntervalSince1970 + 6400, "windowDurationMins": 300]),
            week: Quota(["usedPercent": demoUsed / 4, "resetsAt": Date().timeIntervalSince1970 + 180000, "windowDurationMins": 10080]),
            source: "demo", active: snapshot.active)
        publish()
    }

    private static func codexBinary() -> URL? {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.openai.codex"),
              Trust.host(app) else { return nil }
        let paths = ["Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex", "Contents/Resources/codex"]
        for path in paths {
            let url = app.appendingPathComponent(path).resolvingSymlinksInPath()
            if url.path.hasPrefix(app.resolvingSymlinksInPath().path + "/"), Trust.valid(url, identifier:"codex") { return url }
        }
        return nil
    }

}

let app = NSApplication.shared
let delegate = Companion()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
