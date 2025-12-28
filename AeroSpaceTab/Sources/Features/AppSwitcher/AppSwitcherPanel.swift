import AppKit
import AeroSpaceTabCore

/// A borderless panel that displays the app switcher UI
@MainActor
public final class AppSwitcherPanel: NSPanel {

    private let contentBox: NSBox
    private var appViews: [AppIconView] = []
    private var selectedIndex: Int = 0

    public private(set) var apps: [AppGroup] = []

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

    /// Updates the panel with new apps and resets selection to first item
    public func setApps(_ apps: [AppGroup]) {
        self.apps = apps
        self.selectedIndex = 0
        rebuildAppViews()
        updateSelection()
        centerOnScreen()
    }

    /// Moves selection to the next app (wraps around)
    public func selectNext() {
        guard !apps.isEmpty else { return }
        selectedIndex = (selectedIndex + 1) % apps.count
        updateSelection()
    }

    /// Moves selection to the previous app (wraps around)
    public func selectPrevious() {
        guard !apps.isEmpty else { return }
        selectedIndex = (selectedIndex - 1 + apps.count) % apps.count
        updateSelection()
    }

    /// Returns the currently selected app, if any
    public var selectedApp: AppGroup? {
        guard !apps.isEmpty, selectedIndex < apps.count else { return nil }
        return apps[selectedIndex]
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

    private func rebuildAppViews() {
        // Remove existing views
        appViews.forEach { $0.removeFromSuperview() }
        appViews.removeAll()

        guard !apps.isEmpty else {
            setContentSize(NSSize(width: 200, height: 80))
            return
        }

        // Create new app icon views
        let iconSize: CGFloat = 64
        let padding: CGFloat = 16
        let spacing: CGFloat = 12

        for app in apps {
            let iconView = AppIconView(app: app, size: iconSize)
            appViews.append(iconView)
            contentBox.contentView?.addSubview(iconView)
        }

        // Layout horizontally
        var xOffset = padding
        for iconView in appViews {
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
        for (index, iconView) in appViews.enumerated() {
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

// MARK: - AppIconView

/// A view displaying a single app icon with label
@MainActor
private final class AppIconView: NSView {

    private let imageView: NSImageView
    private let label: NSTextField
    private let selectionBox: NSBox
    private let app: AppGroup

    var isSelected: Bool = false {
        didSet {
            selectionBox.isHidden = !isSelected
        }
    }

    init(app: AppGroup, size: CGFloat) {
        self.app = app
        self.imageView = NSImageView()
        self.label = NSTextField(labelWithString: app.appName)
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
        imageView.image = app.icon ?? NSImage(systemSymbolName: "app.fill", accessibilityDescription: app.appName)
        addSubview(imageView)

        // App name label
        label.alignment = .center
        label.font = NSFont.systemFont(ofSize: 10)
        label.textColor = .labelColor
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        addSubview(label)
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
