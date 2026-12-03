import SwiftUI

enum TabColor: String, CaseIterable {
    case standard, red, orange, yellow, green, teal, blue, purple, pink

    var title: String {
        switch self {
        case .standard: return "默认"
        case .red: return "红色"
        case .orange: return "橙色"
        case .yellow: return "黄色"
        case .green: return "绿色"
        case .teal: return "青色"
        case .blue: return "蓝色"
        case .purple: return "紫色"
        case .pink: return "粉色"
        }
    }

    var tint: Color? {
        switch self {
        case .standard: return nil
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .teal: return .teal
        case .blue: return .blue
        case .purple: return .purple
        case .pink: return .pink
        }
    }
}

enum TabWidth: Int, CaseIterable {
    case narrow = 160, standard = 220, wide = 280

    var title: String {
        switch self {
        case .narrow: return "紧凑（160 pt）"
        case .standard: return "标准（220 pt）"
        case .wide: return "宽（280 pt）"
        }
    }

    func layout(available: CGFloat, count: Int) -> (width: CGFloat, spacing: CGFloat) {
        let slots = CGFloat(max(count, 1))
        let span = max(0, available)
        let spacing = min(Theme.tabSpacing, span / slots * 0.1)
        return (min(CGFloat(rawValue), (span - (slots - 1) * spacing) / slots), spacing)
    }
}
