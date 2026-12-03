import SwiftUI

struct TabItemView: View {
    let tab: TabDescriptor
    let isActive: Bool
    let isHovered: Bool
    let width: CGFloat
    var selectionStyle: TabSelectionStyle = .off
    var panelVisible = true
    let onClose: () -> Void

    @State private var closeHovered = false

    var body: some View {
        ZStack {
            HStack(spacing: 6) {
                if selectionStyle == .chase, width >= 42 {
                    ZStack {
                        if isActive { TabSelectionEffect(style: .chase, visible: panelVisible) }
                    }
                    .frame(width: 17, height: 12)
                }
                if width >= Theme.iconSize { icon }

                if width >= 60 {
                    Text(tab.appName)
                        .font(.system(size: Theme.titleSize, weight: isActive ? .semibold : .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundStyle(.white.opacity(textOpacity))
                        .shadow(color: isActive && (selectionStyle == .tide || selectionStyle == .fusion)
                                ? .black.opacity(0.75) : .clear, radius: 1, y: 0.5)
                }
            }
            .padding(.horizontal, width >= 100 ? 24 : 0)

            if isHovered && width >= 100 {
                HStack {
                    closeButton
                    Spacer(minLength: 0)
                }
                .padding(.leading, 8)
            }
        }
        .frame(width: width, height: Theme.tabHeight)
        .clipped()
        .overlay(alignment: .bottom) {
            if selectionStyle == .chase, isActive, width < 42 {
                TabSelectionEffect(style: .chase, visible: panelVisible)
                    .frame(width: min(width, 15), height: 5)
            }
        }
        .background {
            if isActive, selectionStyle != .off, selectionStyle != .chase {
                TabSelectionEffect(style: selectionStyle, visible: panelVisible)
            }
        }
        .pillHighlight(isActive: isActive, isHovered: isHovered, tint: tab.color.tint, silver: isActive && selectionStyle == .silver)
        .contentShape(Rectangle())
        .accessibilityLabel(tab.appName)
        .accessibilityHint(tab.title)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    @ViewBuilder
    private var icon: some View {
        if let img = tab.appIcon() {
            Image(nsImage: img)
                .resizable()
                .frame(width: Theme.iconSize, height: Theme.iconSize)
        } else {
            RoundedRectangle(cornerRadius: 3)
                .fill(.white.opacity(0.2))
                .frame(width: Theme.iconSize, height: Theme.iconSize)
        }
    }

    private var closeButton: some View {
        Button(action: onClose) {
            Image(systemName: "xmark")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.white.opacity(closeHovered ? 0.95 : 0.6))
                .frame(width: 15, height: 15)
                .background(
                    Circle().fill(.white.opacity(closeHovered ? 0.18 : 0.0))
                )
        }
        .buttonStyle(.plain)
        .onHover { closeHovered = $0 }
    }

    private var textOpacity: Double {
        if isActive { return Theme.textActive }
        if isHovered { return Theme.textHover }
        return Theme.textIdle
    }
}

private extension View {
    func pillHighlight(isActive: Bool, isHovered: Bool, tint: Color?, silver: Bool) -> some View {
        let shape = Capsule(style: .continuous)
        let fill = isActive ? Theme.fillActive : (isHovered ? Theme.fillHover : Theme.fillIdle)
        let base = tint ?? .white
        let opacity = tint == nil ? fill : (isActive ? 0.54 : isHovered ? 0.38 : 0.28)
        return self
            .background(shape.fill(base.opacity(opacity)))
            .overlay {
                if !silver {
                    let strokeOpacity = tint == nil ? (isActive ? Theme.strokeActive : Theme.strokeIdle)
                                                    : (isActive ? 0.95 : 0.54)
                    shape.stroke(base.opacity(strokeOpacity), lineWidth: 1)
                }
            }
    }
}
