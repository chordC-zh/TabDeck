import CoreGraphics
import Foundation

/// Keyboard-shortcut preferences, sourced from `~/.config/tabbed.toml`.
struct ShortcutSettings: Equatable {
    /// Master switch for all keyboard shortcuts.
    var enabled: Bool
    /// Modifier(s) held alongside the number / Tab keys.
    var modifiers: CGEventFlags
    /// `modifier`+1…9 selects the Nth tab in the focused group.
    var selectByNumber: Bool
    /// `modifier`+Tab / `modifier`+Shift+Tab cycle through the focused group.
    var cycle: Bool

    static let modifierChoices: [(name: String, symbol: String, token: String, flag: CGEventFlags)] = [
        ("Control", "⌃", "ctrl", .maskControl), ("Option", "⌥", "alt", .maskAlternate),
        ("Shift", "⇧", "shift", .maskShift), ("Command", "⌘", "cmd", .maskCommand),
        ("Fn", "fn", "fn", .maskSecondaryFn)
    ]

    static let `default` = ShortcutSettings(
        enabled: true,
        modifiers: .maskAlternate,
        selectByNumber: true,
        cycle: true
    )
}

/// Top-level user configuration.
struct TabbedConfig: Equatable {
    var shortcuts: ShortcutSettings

    static let `default` = TabbedConfig(shortcuts: .default)
}

extension TabbedConfig {
    /// `~/.config/tabbed.toml`, or the path in `TABBED_CONFIG` when set.
    static var configURL: URL {
        if let override = ProcessInfo.processInfo.environment["TABBED_CONFIG"], !override.isEmpty {
            return URL(fileURLWithPath: (override as NSString).expandingTildeInPath)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/tabbed.toml")
    }

    static func saveShortcuts(_ settings: ShortcutSettings) throws {
        let url = configURL.resolvingSymlinksInPath()
        let current: String
        do {
            current = try String(contentsOf: url, encoding: .utf8)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            current = ""
        }
        let modifiers = ShortcutSettings.modifierChoices
            .filter { settings.modifiers.contains($0.flag) }.map(\.token).joined(separator: "+")
        let values = [
            ("enabled", String(settings.enabled)),
            ("modifier", "\"\(modifiers)\""),
            ("select_by_number", String(settings.selectByNumber)),
            ("cycle", String(settings.cycle))
        ]
        let updated = TOML.updating(table: "keybindings", values: values, in: current)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try updated.write(to: url, atomically: true, encoding: .utf8)
    }

    /// Load and parse the config file, falling back to defaults when it is
    /// missing or unreadable. Unknown or malformed keys are ignored so a
    /// partial file still applies the values it does set.
    static func load() -> TabbedConfig {
        guard let text = try? String(contentsOf: configURL, encoding: .utf8) else {
            return .default
        }
        return parse(text)
    }

    static func parse(_ text: String) -> TabbedConfig {
        let tables = TOML.parse(text)
        let keybindings = tables["keybindings"] ?? [:]

        var shortcuts = ShortcutSettings.default
        if let value = keybindings["enabled"]?.boolValue {
            shortcuts.enabled = value
        }
        if let value = keybindings["select_by_number"]?.boolValue {
            shortcuts.selectByNumber = value
        }
        if let value = keybindings["cycle"]?.boolValue {
            shortcuts.cycle = value
        }
        if let raw = keybindings["modifier"]?.stringValue,
           let modifiers = parseModifiers(raw) {
            shortcuts.modifiers = modifiers
        }

        return TabbedConfig(shortcuts: shortcuts)
    }

    /// Translate a string like `"alt"` or `"ctrl+shift"` into event flags.
    /// Returns nil if any token is unrecognised, so the caller keeps its default.
    static func parseModifiers(_ text: String) -> CGEventFlags? {
        var flags: CGEventFlags = []
        for token in text.lowercased().split(whereSeparator: { "+, ".contains($0) }) {
            switch token {
            case "alt", "option", "opt": flags.insert(.maskAlternate)
            case "ctrl", "control": flags.insert(.maskControl)
            case "cmd", "command": flags.insert(.maskCommand)
            case "shift": flags.insert(.maskShift)
            case "fn", "function": flags.insert(.maskSecondaryFn)
            default: return nil
            }
        }
        return flags.isEmpty ? nil : flags
    }
}
