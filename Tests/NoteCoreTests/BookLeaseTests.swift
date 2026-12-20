import Foundation
import NoteCore
import Testing

struct BookLeaseTests {
    private func withDirectory(_ check: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        try check(directory)
    }

    @Test func competingLeaseFailsUntilHolderIsReleased() throws {
        try withDirectory { directory in
            let url = directory.appendingPathComponent("book.json")
            withExtendedLifetime(try BookLease(for: url)) { () -> Void in
                #expect(throws: BookLease.Failure.alreadyOpen) { try BookLease(for: url) }
            }
            _ = try BookLease(for: url)
        }
    }

    @Test func atomicReplacementPreservesExclusion() throws {
        try withDirectory { directory in
            let url = directory.appendingPathComponent("book.json")
            let original = Data("original".utf8)
            let replacement = Data("replacement".utf8)
            try original.write(to: url)
            try withExtendedLifetime(try BookLease(for: url)) {
                #expect(try Data(contentsOf: url) == original)
                try replacement.write(to: url, options: .atomic)
                #expect(throws: BookLease.Failure.alreadyOpen) { try BookLease(for: url) }
            }
            #expect(try Data(contentsOf: url) == replacement)
        }
    }

    @Test func differentBooksCanBeLeasedTogether() throws {
        try withDirectory { directory in
            let first = directory.appendingPathComponent("first.json")
            let second = directory.appendingPathComponent("second.json")
            let leases = try (BookLease(for: first), BookLease(for: second))
            withExtendedLifetime(leases) {
                #expect(throws: BookLease.Failure.alreadyOpen) { try BookLease(for: first) }
                #expect(throws: BookLease.Failure.alreadyOpen) { try BookLease(for: second) }
            }
        }
    }

    @Test func createsPrivateParentAndPersistentSidecarWithoutCreatingBook() throws {
        try withDirectory { directory in
            let parent = directory.appendingPathComponent("private")
            let url = parent.appendingPathComponent("book.json")
            _ = try BookLease(for: url)
            let manager = FileManager.default
            let parentAttributes = try manager.attributesOfItem(atPath: parent.path)
            let lockAttributes = try manager.attributesOfItem(atPath: url.appendingPathExtension("lock").path)
            #expect(parentAttributes[.posixPermissions] as? Int == 0o700)
            #expect(lockAttributes[.posixPermissions] as? Int == 0o600)
            #expect(!manager.fileExists(atPath: url.path))
        }
    }

    @Test func sidecarSymlinkPropagatesIOError() throws {
        try withDirectory { directory in
            let url = directory.appendingPathComponent("book.json")
            let original = Data("keep".utf8)
            try original.write(to: url)
            try FileManager.default.createSymbolicLink(
                at: url.appendingPathExtension("lock"), withDestinationURL: url)
            #expect(throws: NSError(domain: NSPOSIXErrorDomain, code: Int(ELOOP))) {
                try BookLease(for: url)
            }
            #expect(try Data(contentsOf: url) == original)
        }
    }
}
