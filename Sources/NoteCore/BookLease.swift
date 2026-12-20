import Darwin
import Foundation

/// Retain before loading the book and for as long as the process can write it.
public final class BookLease {
    public enum Failure: Error {
        case alreadyOpen
    }

    private let descriptor: Int32

    public init(for fileURL: URL) throws {
        guard fileURL.isFileURL else { throw CocoaError(.fileWriteUnsupportedScheme) }
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])

        // Atomic saves replace the book's inode. Keep all writers locking the same sidecar inode.
        let sidecar = fileURL.appendingPathExtension("lock")
        let descriptor = try sidecar.withUnsafeFileSystemRepresentation { path in
            guard let path else { throw CocoaError(.fileWriteInvalidFileName) }
            let fd = Darwin.open(path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
            guard fd >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
            return fd
        }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            let code = errno
            Darwin.close(descriptor)
            if code == EWOULDBLOCK { throw Failure.alreadyOpen }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(code))
        }
        self.descriptor = descriptor
    }

    deinit {
        Darwin.close(descriptor)
    }
}
