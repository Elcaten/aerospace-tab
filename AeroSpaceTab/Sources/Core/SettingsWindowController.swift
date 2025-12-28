import AppKit

/// Controller for the settings window, following macOS HIG
@MainActor
public final class SettingsWindowController: NSWindowController {

    public typealias SettingsChangedHandler = (Settings) -> Void

    private var onSettingsChanged: SettingsChangedHandler?
    private let settings: Settings

    // MARK: - UI Elements

    private let enabledSwitch = NSSwitch()
    private let renderStylePopup = NSPopUpButton()
    private let sortOrderPopup = NSPopUpButton()

    // MARK: - Init

    public init(settings: Settings = .shared) {
        self.settings = settings

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 220),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )

        window.title = "AeroSpace Tab Settings"
        window.isReleasedWhenClosed = false
        window.center()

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
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Setup

    private func setupUI() {
        guard let contentView = window?.contentView else { return }

        let containerView = NSView()
        containerView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(containerView)

        NSLayoutConstraint.activate([
            containerView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 20),
            containerView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            containerView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            containerView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -20)
        ])

        // Enable/Disable row
        let enabledLabel = createLabel("Enable Tab Switcher:")
        enabledSwitch.target = self
        enabledSwitch.action = #selector(enabledSwitchChanged)

        let enabledRow = createRow(label: enabledLabel, control: enabledSwitch)
        containerView.addSubview(enabledRow)

        // Render Style row
        let styleLabel = createLabel("Switcher Style:")
        renderStylePopup.removeAllItems()
        for style in RenderStyle.allCases {
            renderStylePopup.addItem(withTitle: style.displayName)
        }
        renderStylePopup.target = self
        renderStylePopup.action = #selector(renderStyleChanged)

        let styleRow = createRow(label: styleLabel, control: renderStylePopup)
        containerView.addSubview(styleRow)

        // Sort Order row
        let sortLabel = createLabel("Sort Order:")
        sortOrderPopup.removeAllItems()
        for order in SortOrder.allCases {
            sortOrderPopup.addItem(withTitle: order.displayName)
        }
        sortOrderPopup.target = self
        sortOrderPopup.action = #selector(sortOrderChanged)

        let sortRow = createRow(label: sortLabel, control: sortOrderPopup)
        containerView.addSubview(sortRow)

        // Quit button
        let quitButton = NSButton(title: "Quit AeroSpace Tab", target: self, action: #selector(quitApp))
        quitButton.bezelStyle = .rounded
        quitButton.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(quitButton)

        // Layout
        NSLayoutConstraint.activate([
            enabledRow.topAnchor.constraint(equalTo: containerView.topAnchor),
            enabledRow.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            enabledRow.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),

            styleRow.topAnchor.constraint(equalTo: enabledRow.bottomAnchor, constant: 16),
            styleRow.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            styleRow.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),

            sortRow.topAnchor.constraint(equalTo: styleRow.bottomAnchor, constant: 16),
            sortRow.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            sortRow.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),

            quitButton.topAnchor.constraint(greaterThanOrEqualTo: sortRow.bottomAnchor, constant: 24),
            quitButton.centerXAnchor.constraint(equalTo: containerView.centerXAnchor),
            quitButton.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])
    }

    private func createLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = NSFont.systemFont(ofSize: 13)
        label.alignment = .right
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
            row.heightAnchor.constraint(equalToConstant: 24),

            label.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            label.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            label.widthAnchor.constraint(equalToConstant: 140),

            control.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: 12),
            control.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            control.trailingAnchor.constraint(lessThanOrEqualTo: row.trailingAnchor)
        ])

        return row
    }

    private func loadSettings() {
        enabledSwitch.state = settings.isEnabled ? .on : .off
        if let index = RenderStyle.allCases.firstIndex(of: settings.renderStyle) {
            renderStylePopup.selectItem(at: index)
        }
        if let index = SortOrder.allCases.firstIndex(of: settings.sortOrder) {
            sortOrderPopup.selectItem(at: index)
        }
    }

    // MARK: - Actions

    @objc private func enabledSwitchChanged() {
        settings.isEnabled = (enabledSwitch.state == .on)
        onSettingsChanged?(settings)
    }

    @objc private func renderStyleChanged() {
        let index = renderStylePopup.indexOfSelectedItem
        if index >= 0 && index < RenderStyle.allCases.count {
            settings.renderStyle = RenderStyle.allCases[index]
            onSettingsChanged?(settings)
        }
    }

    @objc private func sortOrderChanged() {
        let index = sortOrderPopup.indexOfSelectedItem
        if index >= 0 && index < SortOrder.allCases.count {
            settings.sortOrder = SortOrder.allCases[index]
            onSettingsChanged?(settings)
        }
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}
