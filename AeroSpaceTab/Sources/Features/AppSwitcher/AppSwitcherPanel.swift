import AppKit
import AeroSpaceTabCore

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

    private let contentBox: NSBox
    private let searchField: NSTextField
    private let searchContainer: NSView
    private var windowViews: [NSView] = []
    private var selectedIndex: Int = 0
    private var renderStyle: RenderStyle = .horizontal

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

    public init() {
        contentBox = NSBox()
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
        setupSearchField()
    }

    // MARK: - Public API

    /// Updates the panel with new windows and resets selection to first item
    public func setWindows(_ windows: [WindowInfo], renderStyle: RenderStyle = .horizontal) {
        self.allWindows = windows
        self.renderStyle = renderStyle
        self.searchText = ""
        self.searchField.stringValue = ""
        self.windows = windows
        self.selectedIndex = 0
        rebuildWindowViews()
        updateSelection()
        centerOnScreen()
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
                   title.lowercased().contains(lowercasedSearch) {
                    return true
                }
                // Fuzzy match - check if all characters appear in order
                if fuzzyMatch(searchText: lowercasedSearch, in: window.appName.lowercased()) {
                    return true
                }
                if let title = window.windowTitle,
                   fuzzyMatch(searchText: lowercasedSearch, in: title.lowercased()) {
                    return true
                }
                return false
            }
        }

        selectedIndex = windows.isEmpty ? 0 : 0
        rebuildWindowViews()
        updateSelection()
        updateSearchFieldVisibility()
        centerOnScreen()
    }

    /// Clears the search filter
    public func clearSearch() {
        searchText = ""
        searchField.stringValue = ""
        windows = allWindows
        selectedIndex = 0
        rebuildWindowViews()
        updateSelection()
        updateSearchFieldVisibility()
        centerOnScreen()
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

    /// Selects window at specific index (for number key shortcuts)
    public func selectIndex(_ index: Int) {
        guard index >= 0 && index < windows.count else { return }
        selectedIndex = index
        updateSelection()
        ensureSelectionVisible()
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

    private func setupSearchField() {
        searchContainer.translatesAutoresizingMaskIntoConstraints = false
        searchContainer.isHidden = true

        // Search icon
        let searchIcon = NSImageView()
        searchIcon.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: "Search")
        searchIcon.contentTintColor = .secondaryLabelColor
        searchIcon.translatesAutoresizingMaskIntoConstraints = false
        searchContainer.addSubview(searchIcon)

        // Search field styling
        searchField.isEditable = false // We handle input manually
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
            searchField.centerYAnchor.constraint(equalTo: searchContainer.centerYAnchor)
        ])
    }

    private func updateSearchFieldVisibility() {
        searchContainer.isHidden = searchText.isEmpty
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

    private func rebuildWindowViews() {
        // Remove existing views
        windowViews.forEach { $0.removeFromSuperview() }
        windowViews.removeAll()

        guard !windows.isEmpty else {
            setContentSize(NSSize(width: 300, height: 80))
            showEmptyState()
            return
        }

        hideEmptyState()

        switch renderStyle {
        case .horizontal:
            buildHorizontalLayout()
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
                    label.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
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

    private func buildHorizontalLayout() {
        let iconSize: CGFloat = 64
        let padding: CGFloat = 16
        let spacing: CGFloat = 12
        let searchHeight: CGFloat = searchText.isEmpty ? 0 : 32

        // Position search field at top if active
        if !searchText.isEmpty {
            searchContainer.isHidden = false
            searchContainer.frame = NSRect(
                x: padding,
                y: 0, // Will be set after panel resize
                width: 200,
                height: 24
            )
        }

        for (index, windowInfo) in windows.enumerated() {
            let iconView = HorizontalWindowView(windowInfo: windowInfo, size: iconSize, index: index)
            windowViews.append(iconView)
            contentBox.contentView?.addSubview(iconView)
        }

        // Layout horizontally
        var xOffset = padding
        let yOffset = padding
        for view in windowViews {
            view.frame = NSRect(
                x: xOffset,
                y: yOffset,
                width: iconSize,
                height: iconSize + 20 // Extra space for label
            )
            xOffset += iconSize + spacing
        }

        // Resize panel to fit
        let totalWidth = max(xOffset - spacing + padding, 300)
        let totalHeight = iconSize + 20 + (padding * 2) + searchHeight
        setContentSize(NSSize(width: totalWidth, height: totalHeight))

        // Update search container position
        if !searchText.isEmpty {
            searchContainer.frame = NSRect(
                x: padding,
                y: totalHeight - padding - 24,
                width: totalWidth - (padding * 2),
                height: 24
            )
        }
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
            let rowView = ListWindowRowView(windowInfo: windowInfo, width: panelWidth - (padding * 2), height: rowHeight, index: index)
            windowViews.append(rowView)
            contentBox.contentView?.addSubview(rowView)
        }

        // Layout vertically (top to bottom)
        let contentHeight = CGFloat(visibleCount) * rowHeight + CGFloat(max(0, visibleCount - 1)) * 4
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
            searchContainer.isHidden = false
            searchContainer.frame = NSRect(
                x: padding,
                y: totalHeight - padding - 24,
                width: panelWidth - (padding * 2),
                height: 24
            )
        }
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

        guard visibleCount > 0 else { return }

        // Calculate which rows should be visible based on selection
        let startIndex: Int
        if selectedIndex < visibleCount {
            startIndex = 0
        } else {
            startIndex = selectedIndex - visibleCount + 1
        }

        // Reposition views
        let contentHeight = CGFloat(visibleCount) * rowHeight + CGFloat(max(0, visibleCount - 1)) * 4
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
    private let numberBadge: NSTextField
    private let workspaceBadge: NSTextField
    private let selectionBox: NSBox
    private let windowInfo: WindowInfo
    private let index: Int

    var isSelected: Bool = false {
        didSet {
            selectionBox.isHidden = !isSelected
        }
    }

    init(windowInfo: WindowInfo, size: CGFloat, index: Int) {
        self.windowInfo = windowInfo
        self.index = index
        self.imageView = NSImageView()
        self.label = NSTextField(labelWithString: "")
        self.numberBadge = NSTextField(labelWithString: "")
        self.workspaceBadge = NSTextField(labelWithString: "")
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

        // Number badge (1-9)
        if index < 9 {
            numberBadge.stringValue = "\(index + 1)"
            numberBadge.alignment = .center
            numberBadge.font = NSFont.systemFont(ofSize: 10, weight: .bold)
            numberBadge.textColor = .white
            numberBadge.backgroundColor = NSColor.systemGray.withAlphaComponent(0.8)
            numberBadge.isBordered = false
            numberBadge.isEditable = false
            numberBadge.drawsBackground = true
            numberBadge.wantsLayer = true
            numberBadge.layer?.cornerRadius = 8
            numberBadge.layer?.masksToBounds = true
            addSubview(numberBadge)
        }

        // Window title label (truncated)
        let displayTitle = windowInfo.windowTitle ?? windowInfo.appName
        label.stringValue = displayTitle
        label.alignment = .center
        label.font = NSFont.systemFont(ofSize: 10)
        label.textColor = .labelColor
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        addSubview(label)

        // Workspace badge (for cross-workspace mode)
        if let workspace = windowInfo.workspace {
            workspaceBadge.stringValue = workspace
            workspaceBadge.alignment = .center
            workspaceBadge.font = NSFont.systemFont(ofSize: 9, weight: .medium)
            workspaceBadge.textColor = .white
            workspaceBadge.backgroundColor = NSColor.systemBlue.withAlphaComponent(0.8)
            workspaceBadge.isBordered = false
            workspaceBadge.isEditable = false
            workspaceBadge.drawsBackground = true
            workspaceBadge.wantsLayer = true
            workspaceBadge.layer?.cornerRadius = 6
            workspaceBadge.layer?.masksToBounds = true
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

        let iconSize = bounds.width - 8
        let labelHeight: CGFloat = 16

        selectionBox.frame = bounds.insetBy(dx: -4, dy: -4)

        imageView.frame = NSRect(
            x: (bounds.width - iconSize) / 2,
            y: labelHeight + 4,
            width: iconSize,
            height: iconSize
        )

        // Number badge in top-right corner
        if index < 9 {
            numberBadge.frame = NSRect(
                x: bounds.width - 18,
                y: bounds.height - 18,
                width: 16,
                height: 16
            )
        }

        // Workspace badge in top-left corner
        if windowInfo.workspace != nil {
            let badgeWidth = max(20, workspaceBadge.intrinsicContentSize.width + 8)
            workspaceBadge.frame = NSRect(
                x: 2,
                y: bounds.height - 16,
                width: badgeWidth,
                height: 14
            )
        }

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
    private let numberBadge: NSTextField
    private let workspaceBadge: NSTextField
    private let selectionBox: NSBox
    private let windowInfo: WindowInfo
    private let index: Int

    var isSelected: Bool = false {
        didSet {
            updateSelectionAppearance()
        }
    }

    init(windowInfo: WindowInfo, width: CGFloat, height: CGFloat, index: Int) {
        self.windowInfo = windowInfo
        self.index = index
        self.imageView = NSImageView()
        self.appNameLabel = NSTextField(labelWithString: "")
        self.windowTitleLabel = NSTextField(labelWithString: "")
        self.numberBadge = NSTextField(labelWithString: "")
        self.workspaceBadge = NSTextField(labelWithString: "")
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

        // Number badge (1-9)
        if index < 9 {
            numberBadge.stringValue = "\(index + 1)"
            numberBadge.alignment = .center
            numberBadge.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
            numberBadge.textColor = .secondaryLabelColor
            numberBadge.isBordered = false
            numberBadge.isEditable = false
            numberBadge.drawsBackground = false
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

        // Workspace badge (for cross-workspace mode)
        if let workspace = windowInfo.workspace {
            workspaceBadge.stringValue = workspace
            workspaceBadge.alignment = .center
            workspaceBadge.font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium)
            workspaceBadge.textColor = .white
            workspaceBadge.backgroundColor = NSColor.systemBlue.withAlphaComponent(0.8)
            workspaceBadge.isBordered = false
            workspaceBadge.isEditable = false
            workspaceBadge.drawsBackground = true
            workspaceBadge.wantsLayer = true
            workspaceBadge.layer?.cornerRadius = 4
            workspaceBadge.layer?.masksToBounds = true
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

    private func updateSelectionAppearance() {
        selectionBox.isHidden = !isSelected
        appNameLabel.textColor = isSelected ? .white : .labelColor
        windowTitleLabel.textColor = isSelected ? NSColor.white.withAlphaComponent(0.8) : .secondaryLabelColor
        numberBadge.textColor = isSelected ? NSColor.white.withAlphaComponent(0.7) : .secondaryLabelColor

        if isSelected {
            selectionBox.fillColor = NSColor.selectedContentBackgroundColor
        }
    }

    override func layout() {
        super.layout()

        let iconSize: CGFloat = 32
        let padding: CGFloat = 8
        let numberWidth: CGFloat = index < 9 ? 20 : 0
        let textX = padding + numberWidth + iconSize + 10

        selectionBox.frame = bounds

        // Number badge on the left
        if index < 9 {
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
        if windowInfo.workspace != nil {
            workspaceBadgeWidth = max(24, workspaceBadge.intrinsicContentSize.width + 12)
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
        if windowInfo.workspace != nil {
            workspaceBadge.frame = NSRect(
                x: bounds.width - padding - workspaceBadgeWidth,
                y: (bounds.height - 18) / 2,
                width: workspaceBadgeWidth,
                height: 18
            )
        }
    }
}
