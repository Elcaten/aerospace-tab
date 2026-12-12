import Darwin
import Foundation
import XCTest
@testable import AeroSpaceTabCore

@MainActor
final class AeroSpaceSocketTests: XCTestCase {
    private let listAllWindows = [
        "list-windows", "--all", "--json",
        "--format", "%{window-id} %{app-name} %{window-title} %{workspace}"
    ]

    func testCommandsUseSeparateConnectionsAndDecodeReplies() async throws {
        let windowJSON = """
        [
          {"window-id":42,"app-name":"Editor","window-title":"Café","workspace":"Café and work"},
          {"window-id":43,"app-name":"Terminal","window-title":null,"workspace":"1"}
        ]
        """
        let windows = [
            WindowInfo(windowId: 42, appName: "Editor", windowTitle: "Café", workspace: "Café and work"),
            WindowInfo(windowId: 43, appName: "Terminal", windowTitle: nil, workspace: "1")
        ]
        let workspace = "Café and work"
        let exchanges: [SocketServer.Exchange] = [
            .init(listAllWindows, .answer(stdout: windowJSON, fragmented: true)),
            .init(["list-windows", "--workspace", workspace, "--json"], .answer(stdout: "[]")),
            .init(["list-workspaces", "--focused"], .answer(stdout: " \(workspace)\n")),
            .init(["focus", "--window-id", "42"], .answer()),
            .init(["close", "--window-id", "42"], .answer()),
            .init(["list-workspaces", "--all"], .answer(stdout: "1\n\n \(workspace) \n"))
        ]

        try await withServer(exchanges) { client in
            let allWindows = try await client.listWindows()
            let workspaceWindows = try await client.listWindowsInWorkspace(workspace)
            let focusedWorkspace = try await client.getFocusedWorkspace()
            try await client.focusWindow(windowId: 42)
            try await client.closeWindow(windowId: 42)
            let workspaces = try await client.listAllWorkspaces()

            XCTAssertEqual(allWindows, windows)
            XCTAssertEqual(workspaceWindows, [])
            XCTAssertEqual(focusedWorkspace, workspace)
            XCTAssertEqual(workspaces, ["1", workspace])
        }
    }

    func testCommandFailureUsesServerOutput() async throws {
        let command = ["close", "--window-id", "42"]
        try await withServer([
            .init(command, .answer(exitCode: 1, stdout: "out", stderr: "Window not found")),
            .init(command, .answer(exitCode: 1, stdout: "out")),
            .init(command, .answer(exitCode: 2))
        ]) { client in
            for message in ["Window not found", "out", "Exit code 2."] {
                let error = await clientError { try await client.closeWindow(windowId: 42) }
                XCTAssertEqual(error, .commandFailed(message))
            }
        }
    }

    func testUnsupportedVersionClosesConnectionBeforeSendingCommand() async throws {
        try await withServer([.init([], .unsupportedVersion)]) { client in
            let error = await clientError { _ = try await client.listWindows() }
            XCTAssertEqual(error, .unsupportedProtocol(2))
        }
    }

    func testInvalidRepliesAndEarlyDisconnect() async throws {
        try await withServer([
            .init(listAllWindows, .invalidJSON),
            .init(listAllWindows, .oversized),
            .init(listAllWindows, .truncated)
        ]) { client in
            let invalidJSON = await clientError { _ = try await client.listWindows() }
            guard case .parseError(let message) = invalidJSON else {
                return XCTFail("Expected a reply parse error, got \(String(describing: invalidJSON))")
            }
            XCTAssertTrue(message.hasPrefix("Invalid socket reply:"))

            let oversized = await clientError { _ = try await client.listWindows() }
            XCTAssertEqual(oversized, .parseError("Invalid socket reply length: 16777217 bytes."))

            let truncated = await clientError { _ = try await client.listWindows() }
            XCTAssertEqual(truncated, .transportError("AeroSpace closed the connection while trying to read the reply."))
        }
    }

    func testNextRequestRecoversAfterMissingSocketAndTimeout() async throws {
        let path = SocketServer.newPath()
        defer { unlink(path) }
        let client = AeroSpaceClient(socketPath: path, timeout: .milliseconds(300))
        let command = ["list-workspaces", "--focused"]

        let missing = await clientError { _ = try await client.getFocusedWorkspace() }
        XCTAssertEqual(missing, .socketUnavailable)

        let stalledServer = try SocketServer(path: path)
        async let stalled: Void = stalledServer.serve([.init(command, .stall)])
        let timeout = await clientError { _ = try await client.getFocusedWorkspace() }
        XCTAssertEqual(timeout, .timedOut)
        try await stalled
        XCTAssertEqual(unlink(path), 0)

        let server = try SocketServer(path: path)
        async let served: Void = server.serve([.init(command, .answer(stdout: "2\n"))])
        let workspace = try await client.getFocusedWorkspace()
        XCTAssertEqual(workspace, "2")
        try await served
    }

    private func clientError(_ operation: () async throws -> Void) async -> AeroSpaceClientError? {
        do {
            try await operation()
            XCTFail("Expected an AeroSpace client error")
        } catch let error as AeroSpaceClientError {
            return error
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        return nil
    }

    private func withServer(
        _ exchanges: [SocketServer.Exchange],
        _ exercise: (AeroSpaceClient) async throws -> Void
    ) async throws {
        let server = try SocketServer(path: SocketServer.newPath())
        defer { unlink(server.path) }
        async let served: Void = server.serve(exchanges)
        try await exercise(AeroSpaceClient(socketPath: server.path))
        try await served
    }
}

private final class SocketServer: Sendable {
    struct Exchange: Sendable {
        let arguments: [String]
        let reply: Reply

        init(_ arguments: [String], _ reply: Reply) {
            self.arguments = arguments
            self.reply = reply
        }
    }

    enum Reply: Sendable {
        case answer(exitCode: Int32 = 0, stdout: String = "", stderr: String = "", fragmented: Bool = false)
        case unsupportedVersion
        case invalidJSON
        case oversized
        case truncated
        case stall
    }

    let path: String
    private let listener: Int32

    static func newPath() -> String {
        "/tmp/aerospace-tab-\(UUID().uuidString).sock"
    }

    init(path: String) throws {
        let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw Self.posixError("socket") }

        var address = sockaddr_un()
        let size = socklen_t(MemoryLayout<sockaddr_un>.size)
        address.sun_len = UInt8(size)
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) {
            $0.copyBytes(from: path.utf8CString.map(UInt8.init(bitPattern:)))
        }
        let bound = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(descriptor, $0, size)
            }
        }
        guard bound == 0 else {
            let error = Self.posixError("bind")
            Darwin.close(descriptor)
            throw error
        }
        guard Darwin.listen(descriptor, 1) == 0 else {
            let error = Self.posixError("listen")
            unlink(path)
            Darwin.close(descriptor)
            throw error
        }
        self.path = path
        listener = descriptor
    }

    deinit {
        Darwin.close(listener)
    }

    func serve(_ exchanges: [Exchange]) async throws {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(with: Result {
                    for exchange in exchanges { try self.serve(exchange) }
                })
            }
        }
    }

    private func serve(_ exchange: Exchange) throws {
        var event = pollfd(fd: listener, events: Int16(POLLIN), revents: 0)
        guard poll(&event, 1, 3_000) == 1 else { throw SocketServerError.acceptTimeout }
        let connected = Darwin.accept(listener, nil, nil)
        guard connected >= 0 else { throw Self.posixError("accept") }
        let handle = FileHandle(fileDescriptor: connected, closeOnDealloc: true)

        var timeout = timeval(tv_sec: 3, tv_usec: 0)
        var enabled: Int32 = 1
        guard setsockopt(connected, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size)) == 0,
              setsockopt(connected, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout<Int32>.size)) == 0 else {
            throw Self.posixError("setsockopt")
        }

        let version = try read(4, from: handle)
        XCTAssertEqual(version, Data([1, 0, 0, 0]))
        if case .unsupportedVersion = exchange.reply {
            try handle.write(contentsOf: Data([2, 0, 0, 0]))
            try expectDisconnect(handle)
            return
        }

        let handshake = Data([1, 0, 0, 0])
        if case .answer(_, _, _, true) = exchange.reply {
            try writeFragments(handshake, to: handle)
        } else {
            try handle.write(contentsOf: handshake)
        }

        let length = try read(4, from: handle).withUnsafeBytes {
            UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self))
        }
        let payload = try read(Int(length), from: handle)
        let request = try XCTUnwrap(JSONSerialization.jsonObject(with: payload) as? [String: Any])
        let environment = ProcessInfo.processInfo.environment
        XCTAssertEqual(request["args"] as? [String], exchange.arguments)
        XCTAssertEqual(request["stdin"] as? String, "")
        if let windowId = environment["AEROSPACE_WINDOW_ID"].flatMap({ UInt32($0) }) {
            XCTAssertEqual(request["windowId"] as? UInt32, windowId)
        } else {
            XCTAssertTrue(request["windowId"] is NSNull)
        }
        if let workspace = environment["AEROSPACE_WORKSPACE"] {
            XCTAssertEqual(request["workspace"] as? String, workspace)
        } else {
            XCTAssertTrue(request["workspace"] is NSNull)
        }

        switch exchange.reply {
        case .answer(let exitCode, let stdout, let stderr, let fragmented):
            let answer = try JSONSerialization.data(withJSONObject: [
                "exitCode": exitCode, "stdout": stdout, "stderr": stderr, "serverVersionAndHash": "test"
            ])
            let frame = encode(UInt32(answer.count)) + answer
            if fragmented {
                try writeFragments(frame, to: handle)
            } else {
                try handle.write(contentsOf: frame)
            }
        case .invalidJSON:
            try handle.write(contentsOf: encode(1) + Data([0x7B]))
        case .oversized:
            try handle.write(contentsOf: encode(16 * 1024 * 1024 + 1))
        case .truncated:
            try handle.write(contentsOf: encode(10) + Data([0x7B]))
            return
        case .stall, .unsupportedVersion:
            break
        }
        try expectDisconnect(handle)
    }

    private func expectDisconnect(_ handle: FileHandle) throws {
        let next = try handle.read(upToCount: 1)
        XCTAssertTrue(next?.isEmpty ?? true, "Expected the client to close the connection")
    }

    private func read(_ count: Int, from handle: FileHandle) throws -> Data {
        var data = Data()
        while data.count < count {
            guard let part = try handle.read(upToCount: count - data.count), !part.isEmpty else {
                throw SocketServerError.unexpectedEOF
            }
            data.append(part)
        }
        return data
    }

    private func writeFragments(_ data: Data, to handle: FileHandle) throws {
        for start in stride(from: 0, to: data.count, by: 3) {
            try handle.write(contentsOf: data[start..<min(start + 3, data.count)])
            usleep(1_000)
        }
    }

    private func encode(_ value: UInt32) -> Data {
        withUnsafeBytes(of: value.littleEndian) { Data($0) }
    }

    private static func posixError(_ operation: String) -> NSError {
        NSError(domain: NSPOSIXErrorDomain, code: Int(errno), userInfo: ["operation": operation])
    }

    private enum SocketServerError: Error {
        case acceptTimeout
        case unexpectedEOF
    }
}
