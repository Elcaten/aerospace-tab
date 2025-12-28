import AppKit
import AeroSpaceTabCore

/// Coordinates the app switcher functionality
@MainActor
public final class AppSwitcherController {

    public enum State: Equatable {
        case idle
        case active
    }

    private let aerospaceClient: AeroSpaceClientProtocol
    private let panel: AppSwitcherPanel
    private let windowOrderTracker: WindowOrderTracker
    private var state: State = .idle

    public init(
        aerospaceClient: AeroSpaceClientProtocol? = nil,
        windowOrderTracker: WindowOrderTracker? = nil
    ) {
        self.aerospaceClient = aerospaceClient ?? AeroSpaceClient()
        self.panel = AppSwitcherPanel()
        self.windowOrderTracker = windowOrderTracker ?? WindowOrderTracker.shared
    }

    /// Called when Cmd+Tab is pressed (initial activation)
    public func activate() async {
        guard state == .idle else {
            // Already active, just move to next
            selectNext()
            return
        }

        state = .active

        do {
            let windows = try await fetchCurrentWorkspaceWindows()

            guard !windows.isEmpty else {
                state = .idle
                return
            }

            // Sort windows based on settings
            let sortedWindows = sortWindows(windows)

            // Get render style from settings
            let renderStyle = Settings.shared.renderStyle

            panel.setWindows(sortedWindows, renderStyle: renderStyle)
            panel.showPanel()

            // If there's more than one window, select the second one (next window)
            if sortedWindows.count > 1 {
                panel.selectNext()
            }
        } catch {
            print("Failed to fetch workspace windows: \(error)")
            state = .idle
        }
    }

    /// Called when Tab is pressed while Cmd is held
    public func selectNext() {
        guard state == .active else { return }
        panel.selectNext()
    }

    /// Called when Shift+Tab is pressed while Cmd is held
    public func selectPrevious() {
        guard state == .active else { return }
        panel.selectPrevious()
    }

    /// Called when Cmd is released - commits the selection
    public func commit() async {
        guard state == .active else { return }

        panel.hidePanel()

        if let selectedWindow = panel.selectedWindow {
            // Record this window as most recently used
            windowOrderTracker.recordWindowFocused(selectedWindow.windowId)

            do {
                try await aerospaceClient.focusWindow(windowId: selectedWindow.windowId)
            } catch {
                print("Failed to focus window: \(error)")
            }
        }

        state = .idle
    }

    /// Called to cancel without selecting
    public func cancel() {
        guard state == .active else { return }
        panel.hidePanel()
        state = .idle
    }

    /// Returns the current state
    public var currentState: State {
        state
    }

    // MARK: - Private

    private func fetchCurrentWorkspaceWindows() async throws -> [WindowInfo] {
        let workspace = try await aerospaceClient.getFocusedWorkspace()
        let windows = try await aerospaceClient.listWindowsInWorkspace(workspace)

        // Prune stale windows from tracker
        let activeIds = Set(windows.map { $0.windowId })
        windowOrderTracker.pruneStaleWindows(activeWindowIds: activeIds)

        return windows
    }

    private func sortWindows(_ windows: [WindowInfo]) -> [WindowInfo] {
        let sortOrder = Settings.shared.sortOrder

        switch sortOrder {
        case .lastUsed:
            return windowOrderTracker.sortByLastUsed(windows)
        case .alphabetical:
            return sortWindowsAlphabetically(windows)
        }
    }

    private func sortWindowsAlphabetically(_ windows: [WindowInfo]) -> [WindowInfo] {
        return windows.sorted { window1, window2 in
            // First compare by app name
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
