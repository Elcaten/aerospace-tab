import AppKit

/// Controller for the settings window, following macOS Human Interface Guidelines
@MainActor
public final class SettingsWindowController: NSWindowController {

    // MARK: - Types

    public typealias SettingsChangedHandler = (Settings) -> Void

    // MARK: - Properties

    private var onSettingsChanged: SettingsChangedHandler?
    private let settings: Settings

    // UI Elements
    private let enabledSwitch = NSSwitch()
    private let renderStylePopup = NSPopUpButton()
    private let sortOrderPopup = NSPopUpButton()
    private let allWindowsHotkeyPopup = NSPopUpButton()
    private let workspaceWindowsHotkeyPopup = NSPopUpButton()

    // MARK: - Constants

    private enum Layout {
        static let windowWidth: CGFloat = 440
        static let windowHeight: CGFloat = 420
        static let padding: CGFloat = 20
        static let rowSpacing: CGFloat = 16
        static let labelWidth: CGFloat = 238
        static let controlSpacing: CGFloat = 12
    }

    // MARK: - Initialization

    public init(settings: Settings = .shared) {
        self.settings = settings

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: Layout.windowWidth, height: Layout.windowHeight),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )

        window.title = "AeroSpace Tab"
        window.isReleasedWhenClosed = false
        window.center()

        // Set minimum size
        window.minSize = NSSize(width: Layout.windowWidth, height: Layout.windowHeight)

        super.init(window: window)

        setupUI()
        loadSettings()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Public API

    /// Sets the handler called when settings change
    public func setOnSettingsChanged(_ handler: @escaping SettingsChangedHandler) {
        self.onSettingsChanged = handler
    }

    /// Shows the settings window and brings it to front
    public func showWindow() {
        loadSettings() // Refresh settings in case they changed externally
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - UI Setup

    private func setupUI() {
        guard let contentView = window?.contentView else { return }

        contentView.wantsLayer = true

        // Main container with padding
        let containerView = NSView()
        containerView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(containerView)

        NSLayoutConstraint.activate([
            containerView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: Layout.padding),
            containerView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: Layout.padding),
            containerView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -Layout.padding),
            containerView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -Layout.padding)
        ])

        // Create sections
        let settingsSection = createSettingsSection()
        let aboutSection = createAboutSection()
        let buttonSection = createButtonSection()

        containerView.addSubview(settingsSection)
        containerView.addSubview(aboutSection)
        containerView.addSubview(buttonSection)

        // Layout sections
        NSLayoutConstraint.activate([
            settingsSection.topAnchor.constraint(equalTo: containerView.topAnchor),
            settingsSection.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            settingsSection.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),

            aboutSection.topAnchor.constraint(equalTo: settingsSection.bottomAnchor, constant: Layout.rowSpacing * 1.5),
            aboutSection.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            aboutSection.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),

            buttonSection.topAnchor.constraint(greaterThanOrEqualTo: aboutSection.bottomAnchor, constant: Layout.rowSpacing),
            buttonSection.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            buttonSection.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            buttonSection.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])
    }

    private func createSettingsSection() -> NSView {
        let section = NSView()
        section.translatesAutoresizingMaskIntoConstraints = false

        // Section title
        let titleLabel = NSTextField(labelWithString: "Settings")
        titleLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = .labelColor
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        section.addSubview(titleLabel)

        // Separator
        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false
        section.addSubview(separator)

        // Enable row
        let enabledLabel = createLabel("Enable Tab Switcher:")
        enabledSwitch.target = self
        enabledSwitch.action = #selector(enabledSwitchChanged)
        enabledSwitch.controlSize = .regular
        let enabledRow = createRow(label: enabledLabel, control: enabledSwitch)
        section.addSubview(enabledRow)

        // Render Style row
        let styleLabel = createLabel("Switcher Style:")
        renderStylePopup.removeAllItems()
        for style in RenderStyle.allCases {
            renderStylePopup.addItem(withTitle: style.displayName)
        }
        renderStylePopup.target = self
        renderStylePopup.action = #selector(renderStyleChanged)
        let styleRow = createRow(label: styleLabel, control: renderStylePopup)
        section.addSubview(styleRow)

        // Sort Order row
        let sortLabel = createLabel("Sort Order:")
        sortOrderPopup.removeAllItems()
        for order in SortOrder.allCases {
            sortOrderPopup.addItem(withTitle: order.displayName)
        }
        sortOrderPopup.target = self
        sortOrderPopup.action = #selector(sortOrderChanged)
        let sortRow = createRow(label: sortLabel, control: sortOrderPopup)
        section.addSubview(sortRow)

        let allWindowsHotkeyRow = createHotkeyRow(
            title: "Switch All Windows Hotkey",
            popup: allWindowsHotkeyPopup,
            action: #selector(allWindowsHotkeyChanged)
        )
        section.addSubview(allWindowsHotkeyRow)

        let workspaceWindowsHotkeyRow = createHotkeyRow(
            title: "Switch Workspace Windows Hotkey",
            popup: workspaceWindowsHotkeyPopup,
            action: #selector(workspaceWindowsHotkeyChanged)
        )
        section.addSubview(workspaceWindowsHotkeyRow)

        // Layout
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: section.topAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: section.leadingAnchor),

            separator.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            separator.leadingAnchor.constraint(equalTo: section.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: section.trailingAnchor),

            enabledRow.topAnchor.constraint(equalTo: separator.bottomAnchor, constant: Layout.rowSpacing),
            enabledRow.leadingAnchor.constraint(equalTo: section.leadingAnchor),
            enabledRow.trailingAnchor.constraint(equalTo: section.trailingAnchor),

            styleRow.topAnchor.constraint(equalTo: enabledRow.bottomAnchor, constant: Layout.rowSpacing),
            styleRow.leadingAnchor.constraint(equalTo: section.leadingAnchor),
            styleRow.trailingAnchor.constraint(equalTo: section.trailingAnchor),

            sortRow.topAnchor.constraint(equalTo: styleRow.bottomAnchor, constant: Layout.rowSpacing),
            sortRow.leadingAnchor.constraint(equalTo: section.leadingAnchor),
            sortRow.trailingAnchor.constraint(equalTo: section.trailingAnchor),

            allWindowsHotkeyRow.topAnchor.constraint(equalTo: sortRow.bottomAnchor, constant: Layout.rowSpacing),
            allWindowsHotkeyRow.leadingAnchor.constraint(equalTo: section.leadingAnchor),
            allWindowsHotkeyRow.trailingAnchor.constraint(equalTo: section.trailingAnchor),

            workspaceWindowsHotkeyRow.topAnchor.constraint(equalTo: allWindowsHotkeyRow.bottomAnchor, constant: Layout.rowSpacing),
            workspaceWindowsHotkeyRow.leadingAnchor.constraint(equalTo: section.leadingAnchor),
            workspaceWindowsHotkeyRow.trailingAnchor.constraint(equalTo: section.trailingAnchor),
            workspaceWindowsHotkeyRow.bottomAnchor.constraint(equalTo: section.bottomAnchor)
        ])

        return section
    }

    private func createAboutSection() -> NSView {
        let section = NSView()
        section.translatesAutoresizingMaskIntoConstraints = false

        // Section title
        let titleLabel = NSTextField(labelWithString: "About")
        titleLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = .labelColor
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        section.addSubview(titleLabel)

        // Separator
        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false
        section.addSubview(separator)

        // App info
        let versionString = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let buildString = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"

        let infoText = """
            AeroSpace Tab v\(versionString) (\(buildString))

            A workspace-aware window switcher for AeroSpace.
            """

        let infoLabel = NSTextField(wrappingLabelWithString: infoText)
        infoLabel.font = NSFont.systemFont(ofSize: 11)
        infoLabel.textColor = .secondaryLabelColor
        infoLabel.translatesAutoresizingMaskIntoConstraints = false
        infoLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        section.addSubview(infoLabel)

        // Layout
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: section.topAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: section.leadingAnchor),

            separator.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            separator.leadingAnchor.constraint(equalTo: section.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: section.trailingAnchor),

            infoLabel.topAnchor.constraint(equalTo: separator.bottomAnchor, constant: 10),
            infoLabel.leadingAnchor.constraint(equalTo: section.leadingAnchor),
            infoLabel.trailingAnchor.constraint(equalTo: section.trailingAnchor),
            infoLabel.bottomAnchor.constraint(equalTo: section.bottomAnchor)
        ])

        return section
    }

    private func createButtonSection() -> NSView {
        let section = NSView()
        section.translatesAutoresizingMaskIntoConstraints = false

        // Quit button
        let quitButton = NSButton(title: "Quit AeroSpace Tab", target: self, action: #selector(quitApp))
        quitButton.bezelStyle = .rounded
        quitButton.translatesAutoresizingMaskIntoConstraints = false
        section.addSubview(quitButton)

        // Open Accessibility Settings button
        let accessibilityButton = NSButton(title: "Open Accessibility Settings", target: self, action: #selector(openAccessibilitySettings))
        accessibilityButton.bezelStyle = .rounded
        accessibilityButton.translatesAutoresizingMaskIntoConstraints = false
        section.addSubview(accessibilityButton)

        // Layout
        NSLayoutConstraint.activate([
            accessibilityButton.topAnchor.constraint(equalTo: section.topAnchor),
            accessibilityButton.centerXAnchor.constraint(equalTo: section.centerXAnchor),

            quitButton.topAnchor.constraint(equalTo: accessibilityButton.bottomAnchor, constant: 10),
            quitButton.centerXAnchor.constraint(equalTo: section.centerXAnchor),
            quitButton.bottomAnchor.constraint(equalTo: section.bottomAnchor)
        ])

        return section
    }

    // MARK: - Helper Methods

    private func createLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = NSFont.systemFont(ofSize: 13)
        label.alignment = .right
        label.textColor = .labelColor
        return label
    }

    private func createRow(label: NSTextField, control: NSView) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        label.translatesAutoresizingMaskIntoConstraints = false
        control.translatesAutoresizingMaskIntoConstraints = false

        row.addSubview(label)
        row.addSubview(control)

        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 24),

            label.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            label.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            label.widthAnchor.constraint(equalToConstant: Layout.labelWidth),

            control.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: Layout.controlSpacing),
            control.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            control.trailingAnchor.constraint(lessThanOrEqualTo: row.trailingAnchor)
        ])

        return row
    }

    private func createHotkeyRow(title: String, popup: NSPopUpButton, action: Selector) -> NSView {
        for modifier in HotkeyModifier.allCases {
            popup.addItem(withTitle: hotkeyTitle(for: modifier))
        }
        popup.target = self
        popup.action = action
        popup.setAccessibilityLabel(title)
        return createRow(label: createLabel(title + ":"), control: popup)
    }

    private func loadHotkeys() {
        let bindings = settings.hotkeyBindings
        allWindowsHotkeyPopup.selectItem(withTitle: hotkeyTitle(for: bindings.allWindows))
        workspaceWindowsHotkeyPopup.selectItem(withTitle: hotkeyTitle(for: bindings.currentWorkspace))
    }

    private func hotkeyTitle(for modifier: HotkeyModifier) -> String {
        modifier == .none ? modifier.displayName : modifier.displayName + "+Tab"
    }

    private func loadSettings() {
        enabledSwitch.state = settings.isEnabled ? .on : .off

        if let index = RenderStyle.allCases.firstIndex(of: settings.renderStyle) {
            renderStylePopup.selectItem(at: index)
        }

        if let index = SortOrder.allCases.firstIndex(of: settings.sortOrder) {
            sortOrderPopup.selectItem(at: index)
        }

        loadHotkeys()
    }

    // MARK: - Actions

    @objc private func enabledSwitchChanged() {
        let newValue = (enabledSwitch.state == .on)
        settings.isEnabled = newValue
        onSettingsChanged?(settings)
        Logger.info("Settings: isEnabled changed to \(newValue)", category: .settings)
    }

    @objc private func renderStyleChanged() {
        let index = renderStylePopup.indexOfSelectedItem
        if index >= 0 && index < RenderStyle.allCases.count {
            let newValue = RenderStyle.allCases[index]
            settings.renderStyle = newValue
            onSettingsChanged?(settings)
            Logger.info("Settings: renderStyle changed to \(newValue.displayName)", category: .settings)
        }
    }

    @objc private func sortOrderChanged() {
        let index = sortOrderPopup.indexOfSelectedItem
        if index >= 0 && index < SortOrder.allCases.count {
            let newValue = SortOrder.allCases[index]
            settings.sortOrder = newValue
            onSettingsChanged?(settings)
            Logger.info("Settings: sortOrder changed to \(newValue.displayName)", category: .settings)
        }
    }

    @objc private func allWindowsHotkeyChanged() {
        updateHotkey(from: allWindowsHotkeyPopup, for: .allWorkspaces)
    }

    @objc private func workspaceWindowsHotkeyChanged() {
        updateHotkey(from: workspaceWindowsHotkeyPopup, for: .currentWorkspace)
    }

    private func updateHotkey(from popup: NSPopUpButton, for scope: WorkspaceScope) {
        let index = popup.indexOfSelectedItem
        guard HotkeyModifier.allCases.indices.contains(index) else { return }
        let modifier = HotkeyModifier.allCases[index]
        settings.setHotkeyModifier(modifier, for: scope)
        loadHotkeys()
        onSettingsChanged?(settings)
        Logger.info("Settings: \(scope.displayName) hotkey changed to \(modifier.displayName)", category: .settings)
    }

    @objc private func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
        Logger.info("Opened Accessibility settings from Settings window", category: .settings)
    }

    @objc private func quitApp() {
        Logger.info("Quit requested from Settings window", category: .general)
        NSApplication.shared.terminate(nil)
    }
}
