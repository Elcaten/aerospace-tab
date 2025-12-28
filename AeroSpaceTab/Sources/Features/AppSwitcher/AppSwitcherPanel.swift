import AppKit
import AeroSpaceTabCore

/// A borderless panel that displays the app switcher UI showing individual windows
@MainActor
public final class AppSwitcherPanel: NSPanel {

    private let contentBox: NSBox
    private var windowViews: [NSView] = []
    private var selectedIndex: Int = 0
    private var renderStyle: RenderStyle = .horizontal

    public private(set) var windows: [WindowInfo] = []

    public init() {
        contentBox = NSBox()

        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 100),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        setupPanel()
        setupContentBox()
    }

    // MARK: - Public API

    /// Updates the panel with new windows and resets selection to first item
    public func setWindows(_ windows: [WindowInfo], renderStyle: RenderStyle = .horizontal) {
        self.windows = windows
        self.renderStyle = renderStyle
        self.selectedIndex = 0
        rebuildWindowViews()
        updateSelection()
        centerOnScreen()
    }

    /// Moves selection to the next window (wraps around)
    public func selectNext() {
        guard !windows.isEmpty else { return }
        selectedIndex = (selectedIndex + 1) % windows.count
        updateSelection()
        ensureSelectionVisible()
    }

    /// Moves selection to the previous window (wraps around)
    public func selectPrevious() {
        guard !windows.isEmpty else { return }
        selectedIndex = (selectedIndex - 1 + windows.count) % windows.count
        updateSelection()
        ensureSelectionVisible()
    }

    /// Returns the currently selected window, if any
    public var selectedWindow: WindowInfo? {
        guard !windows.isEmpty, selectedIndex < windows.count else { return nil }
        return windows[selectedIndex]
    }

    /// Shows the panel
    public func showPanel() {
        orderFrontRegardless()
    }

    /// Hides the panel
    public func hidePanel() {
        orderOut(nil)
    }

    // MARK: - Private Setup

    private func setupPanel() {
        isFloatingPanel = true
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    private func setupContentBox() {
        contentBox.boxType = .custom
        contentBox.fillColor = NSColor.windowBackgroundColor.withAlphaComponent(0.95)
        contentBox.cornerRadius = 12
        contentBox.borderWidth = 0
        contentBox.translatesAutoresizingMaskIntoConstraints = false

        contentView?.addSubview(contentBox)

        if let contentView = contentView {
            NSLayoutConstraint.activate([
                contentBox.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
                contentBox.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
                contentBox.topAnchor.constraint(equalTo: contentView.topAnchor),
                contentBox.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
            ])
        }
    }

    private func rebuildWindowViews() {
        // Remove existing views
        windowViews.forEach { $0.removeFromSuperview() }
        windowViews.removeAll()

        guard !windows.isEmpty else {
            setContentSize(NSSize(width: 200, height: 80))
            return
        }

        switch renderStyle {
        case .horizontal:
            buildHorizontalLayout()
        case .list:
            buildListLayout()
        }
    }

    // MARK: - Horizontal Layout

    private func buildHorizontalLayout() {
        let iconSize: CGFloat = 64
        let padding: CGFloat = 16
        let spacing: CGFloat = 12

        for windowInfo in windows {
            let iconView = HorizontalWindowView(windowInfo: windowInfo, size: iconSize)
            windowViews.append(iconView)
            contentBox.contentView?.addSubview(iconView)
        }

        // Layout horizontally
        var xOffset = padding
        for view in windowViews {
            view.frame = NSRect(
                x: xOffset,
                y: padding,
                width: iconSize,
                height: iconSize + 20 // Extra space for label
            )
            xOffset += iconSize + spacing
        }

        // Resize panel to fit
        let totalWidth = xOffset - spacing + padding
        let totalHeight = iconSize + 20 + (padding * 2)
        setContentSize(NSSize(width: totalWidth, height: totalHeight))
    }

    // MARK: - List Layout

    private func buildListLayout() {
        let rowHeight: CGFloat = 44
        let padding: CGFloat = 12
        let panelWidth: CGFloat = 400
        let maxVisibleRows = 10

        let visibleCount = min(windows.count, maxVisibleRows)

        for windowInfo in windows {
            let rowView = ListWindowRowView(windowInfo: windowInfo, width: panelWidth - (padding * 2), height: rowHeight)
            windowViews.append(rowView)
            contentBox.contentView?.addSubview(rowView)
        }

        // Layout vertically (top to bottom)
        var yOffset = padding + CGFloat(visibleCount - 1) * (rowHeight + 4)
        for (index, view) in windowViews.enumerated() {
            if index < visibleCount {
                view.frame = NSRect(
                    x: padding,
                    y: yOffset,
                    width: panelWidth - (padding * 2),
                    height: rowHeight
                )
                yOffset -= rowHeight + 4
            } else {
                // Hide views beyond visible count initially
                view.frame = NSRect(
                    x: padding,
                    y: -rowHeight,
                    width: panelWidth - (padding * 2),
                    height: rowHeight
                )
            }
        }

        // Resize panel to fit visible rows
        let totalHeight = CGFloat(visibleCount) * rowHeight + CGFloat(visibleCount - 1) * 4 + (padding * 2)
        setContentSize(NSSize(width: panelWidth, height: totalHeight))
    }

    private func updateSelection() {
        for (index, view) in windowViews.enumerated() {
            if let horizontalView = view as? HorizontalWindowView {
                horizontalView.isSelected = (index == selectedIndex)
            } else if let listView = view as? ListWindowRowView {
                listView.isSelected = (index == selectedIndex)
            }
        }
    }

    private func ensureSelectionVisible() {
        guard renderStyle == .list else { return }
        guard !windowViews.isEmpty else { return }

        let rowHeight: CGFloat = 44
        let padding: CGFloat = 12
        let maxVisibleRows = 10
        let visibleCount = min(windows.count, maxVisibleRows)

        // Calculate which rows should be visible based on selection
        let startIndex: Int
        if selectedIndex < visibleCount {
            startIndex = 0
        } else {
            startIndex = selectedIndex - visibleCount + 1
        }

        // Reposition views
        var yOffset = padding + CGFloat(visibleCount - 1) * (rowHeight + 4)
        for (index, view) in windowViews.enumerated() {
            if index >= startIndex && index < startIndex + visibleCount {
                view.frame = NSRect(
                    x: padding,
                    y: yOffset,
                    width: frame.width - (padding * 2),
                    height: rowHeight
                )
                yOffset -= rowHeight + 4
                view.isHidden = false
            } else {
                view.isHidden = true
            }
        }
    }

    private func centerOnScreen() {
        guard let screen = NSScreen.main else { return }
        let screenFrame = screen.visibleFrame
        let panelFrame = frame

        let x = screenFrame.midX - (panelFrame.width / 2)
        let y = screenFrame.midY - (panelFrame.height / 2)

        setFrameOrigin(NSPoint(x: x, y: y))
    }
}

// MARK: - HorizontalWindowView

/// A view displaying a single window icon with label (for horizontal layout)
@MainActor
private final class HorizontalWindowView: NSView {

    private let imageView: NSImageView
    private let label: NSTextField
    private let selectionBox: NSBox
    private let windowInfo: WindowInfo

    var isSelected: Bool = false {
        didSet {
            selectionBox.isHidden = !isSelected
        }
    }

    init(windowInfo: WindowInfo, size: CGFloat) {
        self.windowInfo = windowInfo
        self.imageView = NSImageView()
        self.label = NSTextField(labelWithString: "")
        self.selectionBox = NSBox()

        super.init(frame: .zero)

        setupViews(size: size)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupViews(size: CGFloat) {
        // Selection background
        selectionBox.boxType = .custom
        selectionBox.fillColor = NSColor.selectedContentBackgroundColor.withAlphaComponent(0.3)
        selectionBox.cornerRadius = 8
        selectionBox.borderWidth = 2
        selectionBox.borderColor = NSColor.selectedContentBackgroundColor
        selectionBox.isHidden = true
        addSubview(selectionBox)

        // App icon
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.image = getAppIcon() ?? NSImage(systemSymbolName: "app.fill", accessibilityDescription: windowInfo.appName)
        addSubview(imageView)

        // Window title label (truncated)
        let displayTitle = windowInfo.windowTitle ?? windowInfo.appName
        label.stringValue = displayTitle
        label.alignment = .center
        label.font = NSFont.systemFont(ofSize: 10)
        label.textColor = .labelColor
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        addSubview(label)
    }

    private func getAppIcon() -> NSImage? {
        let runningApps = NSWorkspace.shared.runningApplications
        if let app = runningApps.first(where: { $0.localizedName == windowInfo.appName }) {
            return app.icon
        }
        return nil
    }

    override func layout() {
        super.layout()

        let iconSize = bounds.width - 8
        let labelHeight: CGFloat = 16

        selectionBox.frame = bounds.insetBy(dx: -4, dy: -4)

        imageView.frame = NSRect(
            x: (bounds.width - iconSize) / 2,
            y: labelHeight + 4,
            width: iconSize,
            height: iconSize
        )

        label.frame = NSRect(
            x: 0,
            y: 0,
            width: bounds.width,
            height: labelHeight
        )
    }
}

// MARK: - ListWindowRowView

/// A view displaying a single window as a row (for list layout)
@MainActor
private final class ListWindowRowView: NSView {

    private let imageView: NSImageView
    private let appNameLabel: NSTextField
    private let windowTitleLabel: NSTextField
    private let selectionBox: NSBox
    private let windowInfo: WindowInfo

    var isSelected: Bool = false {
        didSet {
            updateSelectionAppearance()
        }
    }

    init(windowInfo: WindowInfo, width: CGFloat, height: CGFloat) {
        self.windowInfo = windowInfo
        self.imageView = NSImageView()
        self.appNameLabel = NSTextField(labelWithString: "")
        self.windowTitleLabel = NSTextField(labelWithString: "")
        self.selectionBox = NSBox()

        super.init(frame: NSRect(x: 0, y: 0, width: width, height: height))

        setupViews()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupViews() {
        // Selection background
        selectionBox.boxType = .custom
        selectionBox.fillColor = NSColor.selectedContentBackgroundColor.withAlphaComponent(0.3)
        selectionBox.cornerRadius = 6
        selectionBox.borderWidth = 0
        selectionBox.isHidden = true
        addSubview(selectionBox)

        // App icon
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.image = getAppIcon() ?? NSImage(systemSymbolName: "app.fill", accessibilityDescription: windowInfo.appName)
        addSubview(imageView)

        // App name label (bold)
        appNameLabel.stringValue = windowInfo.appName
        appNameLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        appNameLabel.textColor = .labelColor
        appNameLabel.lineBreakMode = .byTruncatingTail
        appNameLabel.maximumNumberOfLines = 1
        addSubview(appNameLabel)

        // Window title label (secondary)
        windowTitleLabel.stringValue = windowInfo.windowTitle ?? ""
        windowTitleLabel.font = NSFont.systemFont(ofSize: 11)
        windowTitleLabel.textColor = .secondaryLabelColor
        windowTitleLabel.lineBreakMode = .byTruncatingTail
        windowTitleLabel.maximumNumberOfLines = 1
        addSubview(windowTitleLabel)
    }

    private func getAppIcon() -> NSImage? {
        let runningApps = NSWorkspace.shared.runningApplications
        if let app = runningApps.first(where: { $0.localizedName == windowInfo.appName }) {
            return app.icon
        }
        return nil
    }

    private func updateSelectionAppearance() {
        selectionBox.isHidden = !isSelected
        appNameLabel.textColor = isSelected ? .white : .labelColor
        windowTitleLabel.textColor = isSelected ? NSColor.white.withAlphaComponent(0.8) : .secondaryLabelColor

        if isSelected {
            selectionBox.fillColor = NSColor.selectedContentBackgroundColor
        }
    }

    override func layout() {
        super.layout()

        let iconSize: CGFloat = 32
        let padding: CGFloat = 8
        let textX = padding + iconSize + 10

        selectionBox.frame = bounds

        imageView.frame = NSRect(
            x: padding,
            y: (bounds.height - iconSize) / 2,
            width: iconSize,
            height: iconSize
        )

        let textWidth = bounds.width - textX - padding

        // If there's a window title, show both labels stacked
        if let title = windowInfo.windowTitle, !title.isEmpty {
            let appNameHeight: CGFloat = 16
            let titleHeight: CGFloat = 14
            let totalTextHeight = appNameHeight + titleHeight + 2
            let textY = (bounds.height - totalTextHeight) / 2

            windowTitleLabel.frame = NSRect(
                x: textX,
                y: textY,
                width: textWidth,
                height: titleHeight
            )

            appNameLabel.frame = NSRect(
                x: textX,
                y: textY + titleHeight + 2,
                width: textWidth,
                height: appNameHeight
            )
        } else {
            // Just show app name centered
            appNameLabel.frame = NSRect(
                x: textX,
                y: (bounds.height - 18) / 2,
                width: textWidth,
                height: 18
            )
            windowTitleLabel.frame = .zero
        }
    }
}
