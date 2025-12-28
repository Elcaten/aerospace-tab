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
            let apps = try await fetchCurrentWorkspaceApps()

            guard !apps.isEmpty else {
                state = .idle
                return
            }

            panel.setApps(apps)
            panel.showPanel()

            // If there's more than one app, select the second one (next app)
            if apps.count > 1 {
                panel.selectNext()
            }
        } catch {
            print("Failed to fetch workspace apps: \(error)")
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

        if let selectedApp = panel.selectedApp,
           let window = selectedApp.primaryWindow {
            do {
                try await aerospaceClient.focusWindow(windowId: window.windowId)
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

    private func fetchCurrentWorkspaceApps() async throws -> [AppGroup] {
        let workspace = try await aerospaceClient.getFocusedWorkspace()
        let windows = try await aerospaceClient.listWindowsInWorkspace(workspace)
        return groupWindowsByApp(windows)
    }
}
