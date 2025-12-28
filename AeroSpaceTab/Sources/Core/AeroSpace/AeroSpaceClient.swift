import Foundation

/// Errors that can occur when interacting with AeroSpace CLI
public enum AeroSpaceClientError: Error, Equatable {
    case aerospaceNotInstalled
    case commandFailed(String)
    case parseError(String)
}

/// Protocol for AeroSpace CLI operations, enabling testability
public protocol AeroSpaceClientProtocol: Sendable {
    func listWindows() async throws -> [WindowInfo]
    func listWindowsInWorkspace(_ workspace: String) async throws -> [WindowInfo]
    func getFocusedWorkspace() async throws -> String
    func focusWindow(windowId: Int) async throws
}

/// Client for interacting with AeroSpace window manager via CLI
public final class AeroSpaceClient: AeroSpaceClientProtocol, Sendable {

    private let aerospaceExecutable: String

    public init(aerospaceExecutable: String = "/opt/homebrew/bin/aerospace") {
        self.aerospaceExecutable = aerospaceExecutable
    }

    /// Lists all windows across all workspaces
    public func listWindows() async throws -> [WindowInfo] {
        let output = try await runCommand(["list-windows", "--all", "--json"])
        return try parseWindowsJSON(output)
    }

    /// Lists windows in a specific workspace
    public func listWindowsInWorkspace(_ workspace: String) async throws -> [WindowInfo] {
        let output = try await runCommand(["list-windows", "--workspace", workspace, "--json"])
        return try parseWindowsJSON(output)
    }

    /// Gets the currently focused workspace name
    public func getFocusedWorkspace() async throws -> String {
        let output = try await runCommand(["list-workspaces", "--focused"])
        let workspace = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !workspace.isEmpty else {
            throw AeroSpaceClientError.parseError("Empty workspace name")
        }
        return workspace
    }

    /// Focuses a specific window by its ID
    public func focusWindow(windowId: Int) async throws {
        _ = try await runCommand(["focus", "--window-id", String(windowId)])
    }

    // MARK: - Private

    private func runCommand(_ arguments: [String]) async throws -> String {
        // Check if aerospace is installed
        guard FileManager.default.fileExists(atPath: aerospaceExecutable) else {
            throw AeroSpaceClientError.aerospaceNotInstalled
        }

        return try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: aerospaceExecutable)
            process.arguments = arguments

            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe

            do {
                try process.run()
                process.waitUntilExit()

                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let output = String(data: data, encoding: .utf8) ?? ""

                if process.terminationStatus != 0 {
                    continuation.resume(throwing: AeroSpaceClientError.commandFailed(output))
                } else {
                    continuation.resume(returning: output)
                }
            } catch {
                continuation.resume(throwing: AeroSpaceClientError.commandFailed(error.localizedDescription))
            }
        }
    }

    private func parseWindowsJSON(_ json: String) throws -> [WindowInfo] {
        guard let data = json.data(using: .utf8) else {
            throw AeroSpaceClientError.parseError("Invalid UTF-8 data")
        }

        do {
            let windows = try JSONDecoder().decode([WindowInfo].self, from: data)
            return windows
        } catch {
            throw AeroSpaceClientError.parseError("JSON decode error: \(error.localizedDescription)")
        }
    }
}

/// Groups windows by app for the switcher UI
public func groupWindowsByApp(_ windows: [WindowInfo]) -> [AppGroup] {
    var groups: [String: [WindowInfo]] = [:]

    for window in windows {
        let key = window.appBundleId ?? window.appName
        groups[key, default: []].append(window)
    }

    return groups.map { key, windows in
        let first = windows[0]
        return AppGroup(
            appName: first.appName,
            bundleId: first.appBundleId,
            windows: windows
        )
    }.sorted { $0.appName.localizedCaseInsensitiveCompare($1.appName) == .orderedAscending }
}
