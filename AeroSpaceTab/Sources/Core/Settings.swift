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

/// Manages app settings with UserDefaults persistence
public final class Settings: @unchecked Sendable {

    public static let shared = Settings()

    private let defaults: UserDefaults

    // MARK: - Keys

    private enum Keys {
        static let isEnabled = "isEnabled"
        static let renderStyle = "renderStyle"
        static let sortOrder = "sortOrder"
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

    // MARK: - Private

    private func notifyChange() {
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }
}
