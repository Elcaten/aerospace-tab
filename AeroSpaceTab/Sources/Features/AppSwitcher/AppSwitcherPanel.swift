import AeroSpaceTabCore
import AppKit
import CoreImage

// MARK: - Search Field Delegate Protocol

/// Delegate protocol for search field events
@MainActor
public protocol AppSwitcherSearchDelegate: AnyObject {
    func searchTextDidChange(_ text: String)
    func searchDidRequestClose()
}

// MARK: - App Switcher Panel

/// A borderless panel that displays the app switcher UI showing individual windows
@MainActor
public final class AppSwitcherPanel: NSPanel {

    // MARK: - Properties

    private let backgroundView = NSVisualEffectView()
    private let horizontalSelectionBlend = NSView()
    private let horizontalSelectionTint = NSView()
    private let contentBox: NSBox
    private let listContentMargins: NSSize
    private let searchField: NSTextField
    private let searchContainer: NSView
    private let screenVisibleFrame: @MainActor () -> NSRect?
    private let selectedTitleLabel = NSTextField(labelWithString: "")
    private var windowViews: [NSView] = []
    private var selectedIndex: Int = 0
    private var renderStyle: RenderStyle = .horizontal
    private var showsWorkspaceBadges = true

    /// All windows (unfiltered)
    private var allWindows: [WindowInfo] = []

    /// Currently displayed windows (filtered)
    public private(set) var windows: [WindowInfo] = []

    /// Current search/filter text
    public private(set) var searchText: String = ""

    /// Whether search is active
    public var isSearchActive: Bool {
        !searchText.isEmpty
    }

    // MARK: - Initialization

    public convenience init() {
        self.init(screenVisibleFrame: { NSScreen.main?.visibleFrame })
    }

    init(screenVisibleFrame: @escaping @MainActor () -> NSRect?) {
        self.screenVisibleFrame = screenVisibleFrame
        let box = NSBox()
        box.boxType = .custom
        box.borderWidth = 0
        box.cornerRadius = HorizontalLayout.panelCornerRadius
        contentBox = box
        listContentMargins = box.contentViewMargins
        searchField = NSTextField()
        searchContainer = NSView()

        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 100),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        setupPanel()
        setupContentBox()
        setupHorizontalSelection()
        updateBackgroundMask()
        setupSearchField()
        setupSelectedTitleLabel()
    }

    // MARK: - Public API

    /// Updates the panel with new windows and resets selection to first item
    public func setWindows(
        _ windows: [WindowInfo],
        renderStyle: RenderStyle = .horizontal,
        showsWorkspaceBadges: Bool = true
    ) {
        self.allWindows = windows
        self.renderStyle = renderStyle
        self.showsWorkspaceBadges = showsWorkspaceBadges
        // AppKit draws an outline with the window shadow.
        hasShadow = renderStyle == .list
        contentBox.contentViewMargins = renderStyle == .horizontal ? .zero : listContentMargins
        contentBox.cornerRadius =
            renderStyle == .horizontal ? HorizontalLayout.panelCornerRadius : 12
        self.searchText = ""
        self.searchField.stringValue = ""
        self.windows = windows
        self.selectedIndex = 0
        refreshWindowViews()
    }

    /// Filters windows based on search text
    public func filterWindows(with searchText: String) {
        self.searchText = searchText

        if searchText.isEmpty {
            windows = allWindows
        } else {
            let lowercasedSearch = searchText.lowercased()
            windows = allWindows.filter { window in
                // Match against app name
                if window.appName.lowercased().contains(lowercasedSearch) {
                    return true
                }
                // Match against window title
                if let title = window.windowTitle,
                    title.lowercased().contains(lowercasedSearch)
                {
                    return true
                }
                // Fuzzy match - check if all characters appear in order
                if fuzzyMatch(searchText: lowercasedSearch, in: window.appName.lowercased()) {
                    return true
                }
                if let title = window.windowTitle,
                    fuzzyMatch(searchText: lowercasedSearch, in: title.lowercased())
                {
                    return true
                }
                return false
            }
        }

        selectedIndex = 0
        refreshWindowViews()
    }

    /// Clears the search filter
    public func clearSearch() {
        searchText = ""
        searchField.stringValue = ""
        windows = allWindows
        selectedIndex = 0
        refreshWindowViews()
    }

    /// Handles a character typed by the user
    public func handleCharacterInput(_ character: String) {
        let newSearchText = searchText + character
        searchField.stringValue = newSearchText
        filterWindows(with: newSearchText)
    }

    /// Handles backspace key
    public func handleBackspace() {
        guard !searchText.isEmpty else { return }
        let newSearchText = String(searchText.dropLast())
        searchField.stringValue = newSearchText
        filterWindows(with: newSearchText)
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

    /// Selects a window by index and returns whether that position exists.
    public func selectIndex(_ index: Int) -> Bool {
        guard windows.indices.contains(index) else { return false }
        selectedIndex = index
        updateSelection()
        ensureSelectionVisible()
        return true
    }

    /// Returns the currently selected window, if any
    public var selectedWindow: WindowInfo? {
        guard !windows.isEmpty, selectedIndex < windows.count else { return nil }
        return windows[selectedIndex]
    }

    /// Returns the index of a window, if visible
    public func indexOfWindow(_ windowId: Int) -> Int? {
        return windows.firstIndex(where: { $0.windowId == windowId })
    }

    /// Shows the panel
    public func showPanel() {
        orderFrontRegardless()
    }

    /// Hides the panel
    public func hidePanel() {
        orderOut(nil)
        clearSearch()
    }

    // MARK: - Private Setup

    private func setupPanel() {
        isFloatingPanel = true
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        backgroundView.material = .hudWindow
        backgroundView.blendingMode = .behindWindow
        backgroundView.state = .active
        contentView = backgroundView
    }

    private func setupContentBox() {
        contentBox.fillColor = .clear
        contentBox.translatesAutoresizingMaskIntoConstraints = false
        backgroundView.addSubview(contentBox)

        NSLayoutConstraint.activate([
            contentBox.leadingAnchor.constraint(equalTo: backgroundView.leadingAnchor),
            contentBox.trailingAnchor.constraint(equalTo: backgroundView.trailingAnchor),
            contentBox.topAnchor.constraint(equalTo: backgroundView.topAnchor),
            contentBox.bottomAnchor.constraint(equalTo: backgroundView.bottomAnchor),
        ])
    }

    private func setupHorizontalSelection() {
        // Keep both views directly above the HUD material so the blend can use it.
        for view in [horizontalSelectionBlend, horizontalSelectionTint] {
            view.wantsLayer = true
            view.isHidden = true
            backgroundView.addSubview(view, positioned: .below, relativeTo: contentBox)
        }

        horizontalSelectionBlend.layer?.backgroundColor =
            NSColor.black.withAlphaComponent(0.75).cgColor
        horizontalSelectionBlend.layer?.compositingFilter = CIFilter(name: "CISoftLightBlendMode")
        horizontalSelectionTint.layer?.backgroundColor =
            NSColor.black.withAlphaComponent(0.075).cgColor
    }

    private func updateBackgroundMask() {
        let size = backgroundView.bounds.size
        guard size.width > 0, size.height > 0 else {
            backgroundView.maskImage = nil
            return
        }

        let radius = min(contentBox.cornerRadius, min(size.width, size.height) / 2)
        backgroundView.maskImage = NSImage(size: size, flipped: false) { bounds in
            NSColor.white.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
            return true
        }
    }

    private func setupSearchField() {
        searchContainer.translatesAutoresizingMaskIntoConstraints = false
        searchContainer.isHidden = true

        // Search icon
        let searchIcon = NSImageView()
        searchIcon.image = NSImage(
            systemSymbolName: "magnifyingglass", accessibilityDescription: "Search")
        searchIcon.contentTintColor = .secondaryLabelColor
        searchIcon.translatesAutoresizingMaskIntoConstraints = false
        searchContainer.addSubview(searchIcon)

        // Search field styling
        searchField.isEditable = false  // We handle input manually
        searchField.isSelectable = false
        searchField.isBordered = false
        searchField.backgroundColor = .clear
        searchField.font = NSFont.systemFont(ofSize: 14)
        searchField.textColor = .labelColor
        searchField.placeholderString = "Type to search..."
        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchContainer.addSubview(searchField)

        contentBox.contentView?.addSubview(searchContainer)

        NSLayoutConstraint.activate([
            searchIcon.leadingAnchor.constraint(equalTo: searchContainer.leadingAnchor),
            searchIcon.centerYAnchor.constraint(equalTo: searchContainer.centerYAnchor),
            searchIcon.widthAnchor.constraint(equalToConstant: 16),
            searchIcon.heightAnchor.constraint(equalToConstant: 16),

            searchField.leadingAnchor.constraint(equalTo: searchIcon.trailingAnchor, constant: 6),
            searchField.trailingAnchor.constraint(equalTo: searchContainer.trailingAnchor),
            searchField.centerYAnchor.constraint(equalTo: searchContainer.centerYAnchor),
        ])
    }

    private func setupSelectedTitleLabel() {
        selectedTitleLabel.alignment = .center
        selectedTitleLabel.font = .systemFont(ofSize: 10)
        selectedTitleLabel.textColor = .labelColor
        selectedTitleLabel.lineBreakMode = .byTruncatingTail
        selectedTitleLabel.maximumNumberOfLines = 1
        selectedTitleLabel.isHidden = true
        contentBox.contentView?.addSubview(selectedTitleLabel)
    }

    // MARK: - Fuzzy Matching

    private func fuzzyMatch(searchText: String, in text: String) -> Bool {
        var searchIndex = searchText.startIndex
        var textIndex = text.startIndex

        while searchIndex < searchText.endIndex && textIndex < text.endIndex {
            if searchText[searchIndex] == text[textIndex] {
                searchIndex = searchText.index(after: searchIndex)
            }
            textIndex = text.index(after: textIndex)
        }

        return searchIndex == searchText.endIndex
    }

    // MARK: - Layout Building

    private func refreshWindowViews() {
        let screenFrame = screenVisibleFrame().map { visibleFrame in
            guard renderStyle == .horizontal else { return visibleFrame }

            let screenMargin = HorizontalLayout.iconSize * 0.15
            // AppKit rounds panel widths up and frame origins down to whole points.
            var frame = visibleFrame
            frame.origin.x = ceil(visibleFrame.minX + screenMargin)
            frame.size.width = max(0, floor(visibleFrame.maxX - screenMargin) - frame.minX)
            return frame
        }
        rebuildWindowViews(availableWidth: screenFrame?.width)
        backgroundView.layoutSubtreeIfNeeded()
        updateBackgroundMask()
        updateSelection()
        searchContainer.isHidden = searchText.isEmpty
        if let screenFrame {
            center(on: screenFrame)
        }
    }

    private func rebuildWindowViews(availableWidth: CGFloat?) {
        // Remove existing views
        windowViews.forEach { $0.removeFromSuperview() }
        windowViews.removeAll()

        guard !windows.isEmpty else {
            let emptyWidth: CGFloat = 300
            let width =
                renderStyle == .horizontal
                ? min(emptyWidth, availableWidth ?? emptyWidth) : emptyWidth
            setContentSize(NSSize(width: width, height: 80))
            if renderStyle == .horizontal && isSearchActive {
                positionHorizontalSearchField(panelWidth: width, y: 48)
            }
            showEmptyState()
            return
        }

        hideEmptyState()

        switch renderStyle {
        case .horizontal:
            buildHorizontalLayout(availableWidth: availableWidth)
        case .list:
            buildListLayout()
        }
    }

    private var emptyStateLabel: NSTextField?

    private func showEmptyState() {
        if emptyStateLabel == nil {
            let label = NSTextField(labelWithString: "")
            label.alignment = .center
            label.font = NSFont.systemFont(ofSize: 13)
            label.textColor = .secondaryLabelColor
            label.translatesAutoresizingMaskIntoConstraints = false
            contentBox.contentView?.addSubview(label)
            emptyStateLabel = label

            if let contentView = contentBox.contentView {
                NSLayoutConstraint.activate([
                    label.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
                    label.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
                ])
            }
        }

        if searchText.isEmpty {
            emptyStateLabel?.stringValue = "No windows in workspace"
        } else {
            emptyStateLabel?.stringValue = "No windows match \"\(searchText)\""
        }
        emptyStateLabel?.isHidden = false
    }

    private func hideEmptyState() {
        emptyStateLabel?.isHidden = true
    }

    // MARK: - Horizontal Layout

    private func buildHorizontalLayout(availableWidth: CGFloat?) {
        let count = CGFloat(windows.count)
        let preferredWidth =
            HorizontalLayout.highlightSize * count + HorizontalLayout.sidePadding * 2
        let totalWidth = min(preferredWidth, availableWidth ?? preferredWidth)
        let sidePadding = HorizontalLayout.sidePadding(for: totalWidth)
        let itemWidth = (totalWidth - sidePadding * 2) / count
        let scale = itemWidth / HorizontalLayout.highlightSize
        let rowTop = HorizontalLayout.titleHeight + itemWidth
        let searchHeight: CGFloat = isSearchActive ? 32 : 0
        let totalHeight = rowTop + HorizontalLayout.topPadding * scale + searchHeight
        contentBox.cornerRadius = HorizontalLayout.panelCornerRadius * scale
        setContentSize(NSSize(width: totalWidth, height: totalHeight))

        for (index, windowInfo) in windows.enumerated() {
            let itemFrame = NSRect(
                x: sidePadding + CGFloat(index) * itemWidth,
                y: HorizontalLayout.titleHeight,
                width: itemWidth,
                height: itemWidth
            )
            let item = HorizontalWindowView(
                windowInfo: windowInfo,
                index: index,
                workspaceBadgeText: showsWorkspaceBadges ? windowInfo.workspace : nil,
                frame: itemFrame
            )
            windowViews.append(item)
            contentBox.contentView?.addSubview(item)
        }

        if isSearchActive {
            positionHorizontalSearchField(panelWidth: totalWidth, y: rowTop + searchHeight - 24)
        }
    }

    private func positionHorizontalSearchField(panelWidth: CGFloat, y: CGFloat) {
        let padding = HorizontalLayout.sidePadding(for: panelWidth)
        searchContainer.frame = NSRect(
            x: padding, y: y, width: panelWidth - padding * 2, height: 24)
    }

    // MARK: - List Layout

    private func buildListLayout() {
        let rowHeight: CGFloat = 44
        let padding: CGFloat = 12
        let panelWidth: CGFloat = 400
        let maxVisibleRows = 10
        let searchHeight: CGFloat = searchText.isEmpty ? 0 : 32

        let visibleCount = min(windows.count, maxVisibleRows)

        for (index, windowInfo) in windows.enumerated() {
            let rowView = ListWindowRowView(
                windowInfo: windowInfo,
                width: panelWidth - (padding * 2),
                height: rowHeight,
                index: index,
                workspaceBadgeText: showsWorkspaceBadges ? windowInfo.workspace : nil
            )
            windowViews.append(rowView)
            contentBox.contentView?.addSubview(rowView)
        }

        // Layout vertically (top to bottom)
        let contentHeight =
            CGFloat(visibleCount) * rowHeight + CGFloat(max(0, visibleCount - 1)) * 4
        var yOffset = padding + contentHeight - rowHeight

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
                view.frame = NSRect(
                    x: padding,
                    y: -rowHeight,
                    width: panelWidth - (padding * 2),
                    height: rowHeight
                )
                view.isHidden = true
            }
        }

        // Resize panel to fit visible rows
        let totalHeight = contentHeight + (padding * 2) + searchHeight
        setContentSize(NSSize(width: panelWidth, height: totalHeight))

        // Update search container position
        if !searchText.isEmpty {
            searchContainer.frame = NSRect(
                x: padding,
                y: totalHeight - padding - 24,
                width: panelWidth - (padding * 2),
                height: 24
            )
        }
    }

    private func updateSelection() {
        if renderStyle == .list {
            for (index, view) in windowViews.enumerated() {
                (view as? ListWindowRowView)?.isSelected = (index == selectedIndex)
            }
        }

        guard renderStyle == .horizontal, let selectedWindow else {
            horizontalSelectionBlend.isHidden = true
            horizontalSelectionTint.isHidden = true
            selectedTitleLabel.isHidden = true
            return
        }

        let selectedView = windowViews[selectedIndex]
        let selectionFrame = selectedView.convert(selectedView.bounds, to: backgroundView)
        let scale = selectionFrame.width / HorizontalLayout.highlightSize
        let cornerRadius = HorizontalLayout.highlightCornerRadius * scale
        for view in [horizontalSelectionBlend, horizontalSelectionTint] {
            view.frame = selectionFrame
            view.layer?.cornerRadius = cornerRadius
            view.isHidden = false
        }

        selectedTitleLabel.stringValue = selectedWindow.windowTitle ?? selectedWindow.appName
        // Include the space AppKit needs to draw the text inside the field.
        selectedTitleLabel.sizeToFit()
        let panelWidth = frame.width
        let margin = min(4, panelWidth / 4)
        let titleWidth = min(selectedTitleLabel.frame.width, panelWidth - margin * 2)
        let centeredX = selectedView.frame.midX - titleWidth / 2
        let x = max(margin, min(centeredX, panelWidth - margin - titleWidth))
        let labelHeight = min(selectedTitleLabel.frame.height, HorizontalLayout.titleHeight)
        let y = (HorizontalLayout.titleHeight - labelHeight) / 2
        selectedTitleLabel.frame = NSRect(
            x: x, y: y, width: titleWidth, height: labelHeight)
        selectedTitleLabel.isHidden = false
    }

    private func ensureSelectionVisible() {
        guard renderStyle == .list else { return }
        guard !windowViews.isEmpty else { return }

        let rowHeight: CGFloat = 44
        let padding: CGFloat = 12
        let maxVisibleRows = 10
        let visibleCount = min(windows.count, maxVisibleRows)

        guard visibleCount > 0 else { return }

        // Calculate which rows should be visible based on selection
        let startIndex: Int
        if selectedIndex < visibleCount {
            startIndex = 0
        } else {
            startIndex = selectedIndex - visibleCount + 1
        }

        // Reposition views
        let contentHeight =
            CGFloat(visibleCount) * rowHeight + CGFloat(max(0, visibleCount - 1)) * 4
        var yOffset = padding + contentHeight - rowHeight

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

    private func center(on screenFrame: NSRect) {
        let panelFrame = frame

        let x = screenFrame.midX - (panelFrame.width / 2)
        let y = screenFrame.midY - (panelFrame.height / 2)

        setFrameOrigin(NSPoint(x: x, y: y))
    }
}

@MainActor
private func makeSelectionBox(cornerRadius: CGFloat) -> NSBox {
    let box = NSBox()
    box.boxType = .custom
    box.fillColor = NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return NSColor.black.withAlphaComponent(isDark ? 0.55 : 0.4)
    }
    box.cornerRadius = cornerRadius
    box.borderWidth = 0
    box.isHidden = true
    return box
}

@MainActor
private final class BadgeView: NSView {
    private let label: NSTextField
    private let backgroundColor: NSColor?

    var textWidth: CGFloat { label.intrinsicContentSize.width }

    init(
        _ text: String,
        font: NSFont,
        textColor: NSColor = .white,
        backgroundColor: NSColor? = nil,
        lineBreakMode: NSLineBreakMode = .byClipping
    ) {
        self.label = NSTextField(labelWithString: text)
        self.backgroundColor = backgroundColor

        super.init(frame: .zero)

        label.font = font
        label.textColor = textColor
        label.alignment = .center
        label.lineBreakMode = lineBreakMode
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()

        let height = min(label.intrinsicContentSize.height, bounds.height)
        label.frame = NSRect(
            x: bounds.minX,
            y: bounds.midY - height / 2,
            width: bounds.width,
            height: height
        )
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let backgroundColor else { return }

        let cornerRadius = min(bounds.width, bounds.height) / 2
        backgroundColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: cornerRadius, yRadius: cornerRadius).fill()
    }
}

// MARK: - HorizontalWindowView

enum HorizontalLayout {
    static let iconSize: CGFloat = 128
    static let sidePadding: CGFloat = (iconSize * 0.15).rounded()
    static let topPadding = (iconSize * 0.2).rounded()
    static let titleHeight: CGFloat = topPadding
    static let highlightPadding = (iconSize * 0.04).rounded()
    static let highlightSize = iconSize + highlightPadding * 2
    static let panelCornerRadius = (iconSize * 0.2).rounded()
    static let highlightCornerRadius = (iconSize * 0.08).rounded()

    static func sidePadding(for panelWidth: CGFloat) -> CGFloat {
        min(sidePadding, panelWidth / 4)
    }
}

/// A view displaying a single window icon in the horizontal row.
@MainActor
private final class HorizontalWindowView: NSView {

    private let imageView: NSImageView
    private let numberBadge: BadgeView?
    private let workspaceBadge: BadgeView?
    private let windowInfo: WindowInfo

    init(windowInfo: WindowInfo, index: Int, workspaceBadgeText: String?, frame: NSRect) {
        self.windowInfo = windowInfo
        self.imageView = NSImageView()
        self.numberBadge =
            index < 9
            ? BadgeView(
                "\(index + 1)",
                font: .systemFont(ofSize: 12, weight: .bold),
                textColor: .labelColor,
                backgroundColor: .systemCyan.blended(withFraction: 0.4, of: .textBackgroundColor)?
                    .withAlphaComponent(0.9)
            ) : nil
        self.workspaceBadge = workspaceBadgeText.map { workspace in
            BadgeView(
                workspace,
                font: .systemFont(ofSize: 12, weight: .medium),
                textColor: .labelColor,
                backgroundColor: .systemMint.blended(withFraction: 0.5, of: .textBackgroundColor)?
                    .withAlphaComponent(0.9),
                lineBreakMode: .byTruncatingTail
            )
        }
        super.init(frame: frame)

        setupViews()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupViews() {
        // App icon
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.image =
            getAppIcon()
            ?? NSImage(systemSymbolName: "app.fill", accessibilityDescription: windowInfo.appName)
        addSubview(imageView)

        if let numberBadge {
            addSubview(numberBadge)
        }

        if let workspaceBadge {
            addSubview(workspaceBadge)
        }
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

        let scale = bounds.width / HorizontalLayout.highlightSize
        let iconSize = HorizontalLayout.iconSize * scale
        let iconInset = HorizontalLayout.highlightPadding * scale

        imageView.frame = NSRect(
            x: iconInset,
            y: iconInset,
            width: iconSize,
            height: iconSize
        )
        let badgeInset: CGFloat = (iconSize / 12).rounded()
        let numberBadgeSize: CGFloat = (iconSize / 5).rounded()
        let showsNumberBadge =
            numberBadge != nil && bounds.width >= numberBadgeSize + badgeInset * 2
        if let numberBadge {
            numberBadge.isHidden = !showsNumberBadge
            if showsNumberBadge {
                numberBadge.frame = NSRect(
                    x: bounds.width - badgeInset - numberBadgeSize,
                    y: bounds.height - badgeInset - numberBadgeSize,
                    width: numberBadgeSize,
                    height: numberBadgeSize
                )
            }
        }

        if let workspaceBadge {
            let availableWidth = bounds.width - badgeInset * 2
            let minimumWidth: CGFloat = 20
            workspaceBadge.isHidden = availableWidth < minimumWidth
            if !workspaceBadge.isHidden {
                let badgeHeight: CGFloat = 20
                let preferredWidth = max(minimumWidth, workspaceBadge.textWidth + 8)
                workspaceBadge.frame = NSRect(
                    x: badgeInset,
                    y: badgeInset,
                    width: min(preferredWidth, availableWidth),
                    height: badgeHeight
                )
            }
        }
    }
}

// MARK: - ListWindowRowView

/// A view displaying a single window as a row (for list layout)
@MainActor
private final class ListWindowRowView: NSView {

    private let imageView: NSImageView
    private let appNameLabel: NSTextField
    private let windowTitleLabel: NSTextField
    private let numberBadge: BadgeView?
    private let workspaceBadge: BadgeView?
    private let selectionBox: NSBox
    private let windowInfo: WindowInfo

    var isSelected: Bool = false {
        didSet {
            selectionBox.isHidden = !isSelected
        }
    }

    init(
        windowInfo: WindowInfo,
        width: CGFloat,
        height: CGFloat,
        index: Int,
        workspaceBadgeText: String?
    ) {
        self.windowInfo = windowInfo
        self.imageView = NSImageView()
        self.appNameLabel = NSTextField(labelWithString: "")
        self.windowTitleLabel = NSTextField(labelWithString: "")
        self.numberBadge =
            index < 9
            ? BadgeView(
                "\(index + 1)",
                font: .monospacedDigitSystemFont(ofSize: 11, weight: .medium),
                textColor: .secondaryLabelColor
            ) : nil
        self.workspaceBadge = workspaceBadgeText.map { workspace in
            BadgeView(
                workspace,
                font: .monospacedDigitSystemFont(ofSize: 10, weight: .medium),
                backgroundColor: .systemBlue.withAlphaComponent(0.8)
            )
        }
        self.selectionBox = makeSelectionBox(cornerRadius: 6)

        super.init(frame: NSRect(x: 0, y: 0, width: width, height: height))

        setupViews()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupViews() {
        addSubview(selectionBox)

        // App icon
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.image =
            getAppIcon()
            ?? NSImage(systemSymbolName: "app.fill", accessibilityDescription: windowInfo.appName)
        addSubview(imageView)

        if let numberBadge {
            addSubview(numberBadge)
        }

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

        if let workspaceBadge {
            addSubview(workspaceBadge)
        }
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

        let iconSize: CGFloat = 32
        let padding: CGFloat = 8
        let numberWidth: CGFloat = numberBadge == nil ? 0 : 20
        let textX = padding + numberWidth + iconSize + 10

        selectionBox.frame = bounds

        // Number badge on the left
        if let numberBadge {
            numberBadge.frame = NSRect(
                x: padding,
                y: (bounds.height - 16) / 2,
                width: 16,
                height: 16
            )
        }

        imageView.frame = NSRect(
            x: padding + numberWidth,
            y: (bounds.height - iconSize) / 2,
            width: iconSize,
            height: iconSize
        )

        let textWidth = bounds.width - textX - padding

        // Calculate workspace badge width if present
        let workspaceBadgeWidth: CGFloat
        if let workspaceBadge {
            workspaceBadgeWidth = max(24, workspaceBadge.textWidth + 12)
        } else {
            workspaceBadgeWidth = 0
        }

        let availableTextWidth = textWidth - workspaceBadgeWidth - (workspaceBadgeWidth > 0 ? 8 : 0)

        // If there's a window title, show both labels stacked
        if let title = windowInfo.windowTitle, !title.isEmpty {
            let appNameHeight: CGFloat = 16
            let titleHeight: CGFloat = 14
            let totalTextHeight = appNameHeight + titleHeight + 2
            let textY = (bounds.height - totalTextHeight) / 2

            windowTitleLabel.frame = NSRect(
                x: textX,
                y: textY,
                width: availableTextWidth,
                height: titleHeight
            )

            appNameLabel.frame = NSRect(
                x: textX,
                y: textY + titleHeight + 2,
                width: availableTextWidth,
                height: appNameHeight
            )
        } else {
            // Just show app name centered
            appNameLabel.frame = NSRect(
                x: textX,
                y: (bounds.height - 18) / 2,
                width: availableTextWidth,
                height: 18
            )
            windowTitleLabel.frame = .zero
        }

        // Workspace badge on the right
        if let workspaceBadge {
            workspaceBadge.frame = NSRect(
                x: bounds.width - padding - workspaceBadgeWidth,
                y: (bounds.height - 18) / 2,
                width: workspaceBadgeWidth,
                height: 18
            )
        }
    }
}
