import Foundation
import Testing
@testable import ChessCore

@Suite final class FileTests {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("novrin-chess-test-\(UUID().uuidString)")
    deinit { try? FileManager.default.removeItem(at: folder) }
    private func names() -> Set<String> { Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []) }
    private func write(_ s: String, _ name: String) { try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true); try! Data(s.utf8).write(to: folder.appendingPathComponent(name)) }
    private func text(_ name: String) -> String? { try? String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8) }

    @Test func gamesAreKept() throws {
        let s = GameStore(folder: folder)
        #expect(try s.list() == [])
        var g = Game(clock: ClockRule(5, 0))
        g.play(Move("e2e4")!); g.play(Move("e7e5")!); g.takeBack()
        try s.save(g)
        #expect(try s.list() == [g.id] && s.load(g.id).game == g)
        var info = stat()
        #expect(lstat(s.file(g.id).path, &info) == 0 && info.st_mode & 0o077 == 0)
        #expect(names() == ["\(g.id).json"])
        // A copy made in Finder is a game of its own
        try FileManager.default.copyItem(at: s.file(g.id), to: s.file("copy"))
        #expect(s.load("copy").game?.id == "copy")
        try FileManager.default.copyItem(at: s.file(g.id), to: folder.appendingPathComponent("a copy.json"))
        #expect(try Set(s.list()) == [g.id, "copy"])
    }
    @Test func damagedGamesAreKeptAside() throws {
        let s = GameStore(folder: folder)
        for bad in ["nonsense", "", "{\"version\":1}", "{\"version\":1,\"game\":{\"id\":\"a\",\"moves\":\"e2e5\"}}", "{\"version\":0,\"game\":{}}"] {
            write(bad, "a.json")
            guard case .damaged(let kept) = s.load("a").trouble else { Issue.record("\(bad) was taken"); continue }
            #expect(text(kept) == bad && text("a.json") == nil)
        }
        #expect(names().count == 5)
        #expect(try s.list() == [])
    }
    @Test func newerGamesAreNotTouched() throws {
        let s = GameStore(folder: folder), new = "{\"version\":2,\"game\":{\"id\":\"b\"}}"
        write(new, "b.json")
        #expect(s.load("b").trouble == .newer)
        var g = Game(id: "b")
        g.play(Move("e2e4")!)
        #expect(throws: (any Error).self) { try s.save(g) }
        #expect(text("b.json") == new && names() == ["b.json"])
    }
    @Test func aFailedSaveLeavesTheOldFile() throws {
        let s = GameStore(folder: folder)
        var g = Game()
        g.play(Move("e2e4")!)
        try s.save(g)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }
        let old = g
        g.play(Move("e7e5")!)
        #expect(throws: (any Error).self) { try s.save(g) }
        #expect(s.load(g.id).game == old)
    }
    @Test func shelves() throws {
        func shelf() -> Shelf<Record> { Shelf(folder: folder, name: "progress") }
        var p = Record()
        p.solved = [1, 2]
        let a = shelf()
        #expect(a.load().value == nil)
        try a.save(p)
        #expect(shelf().load().value == p)
        // Damaged: kept, and a new one begins
        write("{", "progress.json")
        let b = shelf()
        #expect(b.load().troubles == [.damaged("progress damaged 1.json")] && text("progress damaged 1.json") == "{")
        // Newer: not touched, a neighbour is used, and later both are put together
        let newer = "{\"version\":9,\"content\":{}}"
        write(newer, "progress.json")
        let c = shelf()
        #expect(c.load().troubles == [.newer])
        try c.save(p)
        #expect(text("progress.json") == newer && names().contains("progress v1.json"))
        var q = Record()
        q.solved = [3]
        try JSONEncoder().encode(Written(content: q)).write(to: folder.appendingPathComponent("progress.json"))
        let d = shelf(), r = d.load(join: Record.joined)
        #expect(r.value?.solved == [1, 2, 3] && r.troubles == [.two])
        try d.save(r.value!)
        let e = shelf()
        #expect(e.load(join: Record.joined).value?.solved == [1, 2, 3] && !names().contains("progress v1.json"))
    }
    @Test func settingsForgiveWrongValues() throws {
        let s = try JSONDecoder().decode(Settings.self, from: Data(#"{"style":"gold","level":99,"volume":7,"clock":{"base":-4,"plus":0},"warns":true}"#.utf8))
        #expect(s.style == .carved && s.level == 8 && s.volume == 1 && s.clock == nil && s.warns)
    }
    @Test func soundsAreQuietAndEnd() {
        for s in Sound.allCases { let w = s.wave; #expect(!w.isEmpty && w.allSatisfy { abs($0) < 0.95 } && abs(w.last!) < 0.01, "\(s)") }
    }
    @Test func oneAppOnly() {
        let a = Lock(folder: folder)
        #expect(a != nil && Lock(folder: folder) == nil)
        withExtendedLifetime(a) {}
    }
}
private struct Written<V: Encodable>: Encodable { var version = 1; let content: V }
