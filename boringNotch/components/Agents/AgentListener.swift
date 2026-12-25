// Notch Apple additions, 25 December 2026. GPL-3.0.
import Darwin
import Foundation

/// Reads one short line from each connection. It never writes back, so a hook has nothing to wait for.
final class AgentListener {
    private let handle: FileHandle
    private let source: DispatchSourceRead
    private static let queue = DispatchQueue(label: "notch-apple.agents", qos: .utility)

    init(handle: FileHandle, onEvent: @escaping @Sendable (AgentEvent) -> Void) {
        self.handle = handle
        let listener = handle.fileDescriptor
        source = DispatchSource.makeReadSource(fileDescriptor: listener, queue: Self.queue)
        source.setEventHandler {
            while true {
                let connection = accept(listener, nil, nil)
                guard connection >= 0 else { return }
                if let event = Self.read(connection) { onEvent(event) }
                close(connection)
            }
        }
        // Holds the handle until the source has finished with the descriptor.
        source.setCancelHandler { try? handle.close() }
        source.resume()
    }

    deinit { source.cancel() }

    private static func read(_ connection: Int32) -> AgentEvent? {
        var user = uid_t(), group = gid_t()
        guard getpeereid(connection, &user, &group) == 0, user == getuid() else { return nil }
        // An accepted socket inherits O_NONBLOCK. Block instead, briefly, so a stuck sender cannot hold the queue.
        _ = fcntl(connection, F_SETFL, 0)
        var timeout = timeval(tv_sec: 0, tv_usec: 250_000)
        setsockopt(connection, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        var line = Data()
        var buffer = [UInt8](repeating: 0, count: 1_024)
        while line.count <= AgentEvent.maximumLength {
            let count = Darwin.read(connection, &buffer, buffer.count)
            guard count > 0 else { break }
            line.append(contentsOf: buffer[..<count])
            if let end = line.firstIndex(of: 0x0A) { return AgentEvent(line: line[..<end]) }
        }
        return AgentEvent(line: line)
    }
}
