import AppKit

@MainActor
final class ShortcutSettingsWindow: NSWindowController {
    private let saveSettings: (ShortcutSettings) throws -> Void
    private let enabled = NSButton(checkboxWithTitle: "在标签组内启用快捷键", target: nil, action: nil)
    private let modifiers = NSSegmentedControl(
        labels: ShortcutSettings.modifierChoices.map { "\($0.symbol) \($0.name)" },
        trackingMode: .selectAny, target: nil, action: nil)
    private let numbers = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let cycle = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let save = NSButton(title: "保存", target: nil, action: nil)

    init(onSave: @escaping (ShortcutSettings) throws -> Void) {
        saveSettings = onSave
        let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 270),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = "键盘快捷键"
        panel.isReleasedWhenClosed = false
        super.init(window: panel)

        let heading = NSTextField(labelWithString: "修饰键（可多选）")
        heading.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium)
        heading.textColor = .secondaryLabelColor
        modifiers.setAccessibilityLabel("快捷键修饰键")
        modifiers.segmentDistribution = .fillProportionally
        for control in [enabled as NSControl, modifiers] {
            control.target = self
            control.action = #selector(refreshControls)
        }
        let reset = NSButton(title: "恢复默认", target: self, action: #selector(resetDefaults))
        let cancel = NSButton(title: "取消", target: self, action: #selector(close))
        cancel.keyEquivalent = "\u{1b}"
        save.target = self
        save.action = #selector(commit)
        save.keyEquivalent = "\r"
        let footer = NSStackView(views: [reset, NSView(), cancel, save])
        footer.orientation = .horizontal
        let stack = NSStackView(views: [enabled, heading, modifiers, numbers, cycle, footer])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.setCustomSpacing(18, after: enabled)
        stack.setCustomSpacing(5, after: heading)
        stack.setCustomSpacing(16, after: modifiers)
        stack.setCustomSpacing(20, after: cycle)
        guard let content = panel.contentView else { return }
        content.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -22),
            stack.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            footer.widthAnchor.constraint(equalTo: stack.widthAnchor),
            modifiers.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        panel.center()
    }

    required init?(coder: NSCoder) { fatalError("Use init(onSave:)") }

    func present(settings: ShortcutSettings) {
        if window?.isVisible != true { display(settings) }
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    private func display(_ settings: ShortcutSettings) {
        enabled.state = settings.enabled ? .on : .off
        numbers.state = settings.selectByNumber ? .on : .off
        cycle.state = settings.cycle ? .on : .off
        for (index, choice) in ShortcutSettings.modifierChoices.enumerated() {
            modifiers.setSelected(settings.modifiers.contains(choice.flag), forSegment: index)
        }
        refreshControls()
    }

    private var selectedFlags: CGEventFlags {
        var flags: CGEventFlags = []
        for (index, choice) in ShortcutSettings.modifierChoices.enumerated() where modifiers.isSelected(forSegment: index) {
            flags.insert(choice.flag)
        }
        return flags
    }

    @objc private func refreshControls() {
        let flags = selectedFlags
        let chord = ShortcutSettings.modifierChoices.filter { flags.contains($0.flag) }.map(\.symbol).joined()
        modifiers.isEnabled = enabled.state == .on
        numbers.isEnabled = modifiers.isEnabled
        cycle.isEnabled = modifiers.isEnabled
        numbers.title = "选择第 1–9 个标签　\(chord)1–9"
        let reverse = flags.contains(.maskShift) ? "" : "　／　上一个　\(chord)⇧Tab"
        cycle.title = "下一个标签　\(chord)Tab\(reverse)"
        save.isEnabled = !flags.isEmpty || !modifiers.isEnabled
        save.toolTip = save.isEnabled ? nil : "请选择至少一个修饰键"
    }

    @objc private func resetDefaults() { display(.default) }

    @objc private func commit() {
        let settings = ShortcutSettings(enabled: enabled.state == .on,
            modifiers: selectedFlags.isEmpty ? ShortcutSettings.default.modifiers : selectedFlags,
            selectByNumber: numbers.state == .on, cycle: cycle.state == .on)
        do {
            try saveSettings(settings)
            close()
        } catch {
            guard let window else { return }
            let alert = NSAlert()
            alert.messageText = "快捷键设置未保存"
            alert.informativeText = error.localizedDescription
            alert.beginSheetModal(for: window)
        }
    }
}
