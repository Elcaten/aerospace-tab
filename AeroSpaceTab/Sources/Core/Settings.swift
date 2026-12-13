import Foundation

/// Render style for the app switcher panel
public enum RenderStyle: String, CaseIterable, Sendable {
    case horizontal = "horizontal"
    case list = "list"

    public var displayName: String {
        switch self {
        case .horizontal:
            return "Horizontal"
        case .list:
            return "List"
        }
    }
}

/// Sort order for windows in the app switcher
public enum SortOrder: String, CaseIterable, Sendable {
    case lastUsed = "lastUsed"
    case alphabetical = "alphabetical"

    public var displayName: String {
        switch self {
        case .lastUsed:
            return "Last Used"
        case .alphabetical:
            return "Alphabetical"
        }
    }
}

/// Workspace scope for the app switcher
public enum WorkspaceScope: String, CaseIterable, Sendable {
    case currentWorkspace = "currentWorkspace"
    case allWorkspaces = "allWorkspaces"

    public var displayName: String {
        switch self {
        case .currentWorkspace:
            return "Current Workspace"
        case .allWorkspaces:
            return "All Workspaces"
        }
    }
}

/// Hotkey modifier options
public enum HotkeyModifier: String, CaseIterable, Sendable {
    case command = "command"
    case option = "option"
    case control = "control"
    case none = "none"

    public var displayName: String {
        switch self {
        case .command:
            return "⌘ Command"
        case .option:
            return "⌥ Option"
        case .control:
            return "⌃ Control"
        case .none:
            return "None"
        }
    }
}

public struct HotkeyBindings: Equatable, Sendable {
    public let allWindows: HotkeyModifier
    public let currentWorkspace: HotkeyModifier

    static let defaults = Self(allWindows: .command, currentWorkspace: .option)
}

/// Manages app settings with UserDefaults persistence
public final class Settings: @unchecked Sendable {

    public static let shared = Settings()

    private let defaults: UserDefaults
    private let hotkeyLock = NSLock()

    // MARK: - Keys

    private enum Keys {
        static let isEnabled = "isEnabled"
        static let renderStyle = "renderStyle"
        static let sortOrder = "sortOrder"
        static let hotkeyBindings = "hotkeyBindings"
    }

    // MARK: - Notifications

    public static let didChangeNotification = Notification.Name("SettingsDidChange")

    // MARK: - Init

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        registerDefaults()
    }

    private func registerDefaults() {
        defaults.register(defaults: [
            Keys.isEnabled: false,
            Keys.renderStyle: RenderStyle.horizontal.rawValue,
            Keys.sortOrder: SortOrder.lastUsed.rawValue
        ])
    }

    // MARK: - Properties

    public var isEnabled: Bool {
        get { defaults.bool(forKey: Keys.isEnabled) }
        set {
            defaults.set(newValue, forKey: Keys.isEnabled)
            notifyChange()
        }
    }

    public var renderStyle: RenderStyle {
        get {
            let rawValue = defaults.string(forKey: Keys.renderStyle) ?? RenderStyle.horizontal.rawValue
            return RenderStyle(rawValue: rawValue) ?? .horizontal
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.renderStyle)
            notifyChange()
        }
    }

    public var sortOrder: SortOrder {
        get {
            let rawValue = defaults.string(forKey: Keys.sortOrder) ?? SortOrder.lastUsed.rawValue
            return SortOrder(rawValue: rawValue) ?? .lastUsed
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.sortOrder)
            notifyChange()
        }
    }

    public var hotkeyBindings: HotkeyBindings {
        guard let stored = defaults.dictionary(forKey: Keys.hotkeyBindings),
              let all = stored[WorkspaceScope.allWorkspaces.rawValue] as? String,
              let workspace = stored[WorkspaceScope.currentWorkspace.rawValue] as? String,
              let allModifier = HotkeyModifier(rawValue: all),
              let workspaceModifier = HotkeyModifier(rawValue: workspace),
              allModifier == .none || allModifier != workspaceModifier else {
            return .defaults
        }
        return HotkeyBindings(allWindows: allModifier, currentWorkspace: workspaceModifier)
    }

    public func setHotkeyModifier(_ modifier: HotkeyModifier, for scope: WorkspaceScope) {
        hotkeyLock.withLock {
            let bindings = hotkeyBindings
            let all: HotkeyModifier
            let workspace: HotkeyModifier
            switch scope {
            case .allWorkspaces:
                all = modifier
                workspace = modifier != .none && modifier == bindings.currentWorkspace
                    ? bindings.allWindows : bindings.currentWorkspace
            case .currentWorkspace:
                all = modifier != .none && modifier == bindings.allWindows
                    ? bindings.currentWorkspace : bindings.allWindows
                workspace = modifier
            }
            defaults.set([
                WorkspaceScope.allWorkspaces.rawValue: all.rawValue,
                WorkspaceScope.currentWorkspace.rawValue: workspace.rawValue
            ], forKey: Keys.hotkeyBindings)
        }
        notifyChange()
    }

    // MARK: - Private

    private func notifyChange() {
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }
}
