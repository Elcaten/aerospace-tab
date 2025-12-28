import AppKit
import AeroSpaceTabCore

// MARK: - App Switcher Controller

/// Coordinates the app switcher functionality, managing state and user interactions.
@MainActor
public final class AppSwitcherController {

    // MARK: - Types

    /// Represents the current state of the app switcher
    public enum State: Equatable, CustomStringConvertible {
        case idle
        case active

        public var description: String {
            switch self {
            case .idle:
                return "idle"
            case .active:
                return "active"
            }
        }
    }

    // MARK: - Properties

    private let aerospaceClient: AeroSpaceClientProtocol
    private let panel: AppSwitcherPanel
    private let windowOrderTracker: WindowOrderTracker
    private var state: State = .idle

    // MARK: - Initialization

    /// Creates a new app switcher controller
    /// - Parameters:
    ///   - aerospaceClient: Client for AeroSpace CLI operations (defaults to standard client)
    ///   - windowOrderTracker: Tracker for window focus order (defaults to shared instance)
    public init(
        aerospaceClient: AeroSpaceClientProtocol? = nil,
        windowOrderTracker: WindowOrderTracker? = nil
    ) {
        self.aerospaceClient = aerospaceClient ?? AeroSpaceClient()
        self.panel = AppSwitcherPanel()
        self.windowOrderTracker = windowOrderTracker ?? WindowOrderTracker.shared

        Logger.debug("AppSwitcherController initialized", category: .switcher)
    }

    // MARK: - Public API

    /// Called when Cmd+Tab is pressed (initial activation)
    public func activate() async {
        guard state == .idle else {
            // Already active, just move to next
            Logger.debug("Already active, selecting next", category: .switcher)
            selectNext()
            return
        }

        Logger.info("Activating app switcher", category: .switcher)
        state = .active

        do {
            let windows = try await fetchCurrentWorkspaceWindows()

            guard !windows.isEmpty else {
                Logger.info("No windows in workspace, staying idle", category: .switcher)
                state = .idle
                return
            }

            // Sort windows based on settings
            let sortedWindows = sortWindows(windows)
            Logger.debug("Sorted \(sortedWindows.count) windows", category: .switcher)

            // Get render style from settings
            let renderStyle = Settings.shared.renderStyle

            panel.setWindows(sortedWindows, renderStyle: renderStyle)
            panel.showPanel()

            // If there's more than one window, select the second one (next window)
            if sortedWindows.count > 1 {
                panel.selectNext()
            }

            Logger.info("App switcher panel displayed with \(sortedWindows.count) windows", category: .switcher)

        } catch {
            Logger.error("Failed to fetch workspace windows", error: error, category: .switcher)
            state = .idle
        }
    }

    /// Called when Tab is pressed while Cmd is held
    public func selectNext() {
        guard state == .active else {
            Logger.debug("selectNext called while idle, ignoring", category: .switcher)
            return
        }
        panel.selectNext()
        Logger.debug("Selected next window", category: .switcher)
    }

    /// Called when Shift+Tab is pressed while Cmd is held
    public func selectPrevious() {
        guard state == .active else {
            Logger.debug("selectPrevious called while idle, ignoring", category: .switcher)
            return
        }
        panel.selectPrevious()
        Logger.debug("Selected previous window", category: .switcher)
    }

    /// Called when Cmd is released - commits the selection
    public func commit() async {
        guard state == .active else {
            Logger.debug("commit called while idle, ignoring", category: .switcher)
            return
        }

        Logger.info("Committing selection", category: .switcher)
        panel.hidePanel()

        if let selectedWindow = panel.selectedWindow {
            // Record this window as most recently used
            windowOrderTracker.recordWindowFocused(selectedWindow.windowId)
            Logger.debug("Recorded window \(selectedWindow.windowId) as most recent", category: .switcher)

            do {
                try await aerospaceClient.focusWindow(windowId: selectedWindow.windowId)
                Logger.info("Focused window: \(selectedWindow.windowId) (\(selectedWindow.appName))", category: .switcher)
            } catch {
                Logger.error("Failed to focus window \(selectedWindow.windowId)", error: error, category: .switcher)
            }
        } else {
            Logger.warning("No window selected to commit", category: .switcher)
        }

        state = .idle
    }

    /// Called to cancel without selecting
    public func cancel() {
        guard state == .active else {
            Logger.debug("cancel called while idle, ignoring", category: .switcher)
            return
        }

        Logger.info("Cancelling app switcher", category: .switcher)
        panel.hidePanel()
        state = .idle
    }

    /// Returns the current state
    public var currentState: State {
        state
    }

    // MARK: - Private - Data Fetching

    private func fetchCurrentWorkspaceWindows() async throws -> [WindowInfo] {
        Logger.debug("Fetching current workspace windows", category: .switcher)

        let workspace = try await aerospaceClient.getFocusedWorkspace()
        let windows = try await aerospaceClient.listWindowsInWorkspace(workspace)

        // Prune stale windows from tracker
        let activeIds = Set(windows.map { $0.windowId })
        windowOrderTracker.pruneStaleWindows(activeWindowIds: activeIds)

        Logger.debug("Fetched \(windows.count) windows from workspace '\(workspace)'", category: .switcher)
        return windows
    }

    // MARK: - Private - Sorting

    private func sortWindows(_ windows: [WindowInfo]) -> [WindowInfo] {
        let sortOrder = Settings.shared.sortOrder

        Logger.debug("Sorting windows by: \(sortOrder.displayName)", category: .switcher)

        switch sortOrder {
        case .lastUsed:
            return windowOrderTracker.sortByLastUsed(windows)
        case .alphabetical:
            return sortWindowsAlphabetically(windows)
        }
    }

    private func sortWindowsAlphabetically(_ windows: [WindowInfo]) -> [WindowInfo] {
        return windows.sorted { window1, window2 in
            // First compare by app name (case-insensitive)
            let appComparison = window1.appName.localizedCaseInsensitiveCompare(window2.appName)
            if appComparison != .orderedSame {
                return appComparison == .orderedAscending
            }

            // Then by window title (if both have titles)
            let title1 = window1.windowTitle ?? ""
            let title2 = window2.windowTitle ?? ""
            let titleComparison = title1.localizedCaseInsensitiveCompare(title2)
            if titleComparison != .orderedSame {
                return titleComparison == .orderedAscending
            }

            // Finally by window ID for stability
            return window1.windowId < window2.windowId
        }
    }
}
