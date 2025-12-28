import Foundation
import os.log

/// Centralized logging for AeroSpace Tab
/// Uses Apple's unified logging system (os.log) for proper log management
public enum Logger {

    // MARK: - Subsystem

    private static let subsystem = "com.aerospacelab.AeroSpaceTab"

    // MARK: - Categories

    private static let general = OSLog(subsystem: subsystem, category: "general")
    private static let hotkey = OSLog(subsystem: subsystem, category: "hotkey")
    private static let aerospace = OSLog(subsystem: subsystem, category: "aerospace")
    private static let switcher = OSLog(subsystem: subsystem, category: "switcher")
    private static let settings = OSLog(subsystem: subsystem, category: "settings")

    // MARK: - Log Levels

    /// Log informational messages
    public static func info(_ message: String, category: Category = .general) {
        os_log(.info, log: category.log, "%{public}@", message)
    }

    /// Log debug messages (only visible in Console.app with appropriate settings)
    public static func debug(_ message: String, category: Category = .general) {
        os_log(.debug, log: category.log, "%{public}@", message)
    }

    /// Log warning messages
    public static func warning(_ message: String, category: Category = .general) {
        os_log(.default, log: category.log, "⚠️ %{public}@", message)
    }

    /// Log error messages
    public static func error(_ message: String, category: Category = .general) {
        os_log(.error, log: category.log, "❌ %{public}@", message)
    }

    /// Log error with associated Error object
    public static func error(_ message: String, error: Error, category: Category = .general) {
        os_log(.error, log: category.log, "❌ %{public}@: %{public}@", message, String(describing: error))
    }

    /// Log fault messages (for critical issues that should never happen)
    public static func fault(_ message: String, category: Category = .general) {
        os_log(.fault, log: category.log, "🔥 %{public}@", message)
    }

    // MARK: - Categories Enum

    public enum Category {
        case general
        case hotkey
        case aerospace
        case switcher
        case settings

        fileprivate var log: OSLog {
            switch self {
            case .general:
                return Logger.general
            case .hotkey:
                return Logger.hotkey
            case .aerospace:
                return Logger.aerospace
            case .switcher:
                return Logger.switcher
            case .settings:
                return Logger.settings
            }
        }
    }
}
