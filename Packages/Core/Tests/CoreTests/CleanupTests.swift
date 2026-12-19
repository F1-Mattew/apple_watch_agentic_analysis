import Foundation
import Testing
@testable import Core

@Test func rawDataIsRemovedOnlyOnceConfirmed() throws {
    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: dir) }
    // As left by an interrupted cleanup: some streams are already gone.
    let heading = dir.appendingPathComponent("heading")
    try fm.createDirectory(at: heading, withIntermediateDirectories: true)
    try Data([1]).write(to: heading.appendingPathComponent("0000.bin"))
    try Data("{}".utf8).write(to: dir.appendingPathComponent(SessionFiles.manifestName))

    SessionFiles.removeRawData(in: dir)
    #expect(SessionFiles.list(in: dir) == ["heading/0000.bin", "manifest.json"])

    try Data().write(to: dir.appendingPathComponent(SessionFiles.transferredMarker))
    SessionFiles.removeRawData(in: dir)
    #expect(SessionFiles.list(in: dir) == ["manifest.json"])
}
