import Foundation

/// A per-launch address in the app’s private data folder. Only the running
/// app can read or change its book. No daemon, network listener or second writer.
public enum CardConnection {
    static let address = URL.applicationSupportDirectory.appending(path: "Attention/mcp-port")
    static func name(_ token: UUID) -> CFString { "io.github.r-varun.attention.\(token.uuidString)" as CFString }

    public static func send(_ request: CardRequest, sample: UUID? = nil) throws -> Data {
        let token = sample ?? (try? String(contentsOf: address, encoding: .utf8)).flatMap(UUID.init(uuidString:))
        guard let token, let port = CFMessagePortCreateRemote(nil, name(token)) else { throw EffortError.unavailable }
        let data = try JSONEncoder().encode(request)
        guard data.count <= 262144 else { throw EffortError.invalid }
        var result: Unmanaged<CFData>?
        let status = CFMessagePortSendRequest(
            port, 1, data as CFData, 1, 4, CFRunLoopMode.defaultMode.rawValue, &result)
        guard status == kCFMessagePortSuccess, let result else { throw EffortError.failed }
        return result.takeRetainedValue() as Data
    }
}

@MainActor public final class CardHost {
    private var port: CFMessagePort?
    private let token: UUID
    private let sample: Bool
    private let handle: (CardRequest) throws -> CardResult

    public init(sample: UUID? = nil, handle: @escaping (CardRequest) throws -> CardResult) throws {
        self.handle = handle
        self.token = sample ?? UUID()
        self.sample = sample != nil
        var context = CFMessagePortContext(
            version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil,
            copyDescription: nil)
        guard
            let port = CFMessagePortCreateLocal(
                nil, CardConnection.name(token),
                { _, _, input, context in
                    guard let input, let context else { return nil }
                    let host = Unmanaged<CardHost>.fromOpaque(context).takeUnretainedValue()
                    let data = input as Data
                    let reply = MainActor.assumeIsolated { host.respond(data) }
                    return Unmanaged.passRetained(reply as CFData)
                }, &context, nil)
        else { throw EffortError.unavailable }
        self.port = port
        CFMessagePortSetDispatchQueue(port, .main)
        if !self.sample {
            do {
                let url = CardConnection.address
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700])
                let staging = url.deletingLastPathComponent().appending(path: ".mcp-\(UUID())")
                guard
                    FileManager.default.createFile(
                        atPath: staging.path, contents: Data(token.uuidString.utf8),
                        attributes: [.posixPermissions: 0o600])
                else { throw EffortError.failed }
                defer { try? FileManager.default.removeItem(at: staging) }
                guard rename(staging.path, url.path) == 0 else { throw EffortError.failed }
            } catch {
                stop()
                throw error
            }
        }
    }

    private func respond(_ data: Data) -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        do {
            guard data.count <= 262144, let request = try? JSONDecoder().decode(CardRequest.self, from: data) else {
                throw EffortError.invalid
            }
            return try encoder.encode(handle(request))
        } catch {
            let message = (error as? EffortError ?? .failed).rawValue
            return (try? encoder.encode(["error": message])) ?? Data()
        }
    }

    public func stop() {
        if let port { CFMessagePortInvalidate(port) }
        port = nil
        if !sample, (try? String(contentsOf: CardConnection.address, encoding: .utf8)) == token.uuidString {
            try? FileManager.default.removeItem(at: CardConnection.address)
        }
    }
}
