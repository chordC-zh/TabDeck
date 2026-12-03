import AppKit

enum AppSettings {
    static let selectionStyleKey = "tabSelectionEffect"
    static var selectionStyle: TabSelectionStyle {
        get { TabSelectionStyle(rawValue: UserDefaults.standard.integer(forKey: selectionStyleKey)) ?? .off }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: selectionStyleKey) }
    }

    static let tabWidthKey = "tabPreferredWidth"
    private static let colorsKey = "windowTabColors"

    static var tabWidth: TabWidth {
        get { TabWidth(rawValue: UserDefaults.standard.integer(forKey: tabWidthKey)) ?? .standard }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: tabWidthKey) }
    }

    static func color(for key: String) -> TabColor {
        let colors = UserDefaults.standard.dictionary(forKey: colorsKey) as? [String: String]
        return colors?[key].flatMap(TabColor.init(rawValue:)) ?? .standard
    }

    static func save(_ color: TabColor, for key: String) {
        var colors = UserDefaults.standard.dictionary(forKey: colorsKey) as? [String: String] ?? [:]
        // Remove preferences for closed windows when writing the palette.
        if let rows = CGWindowListCopyWindowInfo(.optionAll, 0) as? [[String: Any]] {
            let ids = Set(rows.compactMap { ($0[kCGWindowNumber as String] as? NSNumber)?.stringValue })
            colors = colors.filter { ids.contains(String($0.key.split(separator: "/").last ?? "")) }
        }
        colors[key] = color == .standard ? nil : color.rawValue
        UserDefaults.standard.set(colors, forKey: colorsKey)
    }

    private static let autoAddNewWindowsToStackKey = "autoAddNewWindowsToStack"
    private static let alwaysUseCompactModeKey = "alwaysUseCompactMode"

    static var autoAddNewWindowsToStack: Bool {
        get { UserDefaults.standard.bool(forKey: autoAddNewWindowsToStackKey) }
        set { UserDefaults.standard.set(newValue, forKey: autoAddNewWindowsToStackKey) }
    }

    /// Force the compact corner strip even when there is room above.
    static var alwaysUseCompactMode: Bool {
        get { UserDefaults.standard.bool(forKey: alwaysUseCompactModeKey) }
        set { UserDefaults.standard.set(newValue, forKey: alwaysUseCompactModeKey) }
    }
}
