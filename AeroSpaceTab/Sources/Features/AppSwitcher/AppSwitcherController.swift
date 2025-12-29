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

        // Capture selected window BEFORE hiding panel (hidePanel resets selection)
        let selectedWindow = panel.selectedWindow
        panel.hidePanel()

        if let selectedWindow = selectedWindow {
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

    // MARK: - Type-to-Search

    /// Handles a character typed by the user for search filtering
    public func handleCharacterInput(_ character: String) {
        guard state == .active else {
            Logger.debug("handleCharacterInput called while idle, ignoring", category: .switcher)
            return
        }
        panel.handleCharacterInput(character)
        Logger.debug("Search input: '\(panel.searchText)'", category: .switcher)
    }

    /// Handles backspace key for search filtering
    public func handleBackspace() {
        guard state == .active else {
            Logger.debug("handleBackspace called while idle, ignoring", category: .switcher)
            return
        }
        panel.handleBackspace()
        Logger.debug("Search input after backspace: '\(panel.searchText)'", category: .switcher)
    }

    // MARK: - Number Shortcuts

    /// Selects a window by index and commits immediately
    public func selectAndCommit(index: Int) async {
        guard state == .active else {
            Logger.debug("selectAndCommit called while idle, ignoring", category: .switcher)
            return
        }

        panel.selectIndex(index)
        await commit()
    }

    // MARK: - Quick Actions

    /// Closes the currently selected window
    public func closeSelectedWindow() async {
        guard state == .active else {
            Logger.debug("closeSelectedWindow called while idle, ignoring", category: .switcher)
            return
        }

        guard let selectedWindow = panel.selectedWindow else {
            Logger.warning("No window selected to close", category: .switcher)
            return
        }

        Logger.info("Closing window: \(selectedWindow.windowId) (\(selectedWindow.appName))", category: .switcher)

        do {
            try await aerospaceClient.closeWindow(windowId: selectedWindow.windowId)
            // Refresh the window list
            await refreshWindowList()
        } catch {
            Logger.error("Failed to close window", error: error, category: .switcher)
        }
    }

    /// Hides/minimizes the currently selected window
    public func hideSelectedWindow() async {
        guard state == .active else {
            Logger.debug("hideSelectedWindow called while idle, ignoring", category: .switcher)
            return
        }

        guard let selectedWindow = panel.selectedWindow else {
            Logger.warning("No window selected to hide", category: .switcher)
            return
        }

        Logger.info("Hiding window: \(selectedWindow.windowId) (\(selectedWindow.appName))", category: .switcher)

        // Hide the app using NSRunningApplication
        if let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == selectedWindow.appName }) {
            app.hide()
            // Refresh the window list
            await refreshWindowList()
        }
    }

    /// Quits the app of the currently selected window
    public func quitSelectedApp() async {
        guard state == .active else {
            Logger.debug("quitSelectedApp called while idle, ignoring", category: .switcher)
            return
        }

        guard let selectedWindow = panel.selectedWindow else {
            Logger.warning("No window selected to quit", category: .switcher)
            return
        }

        Logger.info("Quitting app: \(selectedWindow.appName)", category: .switcher)

        // Quit the app using NSRunningApplication
        if let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == selectedWindow.appName }) {
            app.terminate()
            // Refresh the window list after a short delay
            try? await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
            await refreshWindowList()
        }
    }

    /// Refreshes the window list while keeping the switcher active
    private func refreshWindowList() async {
        do {
            let windows = try await fetchCurrentWorkspaceWindows()

            if windows.isEmpty {
                Logger.info("No more windows in workspace after action", category: .switcher)
                panel.hidePanel()
                state = .idle
                return
            }

            let sortedWindows = sortWindows(windows)
            let renderStyle = Settings.shared.renderStyle
            panel.setWindows(sortedWindows, renderStyle: renderStyle)

            Logger.debug("Refreshed window list with \(sortedWindows.count) windows", category: .switcher)
        } catch {
            Logger.error("Failed to refresh window list", error: error, category: .switcher)
        }
    }

    // MARK: - Private - Data Fetching

    private func fetchCurrentWorkspaceWindows() async throws -> [WindowInfo] {
        let workspaceScope = Settings.shared.workspaceScope

        switch workspaceScope {
        case .currentWorkspace:
            return try await fetchWindowsFromCurrentWorkspace()
        case .allWorkspaces:
            return try await fetchWindowsFromAllWorkspaces()
        }
    }

    private func fetchWindowsFromCurrentWorkspace() async throws -> [WindowInfo] {
        Logger.debug("Fetching current workspace windows", category: .switcher)

        let workspace = try await aerospaceClient.getFocusedWorkspace()
        var windows = try await aerospaceClient.listWindowsInWorkspace(workspace)

        // Tag windows with their workspace
        for i in windows.indices {
            windows[i].workspace = workspace
        }

        // Prune stale windows from tracker
        let activeIds = Set(windows.map { $0.windowId })
        windowOrderTracker.pruneStaleWindows(activeWindowIds: activeIds)

        Logger.debug("Fetched \(windows.count) windows from workspace '\(workspace)'", category: .switcher)
        return windows
    }

    private func fetchWindowsFromAllWorkspaces() async throws -> [WindowInfo] {
        Logger.debug("Fetching windows from all workspaces", category: .switcher)

        let workspaces = try await aerospaceClient.listAllWorkspaces()
        var allWindows: [WindowInfo] = []

        for workspace in workspaces {
            var windows = try await aerospaceClient.listWindowsInWorkspace(workspace)
            // Tag each window with its workspace
            for i in windows.indices {
                windows[i].workspace = workspace
            }
            allWindows.append(contentsOf: windows)
        }

        // Prune stale windows from tracker
        let activeIds = Set(allWindows.map { $0.windowId })
        windowOrderTracker.pruneStaleWindows(activeWindowIds: activeIds)

        Logger.debug("Fetched \(allWindows.count) windows from \(workspaces.count) workspaces", category: .switcher)
        return allWindows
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
