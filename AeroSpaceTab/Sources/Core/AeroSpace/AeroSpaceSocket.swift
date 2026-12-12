import Darwin
import Foundation

/// Sends one command over a new Unix stream socket.
struct AeroSpaceSocket: Sendable {
    private static let protocolVersion: UInt32 = 1
    private static let maximumReplySize: UInt32 = 16 * 1024 * 1024
    private static let queue = DispatchQueue(label: "AeroSpaceTab.socket", attributes: .concurrent)

    let path: String
    let timeout: Duration

    func run(_ arguments: [String]) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            Self.queue.async {
                continuation.resume(with: Result { try exchange(arguments) })
            }
        }
    }

    private func exchange(_ arguments: [String]) throws -> String {
        let deadline = ContinuousClock.now + timeout
        let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw posixError("create socket", errno) }
        defer { Darwin.close(descriptor) }

        let connection = Connection(descriptor: descriptor, deadline: deadline)
        try connection.connect(to: path)
        let version: UInt32
        do {
            try connection.write(Self.encodedInteger(Self.protocolVersion))
            version = try connection.readInteger("read the protocol version")
        } catch {
            Logger.error(
                "AeroSpace socket handshake failed. Check that AeroSpace 0.21.0-Beta or later is running.",
                category: .aerospace
            )
            throw error
        }
        guard version == Self.protocolVersion else {
            throw AeroSpaceClientError.unsupportedProtocol(version)
        }

        let environment = ProcessInfo.processInfo.environment
        let request = Request(
            args: arguments,
            windowId: environment["AEROSPACE_WINDOW_ID"].flatMap { UInt32($0) },
            workspace: environment["AEROSPACE_WORKSPACE"]
        )
        let payload = try JSONEncoder().encode(request)
        guard let length = UInt32(exactly: payload.count) else {
            throw AeroSpaceClientError.transportError("Request is too large.")
        }
        try connection.write(Self.encodedInteger(length) + payload)

        let replySize = try connection.readInteger("read the reply length")
        guard replySize > 0, replySize <= Self.maximumReplySize else {
            throw AeroSpaceClientError.parseError("Invalid socket reply length: \(replySize) bytes.")
        }
        let reply = try connection.read(Int(replySize), operation: "read the reply")
        let answer: Answer
        do {
            answer = try JSONDecoder().decode(Answer.self, from: reply)
        } catch {
            throw AeroSpaceClientError.parseError("Invalid socket reply: \(error.localizedDescription)")
        }

        guard answer.exitCode == 0 else {
            if !answer.stderr.isEmpty { throw AeroSpaceClientError.commandFailed(answer.stderr) }
            if !answer.stdout.isEmpty { throw AeroSpaceClientError.commandFailed(answer.stdout) }
            throw AeroSpaceClientError.commandFailed("Exit code \(answer.exitCode).")
        }
        return answer.stdout
    }

    private static func encodedInteger(_ value: UInt32) -> Data {
        withUnsafeBytes(of: value.littleEndian) { Data($0) }
    }

    private struct Request: Encodable {
        let args: [String]
        let windowId: UInt32?
        let workspace: String?

        private enum CodingKeys: String, CodingKey {
            case args, stdin, windowId, workspace
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(args, forKey: .args)
            try container.encode("", forKey: .stdin)
            try container.encode(windowId, forKey: .windowId)
            try container.encode(workspace, forKey: .workspace)
        }
    }

    private struct Answer: Decodable {
        let exitCode: Int32
        let stdout: String
        let stderr: String
        let serverVersionAndHash: String
    }

    private struct Connection {
        let descriptor: Int32
        let deadline: ContinuousClock.Instant

        func connect(to path: String) throws {
            var address = sockaddr_un()
            let pathBytes = path.utf8CString
            guard pathBytes.count <= MemoryLayout.size(ofValue: address.sun_path),
                  !path.utf8.contains(0) else {
                throw AeroSpaceClientError.transportError("Invalid Unix socket path: \(path)")
            }
            let addressSize = socklen_t(MemoryLayout<sockaddr_un>.size)
            address.sun_len = UInt8(addressSize)
            address.sun_family = sa_family_t(AF_UNIX)
            withUnsafeMutableBytes(of: &address.sun_path) {
                $0.copyBytes(from: pathBytes.map(UInt8.init(bitPattern:)))
            }

            guard fcntl(descriptor, F_SETFL, O_NONBLOCK) == 0 else {
                throw posixError("set nonblocking mode", errno)
            }
            var enabled: Int32 = 1
            let optionSize = socklen_t(MemoryLayout<Int32>.size)
            guard setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &enabled, optionSize) == 0 else {
                throw posixError("set SO_NOSIGPIPE", errno)
            }

            let result = withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.connect(descriptor, $0, addressSize)
                }
            }
            guard result != 0 else { return }
            let code = errno
            guard code == EINPROGRESS || code == EINTR else { throw connectionError(code) }

            try wait(for: POLLOUT, operation: "connect")
            var socketError: Int32 = 0
            var size = optionSize
            guard getsockopt(descriptor, SOL_SOCKET, SO_ERROR, &socketError, &size) == 0 else {
                throw posixError("check socket connection", errno)
            }
            guard socketError == 0 else { throw connectionError(socketError) }
        }

        func write(_ data: Data) throws {
            try data.withUnsafeBytes { bytes in
                guard let start = bytes.baseAddress else { return }
                var written = 0
                while written < bytes.count {
                    try wait(for: POLLOUT, operation: "write to socket")
                    let count = Darwin.send(descriptor, start + written, bytes.count - written, 0)
                    if count > 0 {
                        written += count
                    } else {
                        let code = errno
                        if count < 0, code == EINTR || code == EAGAIN || code == EWOULDBLOCK { continue }
                        throw posixError("write to socket", count == 0 ? EPIPE : code)
                    }
                }
            }
        }

        func readInteger(_ operation: String) throws -> UInt32 {
            try read(4, operation: operation).withUnsafeBytes {
                UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self))
            }
        }

        func read(_ length: Int, operation: String) throws -> Data {
            var data = Data(count: length)
            try data.withUnsafeMutableBytes { bytes in
                guard let start = bytes.baseAddress else { return }
                var received = 0
                while received < length {
                    try wait(for: POLLIN, operation: operation)
                    let count = Darwin.recv(descriptor, start + received, length - received, 0)
                    guard count != 0 else {
                        throw AeroSpaceClientError.transportError("AeroSpace closed the connection while trying to \(operation).")
                    }
                    if count < 0 {
                        let code = errno
                        if code == EINTR || code == EAGAIN || code == EWOULDBLOCK { continue }
                        throw posixError(operation, code)
                    }
                    received += count
                }
            }
            return data
        }

        private func wait(for events: Int32, operation: String) throws {
            var event = pollfd(fd: descriptor, events: Int16(events), revents: 0)
            while true {
                let remaining = deadline - ContinuousClock.now
                guard remaining > .zero else { throw AeroSpaceClientError.timedOut }

                // Round up so poll does not expire before the deadline.
                let components = remaining.components
                let attosecondsPerMillisecond: Int64 = 1_000_000_000_000_000
                let milliseconds = components.seconds * 1_000 +
                    (components.attoseconds + attosecondsPerMillisecond - 1) / attosecondsPerMillisecond
                let result = poll(&event, 1, Int32(clamping: milliseconds))
                if result > 0 { return }
                if result < 0 {
                    let code = errno
                    guard code == EINTR else { throw posixError(operation, code) }
                }
            }
        }

        private func connectionError(_ code: Int32) -> AeroSpaceClientError {
            if code == ENOENT || code == ECONNREFUSED { return .socketUnavailable }
            return posixError("connect to AeroSpace", code)
        }
    }
}

private func posixError(_ operation: String, _ code: Int32) -> AeroSpaceClientError {
    let message = NSError(domain: NSPOSIXErrorDomain, code: Int(code)).localizedDescription
    return .transportError("Could not \(operation): \(message)")
}
