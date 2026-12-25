// Notch Apple additions, 25 December 2026. GPL-3.0.
import Darwin
import Foundation

/// Opens the socket that scripts/agent-hook writes to. The app is sandboxed and cannot create a socket
/// outside its own container, so the helper creates it and hands over the open listener.
enum AgentSocket {
    static func open(in folder: URL = .applicationSupportDirectory.appending(path: "Notch Apple")) -> FileHandle? {
        let path = folder.appending(path: "agents.sock").path(percentEncoded: false)
        // The folder is private before the socket exists, so no other user can ever reach it.
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var info = stat()
        guard lstat(folder.path(percentEncoded: false), &info) == 0, info.st_mode & S_IFMT == S_IFDIR,
              info.st_uid == getuid(), chmod(folder.path(percentEncoded: false), 0o700) == 0 else { return nil }
        // Replace a socket left by an earlier run, and nothing else.
        if lstat(path, &info) == 0 {
            guard info.st_mode & S_IFMT == S_IFSOCK, unlink(path) == 0 else { return nil }
        }

        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }

        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bound == 0, chmod(path, 0o600) == 0, listen(descriptor, 64) == 0,
              fcntl(descriptor, F_SETFL, O_NONBLOCK) == 0 else { return nil }
        return handle
    }
}
