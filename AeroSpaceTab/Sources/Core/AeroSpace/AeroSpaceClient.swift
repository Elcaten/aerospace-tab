import Foundation

// MARK: - Errors

/// Errors that can occur when interacting with AeroSpace CLI
public enum AeroSpaceClientError: Error, Equatable, LocalizedError {
    case aerospaceNotInstalled
    case commandFailed(String)
    case parseError(String)

    public var errorDescription: String? {
        switch self {
        case .aerospaceNotInstalled:
            return "AeroSpace is not installed at the expected location"
        case .commandFailed(let message):
            return "AeroSpace command failed: \(message)"
        case .parseError(let message):
            return "Failed to parse AeroSpace output: \(message)"
        }
    }
}

// MARK: - Protocol

/// Protocol for AeroSpace CLI operations, enabling testability
public protocol AeroSpaceClientProtocol: Sendable {
    func listWindows() async throws -> [WindowInfo]
    func listWindowsInWorkspace(_ workspace: String) async throws -> [WindowInfo]
    func getFocusedWorkspace() async throws -> String
    func focusWindow(windowId: Int) async throws
    func closeWindow(windowId: Int) async throws
    func listAllWorkspaces() async throws -> [String]
}

// MARK: - Client Implementation

/// Client for interacting with AeroSpace window manager via CLI
public final class AeroSpaceClient: AeroSpaceClientProtocol, Sendable {

    // MARK: - Properties

    private let aerospaceExecutable: String

    /// Common installation paths for AeroSpace
    private static let defaultPaths = [
        "/opt/homebrew/bin/aerospace",  // Apple Silicon Homebrew
        "/usr/local/bin/aerospace",      // Intel Homebrew
        "/usr/bin/aerospace"             // System path
    ]

    // MARK: - Initialization

    /// Creates a new AeroSpace client
    /// - Parameter aerospaceExecutable: Path to the aerospace executable.
    ///   If nil, searches common installation paths.
    public init(aerospaceExecutable: String? = nil) {
        if let path = aerospaceExecutable {
            self.aerospaceExecutable = path
        } else {
            self.aerospaceExecutable = Self.findAeroSpaceExecutable() ?? Self.defaultPaths[0]
        }
    }

    // MARK: - Public API

    /// Lists all windows across all workspaces
    public func listWindows() async throws -> [WindowInfo] {
        Logger.debug("Listing all windows", category: .aerospace)
        let output = try await runCommand(["list-windows", "--all", "--json"])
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

    // MARK: - Private - Executable Discovery

    private static func findAeroSpaceExecutable() -> String? {
        for path in defaultPaths {
            if FileManager.default.fileExists(atPath: path) {
                Logger.debug("Found AeroSpace at: \(path)", category: .aerospace)
                return path
            }
        }
        Logger.warning("AeroSpace not found in common paths", category: .aerospace)
        return nil
    }

    // MARK: - Private - Command Execution

    private func runCommand(_ arguments: [String]) async throws -> String {
        // Check if aerospace is installed
        guard FileManager.default.fileExists(atPath: aerospaceExecutable) else {
            Logger.error("AeroSpace not found at: \(aerospaceExecutable)", category: .aerospace)
            throw AeroSpaceClientError.aerospaceNotInstalled
        }

        return try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: aerospaceExecutable)
            process.arguments = arguments

            let pipe = Pipe()
            let errorPipe = Pipe()
            process.standardOutput = pipe
            process.standardError = errorPipe

            do {
                try process.run()
                process.waitUntilExit()

                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let output = String(data: data, encoding: .utf8) ?? ""

                if process.terminationStatus != 0 {
                    let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
                    let errorOutput = String(data: errorData, encoding: .utf8) ?? output
                    Logger.error("Command failed with status \(process.terminationStatus): \(errorOutput)", category: .aerospace)
                    continuation.resume(throwing: AeroSpaceClientError.commandFailed(errorOutput))
                } else {
                    continuation.resume(returning: output)
                }
            } catch {
                Logger.error("Failed to run command", error: error, category: .aerospace)
                continuation.resume(throwing: AeroSpaceClientError.commandFailed(error.localizedDescription))
            }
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
