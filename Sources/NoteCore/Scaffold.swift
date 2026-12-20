import Foundation

/// Read only owner-scoped identity fields from canonical manifests.
/// A stale global catalog or another owner's worktree must not change the results.
public struct Scaffold {
    public let root: URL
    public let owner: String
    public init(root: URL, owner: String) {
        self.root = root.standardizedFileURL.resolvingSymlinksInPath()
        self.owner = owner
    }

    public struct Match: Codable {
        public let id, title, source, status: String
        public let repositories: [String]
    }

    public func find(_ query: String) throws -> [Match] {
        guard Effort.validOwner(owner) else { throw EffortError.owner }
        let fm = FileManager.default
        func checked(_ url: URL) -> Bool {
            let path = url.standardizedFileURL
            return path.path.hasPrefix(root.path + "/") && path.resolvingSymlinksInPath().path == path.path
        }
        func data(_ file: URL) -> [String: Any]? {
            guard checked(file),
                let resource = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                resource.isRegularFile == true, let size = resource.fileSize, size <= 1_048_576,
                let bytes = try? Data(contentsOf: file), bytes.count <= 1_048_576
            else { return nil }
            return try? JSONSerialization.jsonObject(with: bytes) as? [String: Any]
        }
        var matches: [String: Match] = [:]
        func visit(_ directory: URL, file: String, source: String, prefix: String) {
            guard checked(directory),
                let folders = try? fm.contentsOfDirectory(
                    at: directory,
                    includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
            else { return }
            for folder in folders {
                guard let row = data(folder.appendingPathComponent(file)),
                    let id = row["id"] as? String, id == prefix + "/" + folder.lastPathComponent, Effort.validID(id),
                    source != "initiative" || row["repository"] as? String == prefix,
                    row["owner"] as? String == owner, let title = row["title"] as? String
                else { continue }
                let repos =
                    (row["repositories"] as? [[String: Any]] ?? []).compactMap { $0["workspace_path"] as? String }
                    + [row["repository"] as? String].compactMap { $0 }
                let local = repos.filter { $0.hasPrefix(owner + "/") && Effort.validID($0) }
                let status = row["status"] as? String ?? row["lifecycle"] as? String ?? "unknown"
                guard
                    query.isEmpty
                        || ([title, id] + local).contains(where: { $0.localizedCaseInsensitiveContains(query) })
                else { continue }
                matches[id] = Match(
                    id: id, title: String(title.prefix(160)), source: source,
                    status: String(status.prefix(32)), repositories: Array(local.prefix(12)))
            }
        }
        visit(root.appending(path: owner + "/_efforts"), file: "effort.json", source: "effort", prefix: owner)
        let roots = data(root.appending(path: "_standards/roots.json"))?["spec_roots"] as? [String] ?? []
        for path in roots where path.hasPrefix(owner + "/") && path.hasSuffix("/docs/product") && Effort.validID(path)
        {
            visit(
                root.appending(path: path + "/initiatives"), file: "spec.json", source: "initiative",
                prefix: String(path.dropLast("/docs/product".count)))
        }
        return matches.values.sorted { $0.id < $1.id }
    }
}
