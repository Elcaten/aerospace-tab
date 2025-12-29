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

    public var displayName: String {
        switch self {
        case .command:
            return "⌘ Command"
        case .option:
            return "⌥ Option"
        case .control:
            return "⌃ Control"
        }
    }
}

/// Manages app settings with UserDefaults persistence
public final class Settings: @unchecked Sendable {

    public static let shared = Settings()

    private let defaults: UserDefaults

    // MARK: - Keys

    private enum Keys {
        static let isEnabled = "isEnabled"
        static let renderStyle = "renderStyle"
        static let sortOrder = "sortOrder"
        static let workspaceScope = "workspaceScope"
        static let hotkeyModifier = "hotkeyModifier"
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
            Keys.sortOrder: SortOrder.lastUsed.rawValue,
            Keys.workspaceScope: WorkspaceScope.currentWorkspace.rawValue,
            Keys.hotkeyModifier: HotkeyModifier.command.rawValue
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

    public var workspaceScope: WorkspaceScope {
        get {
            let rawValue = defaults.string(forKey: Keys.workspaceScope) ?? WorkspaceScope.currentWorkspace.rawValue
            return WorkspaceScope(rawValue: rawValue) ?? .currentWorkspace
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.workspaceScope)
            notifyChange()
        }
    }

    public var hotkeyModifier: HotkeyModifier {
        get {
            let rawValue = defaults.string(forKey: Keys.hotkeyModifier) ?? HotkeyModifier.command.rawValue
            return HotkeyModifier(rawValue: rawValue) ?? .command
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.hotkeyModifier)
            notifyChange()
        }
    }

    // MARK: - Private

    private func notifyChange() {
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }
}
