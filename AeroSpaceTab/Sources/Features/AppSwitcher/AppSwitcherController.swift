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
    private var state: State = .idle

    public init(aerospaceClient: AeroSpaceClientProtocol? = nil) {
        self.aerospaceClient = aerospaceClient ?? AeroSpaceClient()
        self.panel = AppSwitcherPanel()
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

            // Get render style from settings
            let renderStyle = Settings.shared.renderStyle

            panel.setWindows(windows, renderStyle: renderStyle)
            panel.showPanel()

            // If there's more than one window, select the second one (next window)
            if windows.count > 1 {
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
        return windows
    }
}
