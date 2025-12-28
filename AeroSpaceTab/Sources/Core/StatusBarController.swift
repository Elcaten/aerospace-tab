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

/// Manages the status bar (menu bar) icon and dropdown menu.
@MainActor
public final class StatusBarController {

    public typealias EnableToggleHandler = @MainActor (Bool) -> Void

    private let statusBarProvider: StatusBarProviding
    private var statusItem: NSStatusItem?
    private var menu: NSMenu?
    private var enableMenuItem: NSMenuItem?

    private(set) public var isEnabled: Bool = false
    private var onEnableToggle: EnableToggleHandler?

    public init(statusBarProvider: StatusBarProviding? = nil) {
        self.statusBarProvider = statusBarProvider ?? SystemStatusBarProvider()
    }

    /// Sets up the status bar item with menu.
    /// - Parameter onEnableToggle: Closure called when enable state changes
    public func setup(onEnableToggle: @escaping EnableToggleHandler) {
        self.onEnableToggle = onEnableToggle

        createStatusItem()
        createMenu()
    }

    /// Updates the enabled state and refreshes the menu.
    /// - Parameter enabled: The new enabled state
    public func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        updateMenuState()
    }

    /// Removes the status bar item.
    public func teardown() {
        if let statusItem = statusItem {
            statusBarProvider.removeStatusItem(statusItem)
        }
        statusItem = nil
        menu = nil
        enableMenuItem = nil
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
            button.toolTip = "AeroSpace Tab"
        }
    }

    private func createMenu() {
        menu = NSMenu()

        // Title/header item (disabled, just for display)
        let titleItem = NSMenuItem(title: "AeroSpace Tab", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu?.addItem(titleItem)

        menu?.addItem(NSMenuItem.separator())

        // Enable/Disable toggle
        enableMenuItem = NSMenuItem(
            title: "Enable",
            action: #selector(toggleEnabled),
            keyEquivalent: "e"
        )
        enableMenuItem?.target = self
        enableMenuItem?.state = isEnabled ? .on : .off
        menu?.addItem(enableMenuItem!)

        menu?.addItem(NSMenuItem.separator())

        // Quit option
        let quitItem = NSMenuItem(
            title: "Quit",
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu?.addItem(quitItem)

        statusItem?.menu = menu
    }

    private func updateMenuState() {
        enableMenuItem?.state = isEnabled ? .on : .off
        enableMenuItem?.title = isEnabled ? "Enabled" : "Enable"

        // Update icon appearance based on state
        if let button = statusItem?.button {
            button.appearsDisabled = !isEnabled
        }
    }

    @objc private func toggleEnabled() {
        isEnabled.toggle()
        updateMenuState()
        onEnableToggle?(isEnabled)
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}
