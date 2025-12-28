import AppKit

/// Protocol for status bar operations, enabling testability.
public protocol StatusBarProviding: AnyObject {
    @MainActor func createStatusItem(length: CGFloat) -> NSStatusItem
    @MainActor func removeStatusItem(_ item: NSStatusItem)
}

/// Default implementation using the system status bar.
@MainActor
public final class SystemStatusBarProvider: StatusBarProviding {
    public init() {}

    public func createStatusItem(length: CGFloat) -> NSStatusItem {
        NSStatusBar.system.statusItem(withLength: length)
    }

    public func removeStatusItem(_ item: NSStatusItem) {
        NSStatusBar.system.removeStatusItem(item)
    }
}

/// Manages the status bar (menu bar) icon and settings window.
@MainActor
public final class StatusBarController {

    public typealias EnableToggleHandler = @MainActor (Bool) -> Void

    private let statusBarProvider: StatusBarProviding
    private var statusItem: NSStatusItem?
    private var settingsWindowController: SettingsWindowController?

    private(set) public var isEnabled: Bool = false
    private var onEnableToggle: EnableToggleHandler?

    public init(statusBarProvider: StatusBarProviding? = nil) {
        self.statusBarProvider = statusBarProvider ?? SystemStatusBarProvider()
    }

    /// Sets up the status bar item.
    /// - Parameter onEnableToggle: Closure called when enable state changes
    public func setup(onEnableToggle: @escaping EnableToggleHandler) {
        self.onEnableToggle = onEnableToggle

        createStatusItem()
        createSettingsWindow()

        // Load initial state from settings
        isEnabled = Settings.shared.isEnabled
        updateStatusItemAppearance()
    }

    /// Updates the enabled state and refreshes the UI.
    /// - Parameter enabled: The new enabled state
    public func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        Settings.shared.isEnabled = enabled
        updateStatusItemAppearance()
    }

    /// Removes the status bar item.
    public func teardown() {
        if let statusItem = statusItem {
            statusBarProvider.removeStatusItem(statusItem)
        }
        statusItem = nil
        settingsWindowController = nil
    }

    // MARK: - Private

    private func createStatusItem() {
        statusItem = statusBarProvider.createStatusItem(length: NSStatusItem.variableLength)

        if let button = statusItem?.button {
            // Use a keyboard icon (SF Symbol)
            if let image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "AeroSpace Tab") {
                image.isTemplate = true
                button.image = image
            } else {
                // Fallback to text if SF Symbol not available
                button.title = "⌨"
            }
            button.toolTip = "AeroSpace Tab - Click to open settings"
            button.target = self
            button.action = #selector(statusItemClicked)
        }
    }

    private func createSettingsWindow() {
        settingsWindowController = SettingsWindowController()
        settingsWindowController?.setOnSettingsChanged { [weak self] settings in
            guard let self = self else { return }
            let newEnabled = settings.isEnabled
            if self.isEnabled != newEnabled {
                self.isEnabled = newEnabled
                self.updateStatusItemAppearance()
                self.onEnableToggle?(newEnabled)
            }
        }
    }

    private func updateStatusItemAppearance() {
        if let button = statusItem?.button {
            button.appearsDisabled = !isEnabled
        }
    }

    @objc private func statusItemClicked() {
        settingsWindowController?.showWindow()
    }
}
