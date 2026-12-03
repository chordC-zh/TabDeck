import SwiftUI

struct TabStripView: View {
    @AppStorage(AppSettings.tabWidthKey) private var preferredWidth = TabWidth.standard.rawValue
    @AppStorage(AppSettings.selectionStyleKey) private var selectionStyle = TabSelectionStyle.off
    @ObservedObject var model: TabGroupViewModel
    @State private var hoveredID: WindowID?
    @State private var dragStartMouse: CGPoint?

    var body: some View {
        bar
            .contentShape(Rectangle())
            .simultaneousGesture(moveGesture)
            .animation(.easeOut(duration: 0.18), value: isShowingPill)
    }

    private var bar: some View {
        content.frame(height: Theme.stripHeight)
            .background(RoundedRectangle(cornerRadius: Theme.stripCornerRadius)
                .fill(Color(white: 0.13)))
    }

    private var isShowingPill: Bool { model.compact && !model.hovered }

    @ViewBuilder
    private var content: some View {
        if isShowingPill {
            compactPill.transition(.opacity)
        } else {
            HStack(spacing: 4) {
                StripButton(symbol: "minus.circle.fill", title: "最小化整组", tint: .systemYellow) {
                    model.onMinimize?()
                }
                .frame(width: 25)
                fullBar
            }
            .padding(.horizontal, 5)
            .buttonStyle(.plain)
            .transition(.opacity)
        }
    }

    private var fullBar: some View {
        GeometryReader { proxy in
            let plusWidth: CGFloat = 25
            let gap: CGFloat = 4
            let preset = TabWidth(rawValue: preferredWidth) ?? .standard
            let layout = preset.layout(available: proxy.size.width - plusWidth - gap, count: model.tabs.count)
            HStack(spacing: gap) {
                tabRow(width: layout.width, spacing: layout.spacing)
                StripButton(symbol: "plus", title: "添加窗口", tint: .labelColor) { model.onAdd?() }
                    .frame(width: plusWidth)
            }
        }
        .padding(Theme.stripPadding)
    }

    private func tabRow(width: CGFloat, spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            ForEach(model.tabs) { tab in
                TabItemView(
                    tab: tab,
                    isActive: tab.id == model.activeID,
                    isHovered: tab.id == hoveredID,
                    width: width,
                    selectionStyle: selectionStyle, panelVisible: model.panelVisible,
                    onClose: { model.close(tab.id) }
                )
                .onHover { hoveredID = $0 ? tab.id : (hoveredID == tab.id ? nil : hoveredID) }
                .onTapGesture { model.select(tab.id) }
                .contextMenu { actions(for: tab) }
            }
        }
        .frame(height: Theme.tabHeight)
    }

    private var compactPill: some View {
        HStack(spacing: 0) {
            ForEach(model.tabs) { tab in
                compactIcon(for: tab)
                    .contextMenu { actions(for: tab) }
            }
        }
        .padding(.horizontal, Theme.compactPillPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func compactIcon(for tab: TabDescriptor) -> some View {
        let isActive = tab.id == model.activeID
        Group {
            if let img = tab.appIcon() {
                Image(nsImage: img).resizable()
            } else {
                RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.2))
            }
        }
        .frame(width: Theme.compactIconSize, height: Theme.compactIconSize)
        .overlay(alignment: .bottomTrailing) {
            if let tint = tab.color.tint {
                Circle().fill(tint).frame(width: 6, height: 6)
                    .overlay(Circle().stroke(.black.opacity(0.65), lineWidth: 1))
            }
        }
        .offset(y: selectionStyle == .chase ? -2 : 0)
        .frame(width: Theme.compactIconSlot, height: Theme.tabHeight)
        .background {
            if isActive, selectionStyle != .off, selectionStyle != .chase {
                TabSelectionEffect(style: selectionStyle, visible: model.panelVisible)
            }
        }
        .overlay(alignment: .bottom) {
            if isActive, selectionStyle == .chase {
                TabSelectionEffect(style: .chase, visible: model.panelVisible).frame(width: 15, height: 5)
            }
        }
        .opacity(isActive ? 1.0 : 0.45)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private var moveGesture: some Gesture {
        // The panel moves during the drag, so use screen coordinates.
        DragGesture(minimumDistance: 3, coordinateSpace: .global)
            .onChanged { _ in
                let mouse = NSEvent.mouseLocation
                if dragStartMouse == nil {
                    dragStartMouse = mouse
                    model.moveBegan()
                }
                let start = dragStartMouse ?? mouse
                model.moveChanged(CGSize(width: mouse.x - start.x,
                                         height: mouse.y - start.y))
            }
            .onEnded { _ in
                dragStartMouse = nil
                model.moveEnded()
            }
    }

    @ViewBuilder
    private func actions(for tab: TabDescriptor) -> some View {
        Picker("标签颜色", selection: Binding(get: { tab.color }, set: { model.onColor?(tab.id, $0) })) {
            ForEach(TabColor.allCases, id: \.self) { color in
                Label {
                    Text(color.title)
                } icon: {
                    Image(systemName: color == .standard ? "circle" : "circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(color.tint ?? .secondary)
                }
                .tag(color)
            }
        }
        .pickerStyle(.inline)
        Divider()
        Button("移出标签组") { model.close(tab.id) }
    }

}

private struct StripButton: NSViewRepresentable {
    let symbol: String
    let title: String
    let tint: NSColor
    let action: () -> Void

    final class Button: NSButton {
        var handler: (() -> Void)?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        @objc func invoke() { handler?() }
    }

    func makeNSView(context: Context) -> Button {
        let button = Button()
        button.title = ""
        button.isBordered = false
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        button.imagePosition = .imageOnly
        button.contentTintColor = tint
        button.toolTip = title
        button.setAccessibilityLabel(title)
        button.target = button
        button.action = #selector(Button.invoke)
        return button
    }

    func updateNSView(_ button: Button, context: Context) { button.handler = action }
}
