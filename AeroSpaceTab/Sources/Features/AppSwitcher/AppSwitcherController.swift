import Foundation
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

    private enum WindowSource {
        case allWorkspaces
        case workspace(String)
    }

    private struct Session {
        let id = UUID()
        var isReady = false
    }

    // MARK: - Properties

    private let aerospaceClient: AeroSpaceClientProtocol
    private let panel: AppSwitcherPanel
    private let windowOrderTracker: WindowOrderTracker
    private var session: Session?

    // MARK: - Initialization

    /// Creates a new app switcher controller
    /// - Parameters:
    ///   - aerospaceClient: Client for AeroSpace commands (defaults to the socket client)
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

    /// Handles events in order so a release can commit after the window list loads.
    public func handleHotkeyEvents(_ events: AsyncStream<HotkeyEvent>) async {
        for await event in events {
            guard !Task.isCancelled else { return }
            await handleHotkeyEvent(event)
        }
    }

    private func handleHotkeyEvent(_ event: HotkeyEvent) async {
        Logger.debug("Hotkey event received: \(event)", category: .hotkey)

        switch event {
        case .activate(let scope, let backwards):
            await activate(scope: scope, backwards: backwards)
        case .cycle(let backwards):
            if backwards {
                selectPrevious()
            } else {
                selectNext()
            }
        case .modifierReleased:
            await commit()
        case .escapePressed:
            cancel()
        case .characterTyped(let character):
            handleCharacterInput(character)
        case .backspacePressed:
            handleBackspace()
        case .numberPressed(let number):
            await selectAndCommit(index: number - 1)
        }
    }

    /// Starts a switcher session with the specified scope.
    public func activate(scope: WorkspaceScope, backwards: Bool = false) async {
        guard session == nil else { return }

        let newSession = Session()
        session = newSession

        do {
            let source: WindowSource
            switch scope {
            case .allWorkspaces:
                source = .allWorkspaces
            case .currentWorkspace:
                source = .workspace(try await aerospaceClient.getFocusedWorkspace())
            }

            guard session?.id == newSession.id else { return }
            try Task.checkCancellation()
            let windows = try await fetchWindows(from: source)

            guard session?.id == newSession.id else { return }
            try Task.checkCancellation()
            guard !windows.isEmpty else {
                session = nil
                return
            }

            session?.isReady = true
            panel.setWindows(sortWindows(windows), renderStyle: Settings.shared.renderStyle)
            if backwards {
                panel.selectPrevious()
            } else {
                panel.selectNext()
            }
            panel.showPanel()
        } catch {
            guard session?.id == newSession.id else { return }
            session = nil
            if !Task.isCancelled {
                Logger.error("Failed to fetch windows", error: error, category: .switcher)
            }
        }
    }

    /// Called when Tab is pressed while the shortcut modifier is held
    public func selectNext() {
        guard session?.isReady == true else {
            Logger.debug("selectNext called while idle, ignoring", category: .switcher)
            return
        }
        panel.selectNext()
        Logger.debug("Selected next window", category: .switcher)
    }

    /// Called when Shift+Tab is pressed while the shortcut modifier is held
    public func selectPrevious() {
        guard session?.isReady == true else {
            Logger.debug("selectPrevious called while idle, ignoring", category: .switcher)
            return
        }
        panel.selectPrevious()
        Logger.debug("Selected previous window", category: .switcher)
    }

    /// Commits the selection when the shortcut modifier is released
    public func commit() async {
        guard session?.isReady == true else {
            Logger.debug("commit called while idle, ignoring", category: .switcher)
            return
        }

        Logger.info("Committing selection", category: .switcher)

        // Capture selected window BEFORE hiding panel (hidePanel resets selection)
        let selectedWindow = panel.selectedWindow
        panel.hidePanel()
        session = nil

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
    }

    /// Called to cancel without selecting
    public func cancel() {
        guard session != nil else {
            Logger.debug("cancel called while idle, ignoring", category: .switcher)
            return
        }

        Logger.info("Cancelling app switcher", category: .switcher)
        panel.hidePanel()
        session = nil
    }

    /// Returns the current state
    public var currentState: State {
        session == nil ? .idle : .active
    }

    // MARK: - Type-to-Search

    /// Handles a character typed by the user for search filtering
    public func handleCharacterInput(_ character: String) {
        guard session?.isReady == true else {
            Logger.debug("handleCharacterInput called while idle, ignoring", category: .switcher)
            return
        }
        panel.handleCharacterInput(character)
        Logger.debug("Search input: '\(panel.searchText)'", category: .switcher)
    }

    /// Handles backspace key for search filtering
    public func handleBackspace() {
        guard session?.isReady == true else {
            Logger.debug("handleBackspace called while idle, ignoring", category: .switcher)
            return
        }
        panel.handleBackspace()
        Logger.debug("Search input after backspace: '\(panel.searchText)'", category: .switcher)
    }

    // MARK: - Number Shortcuts

    /// Selects a window by index and commits immediately
    public func selectAndCommit(index: Int) async {
        guard session?.isReady == true else {
            Logger.debug("selectAndCommit called while idle, ignoring", category: .switcher)
            return
        }

        guard panel.selectIndex(index) else { return }
        await commit()
    }

    // MARK: - Private - Data Fetching

    private func fetchWindows(from source: WindowSource) async throws -> [WindowInfo] {
        switch source {
        case .allWorkspaces:
            let windows = try await aerospaceClient.listWindows()
            try Task.checkCancellation()
            windowOrderTracker.pruneStaleWindows(activeWindowIds: Set(windows.map(\.windowId)))
            return windows
        case .workspace(let workspace):
            var windows = try await aerospaceClient.listWindowsInWorkspace(workspace)
            for index in windows.indices {
                windows[index].workspace = workspace
            }
            return windows
        }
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
