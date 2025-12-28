import AppKit

/// Represents a window returned by AeroSpace CLI
public struct WindowInfo: Codable, Equatable, Identifiable, Sendable {
    public let windowId: Int
    public let appName: String
    public let appBundleId: String?
    public let windowTitle: String?
    public let workspace: String

    public var id: Int { windowId }

    enum CodingKeys: String, CodingKey {
        case windowId = "window-id"
        case appName = "app-name"
        case appBundleId = "app-bundle-id"
        case windowTitle = "window-title"
        case workspace
    }

    public init(
        windowId: Int,
        appName: String,
        appBundleId: String?,
        windowTitle: String?,
        workspace: String
    ) {
        self.windowId = windowId
        self.appName = appName
        self.appBundleId = appBundleId
        self.windowTitle = windowTitle
        self.workspace = workspace
    }
}

/// Represents an app with potentially multiple windows, grouped for the switcher UI
public struct AppGroup: Equatable, Identifiable, Sendable {
    public let appName: String
    public let bundleId: String?
    public let windows: [WindowInfo]

    public var id: String { bundleId ?? appName }

    /// Returns the app icon from the bundle
    @MainActor
    public var icon: NSImage? {
        guard let bundleId = bundleId,
              let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) else {
            return NSImage(systemSymbolName: "app.fill", accessibilityDescription: appName)
        }
        return NSWorkspace.shared.icon(forFile: appURL.path)
    }

    /// The primary window (first in list)
    public var primaryWindow: WindowInfo? {
        windows.first
    }

    public init(appName: String, bundleId: String?, windows: [WindowInfo]) {
        self.appName = appName
        self.bundleId = bundleId
        self.windows = windows
    }
}
