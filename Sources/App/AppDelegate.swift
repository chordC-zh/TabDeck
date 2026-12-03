import AppKit
import ApplicationServices

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private let engine = AXWindowEngine()
    private lazy var controller = TabGroupController(engine: engine)
    private var started = false
    private var permissionTimer: Timer?
    private var choosing = false
    private lazy var shortcutWindow = ShortcutSettingsWindow { [weak self] settings in
        try self?.controller.saveShortcuts(settings)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.on.rectangle.angled",
                                     accessibilityDescription: "TabDeck")
        item.button?.toolTip = "TabDeck"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        controller.chooseWindows = { [weak self] group in self?.choose(group) }
        controller.onFailure = { [weak self] message in
            DispatchQueue.main.async { self?.inform(message) }
        }
        if AXIsProcessTrusted() {
            start()
        } else {
            let alert = NSAlert()
            alert.messageText = "允许 TabDeck 管理窗口"
            alert.informativeText = "请在「隐私与安全性 → 辅助功能」中打开 TabDeck。授权后会自动显示窗口选择器。"
            alert.addButton(withTitle: "前往设置")
            alert.addButton(withTitle: "稍后")
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn { requestPermission() }
            permissionTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { if AXIsProcessTrusted() { self?.start() } }
            }
        }
    }

    private func start() {
        guard !started else { return }
        permissionTimer?.invalidate()
        started = true
        controller.start()
        DispatchQueue.main.async { [weak self] in self?.choose(nil) }
    }

    @objc private func requestPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if started && AXIsProcessTrusted() {
            menu.addItem(withTitle: "选择窗口，新建标签组…", action: #selector(createGroup), keyEquivalent: "").target = self
            for group in controller.groups {
                let title = group.windows.map(\.appName).joined(separator: " · ")
                let label = group.isMinimized ? "恢复" : "显示"
                let item = menu.addItem(withTitle: "\(label)　\(title)", action: #selector(showGroup(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = group
            }
            menu.addItem(.separator())
            let preferences = NSMenu()
            preferences.addItem(withTitle: "标签初始宽度", action: nil, keyEquivalent: "").submenu = tabWidthMenu()
            preferences.addItem(withTitle: "选中态", action: nil, keyEquivalent: "").submenu = selectionStyleMenu()
            let automatic = preferences.addItem(withTitle: "自动添加新窗口", action: #selector(toggleAutoAdd), keyEquivalent: "")
            automatic.target = self
            automatic.state = controller.autoAddNewWindowsToStack ? .on : .off
            let compact = preferences.addItem(withTitle: "使用紧凑标签栏", action: #selector(toggleCompact), keyEquivalent: "")
            compact.target = self
            compact.state = controller.alwaysUseCompactMode ? .on : .off
            preferences.addItem(withTitle: "键盘快捷键…", action: #selector(editConfig), keyEquivalent: "").target = self
            menu.addItem(withTitle: "设置", action: nil, keyEquivalent: "").submenu = preferences
        } else {
            menu.addItem(withTitle: "开启辅助功能权限…", action: #selector(requestPermission), keyEquivalent: "").target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出并释放窗口", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if started {
            if let group = controller.mostRecentGroup { reveal(group) } else { choose(nil) }
        } else { requestPermission() }
        return true
    }

    func selectionStyleMenu() -> NSMenu {
        let menu = NSMenu()
        for style in TabSelectionStyle.allCases {
            let item = menu.addItem(withTitle: style.title, action: #selector(setSelectionStyle(_:)), keyEquivalent: "")
            item.tag = style.rawValue
            item.target = self
            item.state = style == AppSettings.selectionStyle ? .on : .off
        }
        return menu
    }

    @objc private func setSelectionStyle(_ sender: NSMenuItem) {
        if let style = TabSelectionStyle(rawValue: sender.tag) { AppSettings.selectionStyle = style }
    }

    func tabWidthMenu() -> NSMenu {
        let widths = NSMenu()
        for width in TabWidth.allCases {
            let item = widths.addItem(withTitle: width.title, action: #selector(setTabWidth(_:)), keyEquivalent: "")
            item.tag = width.rawValue
            item.target = self
            item.state = width == AppSettings.tabWidth ? .on : .off
        }
        return widths
    }

    @objc private func setTabWidth(_ sender: NSMenuItem) {
        if let width = TabWidth(rawValue: sender.tag) { AppSettings.tabWidth = width }
    }

    @objc private func toggleAutoAdd() { controller.setAutoAddNewWindowsToStack(!controller.autoAddNewWindowsToStack) }
    @objc private func toggleCompact() { controller.setAlwaysUseCompactMode(!controller.alwaysUseCompactMode) }
    @objc private func editConfig() { shortcutWindow.present(settings: TabbedConfig.load().shortcuts) }
    @objc private func createGroup() { choose(nil) }
    @objc private func showGroup(_ sender: NSMenuItem) {
        if let group = sender.representedObject as? TabGroup { reveal(group) }
    }

    private func reveal(_ group: TabGroup) {
        if group.isMinimized { controller.setGroupMinimized(false, group: group) }
        else if let window = group.activeWindow {
            controller.engine.activate(window)
            controller.selectTab(window.id, in: group)
        }
    }

    private func choose(_ group: TabGroup?) {
        guard !choosing else { return }
        choosing = true
        defer { choosing = false }
        let windows = engine.visibleWindows().filter { controller.group(containing: $0.id) == nil }
        let minimum = group == nil ? 2 : 1
        guard windows.count >= minimum else {
            inform("请先在当前桌面打开至少\(minimum)个尚未编组的普通窗口，再从菜单栏选择窗口。")
            return
        }
        let alert = NSAlert()
        alert.messageText = group == nil ? "选择要编组的窗口" : "添加窗口"
        alert.informativeText = group == nil ? "至少勾选两个窗口。" : "勾选要加入当前标签组的窗口。"
        let submit = alert.addButton(withTitle: group == nil ? "创建标签组" : "添加")
        alert.addButton(withTitle: "取消")
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 404, height: min(280, windows.count * 32)))
        scroll.hasVerticalScroller = true
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 380, height: windows.count * 32))
        var checks = [NSButton]()
        for (i, window) in windows.enumerated() {
            let button = NSButton(checkboxWithTitle: window.appName + "  ·  " + window.title, target: nil, action: nil)
            button.cell?.lineBreakMode = .byTruncatingTail
            button.toolTip = window.title
            button.frame = NSRect(x: 4, y: (windows.count - i - 1) * 32, width: 376, height: 32)
            content.addSubview(button)
            checks.append(button)
        }
        scroll.documentView = content
        content.scroll(NSPoint(x: 0, y: content.frame.height))
        alert.accessoryView = scroll
        let selection = WindowSelection(checks: checks, submit: submit, minimum: minimum)
        NSApp.activate(ignoringOtherApps: true)
        let response = withExtendedLifetime(selection) { alert.runModal() }
        guard response == .alertFirstButtonReturn else { return }
        let selected = zip(windows, checks).filter { $0.1.state == .on }.map { $0.0 }
            .filter { engine.liveness(of: $0) == .alive && controller.group(containing: $0.id) == nil && engine.minimized($0) == false }
        guard selected.count >= minimum else { inform("窗口已关闭或状态已改变，请重新选择。"); return }
        if let group {
            guard controller.groups.contains(where: { $0 === group }), !group.isMinimized else { return }
            for window in selected { controller.add(window, to: group) }
            reveal(group)
        } else {
            controller.formGroup(dragged: selected[1], target: selected[0])
            guard let newGroup = controller.group(containing: selected[0].id) else { inform("无法读取窗口位置，请重新选择。"); return }
            for window in selected.dropFirst(2) { controller.add(window, to: newGroup) }
            controller.selectTab(selected[0].id, in: newGroup)
        }
    }

    private func inform(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "TabDeck"
        alert.informativeText = message
        alert.addButton(withTitle: "好")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if started { controller.releaseGroups() }
    }
}

@MainActor
private final class WindowSelection: NSObject {
    let checks: [NSButton]
    let submit: NSButton
    let minimum: Int
    init(checks: [NSButton], submit: NSButton, minimum: Int) {
        self.checks = checks
        self.submit = submit
        self.minimum = minimum
        super.init()
        for check in checks {
            check.target = self
            check.action = #selector(update)
        }
        update()
    }
    @objc func update() { submit.isEnabled = checks.filter { $0.state == .on }.count >= minimum }
}
