import AppKit

/// Represents a window returned by AeroSpace CLI
public struct WindowInfo: Codable, Equatable, Identifiable, Sendable {
    public let windowId: Int
    public let appName: String
    public let windowTitle: String?

    public var id: Int { windowId }

    enum CodingKeys: String, CodingKey {
        case windowId = "window-id"
        case appName = "app-name"
        case windowTitle = "window-title"
    }

    public init(
        windowId: Int,
        appName: String,
        windowTitle: String?
    ) {
        self.windowId = windowId
        self.appName = appName
        self.windowTitle = windowTitle
    }
}

/// Represents an app with potentially multiple windows, grouped for the switcher UI
public struct AppGroup: Equatable, Identifiable, Sendable {
    public let appName: String
    public let windows: [WindowInfo]

    public var id: String { appName }

    /// Returns the app icon by looking up the running application
    @MainActor
    public var icon: NSImage? {
        // Find running app by name to get its bundle ID and icon
        let runningApps = NSWorkspace.shared.runningApplications
        if let app = runningApps.first(where: { $0.localizedName == appName }) {
            return app.icon
        }
        // Fallback to generic app icon
        return NSImage(systemSymbolName: "app.fill", accessibilityDescription: appName)
    }

    /// The primary window (first in list)
    public var primaryWindow: WindowInfo? {
        windows.first
    }

    public init(appName: String, windows: [WindowInfo]) {
        self.appName = appName
        self.windows = windows
    }
}
