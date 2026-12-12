import Foundation

// MARK: - Errors

/// Errors that can occur when communicating with AeroSpace.
public enum AeroSpaceClientError: Error, Equatable, LocalizedError {
    case socketUnavailable
    case unsupportedProtocol(UInt32)
    case timedOut
    case transportError(String)
    case commandFailed(String)
    case parseError(String)

    public var errorDescription: String? {
        switch self {
        case .socketUnavailable:
            return "AeroSpace socket is unavailable. Start AeroSpace 0.21.0-Beta or later."
        case .unsupportedProtocol(let version):
            return "AeroSpace uses socket protocol \(version). Install an AeroSpace version that supports protocol 1 (0.21.0-Beta or later)."
        case .timedOut:
            return "AeroSpace did not reply within the time limit."
        case .transportError(let message):
            return "AeroSpace socket error: \(message)"
        case .commandFailed(let message):
            return "AeroSpace command failed: \(message)"
        case .parseError(let message):
            return "Failed to parse AeroSpace output: \(message)"
        }
    }
}

// MARK: - Protocol

/// Commands that AeroSpace Tab sends to AeroSpace.
public protocol AeroSpaceClientProtocol: Sendable {
    func listWindows() async throws -> [WindowInfo]
    func listWindowsInWorkspace(_ workspace: String) async throws -> [WindowInfo]
    func getFocusedWorkspace() async throws -> String
    func focusWindow(windowId: Int) async throws
    func closeWindow(windowId: Int) async throws
    func listAllWorkspaces() async throws -> [String]
}

// MARK: - Client Implementation

/// Client that sends commands to the AeroSpace socket.
public final class AeroSpaceClient: AeroSpaceClientProtocol, Sendable {

    private let socket: AeroSpaceSocket

    public convenience init() {
        self.init(socketPath: "/tmp/bobko.aerospace-\(NSUserName()).sock")
    }

    init(socketPath: String, timeout: Duration = .seconds(2)) {
        socket = AeroSpaceSocket(path: socketPath, timeout: timeout)
    }

    // MARK: - Public API

    /// Lists all windows with their workspace names.
    public func listWindows() async throws -> [WindowInfo] {
        Logger.debug("Listing all windows", category: .aerospace)
        let output = try await runCommand([
            "list-windows", "--all", "--json",
            "--format", "%{window-id} %{app-name} %{window-title} %{workspace}"
        ])
        let windows = try parseWindowsJSON(output)
        Logger.debug("Found \(windows.count) windows", category: .aerospace)
        return windows
    }

    /// Lists windows in a specific workspace
    public func listWindowsInWorkspace(_ workspace: String) async throws -> [WindowInfo] {
        Logger.debug("Listing windows in workspace: \(workspace)", category: .aerospace)
        let output = try await runCommand(["list-windows", "--workspace", workspace, "--json"])
        let windows = try parseWindowsJSON(output)
        Logger.debug("Found \(windows.count) windows in workspace \(workspace)", category: .aerospace)
        return windows
    }

    /// Gets the currently focused workspace name
    public func getFocusedWorkspace() async throws -> String {
        Logger.debug("Getting focused workspace", category: .aerospace)
        let output = try await runCommand(["list-workspaces", "--focused"])
        let workspace = output.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !workspace.isEmpty else {
            Logger.error("Empty workspace name returned", category: .aerospace)
            throw AeroSpaceClientError.parseError("Empty workspace name")
        }

        Logger.debug("Focused workspace: \(workspace)", category: .aerospace)
        return workspace
    }

    /// Focuses a specific window by its ID
    public func focusWindow(windowId: Int) async throws {
        Logger.debug("Focusing window: \(windowId)", category: .aerospace)
        _ = try await runCommand(["focus", "--window-id", String(windowId)])
        Logger.info("Focused window \(windowId)", category: .aerospace)
    }

    /// Closes a specific window by its ID
    public func closeWindow(windowId: Int) async throws {
        Logger.debug("Closing window: \(windowId)", category: .aerospace)
        _ = try await runCommand(["close", "--window-id", String(windowId)])
        Logger.info("Closed window \(windowId)", category: .aerospace)
    }

    /// Lists all workspace names
    public func listAllWorkspaces() async throws -> [String] {
        Logger.debug("Listing all workspaces", category: .aerospace)
        let output = try await runCommand(["list-workspaces", "--all"])
        let workspaces = output.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        Logger.debug("Found \(workspaces.count) workspaces", category: .aerospace)
        return workspaces
    }

    // MARK: - Private - Command Execution

    private func runCommand(_ arguments: [String]) async throws -> String {
        do {
            return try await socket.run(arguments)
        } catch {
            Logger.error(error.localizedDescription, category: .aerospace)
            throw error
        }
    }

    // MARK: - Private - JSON Parsing

    private func parseWindowsJSON(_ json: String) throws -> [WindowInfo] {
        guard let data = json.data(using: .utf8) else {
            Logger.error("Invalid UTF-8 data in JSON response", category: .aerospace)
            throw AeroSpaceClientError.parseError("Invalid UTF-8 data")
        }

        // Handle empty response (no windows)
        let trimmed = json.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "[]" {
            return []
        }

        do {
            let windows = try JSONDecoder().decode([WindowInfo].self, from: data)
            return windows
        } catch {
            Logger.error("JSON decode error", error: error, category: .aerospace)
            throw AeroSpaceClientError.parseError("JSON decode error: \(error.localizedDescription)")
        }
    }
}

// MARK: - Window Grouping Helper

/// Groups windows by app for the switcher UI
public func groupWindowsByApp(_ windows: [WindowInfo]) -> [AppGroup] {
    var groups: [String: [WindowInfo]] = [:]

    for window in windows {
        groups[window.appName, default: []].append(window)
    }

    return groups.map { appName, windows in
        AppGroup(appName: appName, windows: windows)
    }.sorted { $0.appName.localizedCaseInsensitiveCompare($1.appName) == .orderedAscending }
}
