import AppKit
import AeroSpaceTabCore

/// A borderless panel that displays the app switcher UI showing individual windows
@MainActor
public final class AppSwitcherPanel: NSPanel {

    private let contentBox: NSBox
    private var windowViews: [WindowIconView] = []
    private var selectedIndex: Int = 0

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
    public func setWindows(_ windows: [WindowInfo]) {
        self.windows = windows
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
    }

    /// Moves selection to the previous window (wraps around)
    public func selectPrevious() {
        guard !windows.isEmpty else { return }
        selectedIndex = (selectedIndex - 1 + windows.count) % windows.count
        updateSelection()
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

        // Create new window icon views
        let iconSize: CGFloat = 64
        let padding: CGFloat = 16
        let spacing: CGFloat = 12

        for window in windows {
            let iconView = WindowIconView(windowInfo: window, size: iconSize)
            windowViews.append(iconView)
            contentBox.contentView?.addSubview(iconView)
        }

        // Layout horizontally
        var xOffset = padding
        for iconView in windowViews {
            iconView.frame = NSRect(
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

    private func updateSelection() {
        for (index, iconView) in windowViews.enumerated() {
            iconView.isSelected = (index == selectedIndex)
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

// MARK: - WindowIconView

/// A view displaying a single window icon with label
@MainActor
private final class WindowIconView: NSView {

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

        // App icon (from running application)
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
