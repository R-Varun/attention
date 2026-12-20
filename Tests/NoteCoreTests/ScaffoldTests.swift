import Foundation
import NoteCore
import Testing

@Test func scaffoldLimitsLookupToOwnerManifests() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    func write(_ path: String, _ json: String) throws {
        let file = root.appending(path: path)
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(json.utf8).write(to: file)
    }
    try write(
        "_standards/roots.json",
        #"{"spec_roots":["personal/app/docs/product","other/app/docs/product","personal/../other/app/docs/product"]}"#
    )
    try write(
        "personal/app/docs/product/initiatives/demo/spec.json",
        #"{"id":"personal/app/demo","owner":"personal","repository":"personal/app","title":"Try the app","lifecycle":"draft"}"#
    )
    try write(
        "personal/_efforts/read/effort.json",
        #"{"id":"personal/read","owner":"personal","repositories":[{"workspace_path":"personal/app"},{"workspace_path":"other/private"}],"title":"App research","status":"active"}"#
    )
    try write(
        "other/app/docs/product/initiatives/fake/spec.json",
        #"{"id":"personal/leak","owner":"personal","title":"App data"}"#)
    try fm.createSymbolicLink(
        at: root.appending(path: "personal/app/docs/product/initiatives/alias"),
        withDestinationURL: root.appending(path: "other/app/docs/product/initiatives/fake"))
    let scaffold = Scaffold(root: root, owner: "personal")
    let results = try scaffold.find("app")
    #expect(results.map(\.id) == ["personal/app/demo", "personal/read"])
    #expect(results.last?.repositories == ["personal/app"])
    #expect(try scaffold.find("research").count == 1)
    #expect(throws: EffortError.owner) { try Scaffold(root: root, owner: "../other").find("") }
}
