// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Attention", platforms: [.macOS(.v26)],
    targets: [
        .target(name: "NoteCore"),
        .executableTarget(name: "Attention", dependencies: ["NoteCore"]),
        .executableTarget(name: "attention-mcp", dependencies: ["NoteCore"]),
        .testTarget(name: "AttentionTests", dependencies: ["Attention", "NoteCore"]),
        .testTarget(name: "NoteCoreTests", dependencies: ["NoteCore"]),
    ]
)
