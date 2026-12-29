@testable import ChessCore
import Foundation
@testable import NovrinChess
import Testing

@MainActor @Suite struct ModelTests {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("novrin-chess-tests-\(UUID().uuidString)")
    private func model(_ level: Int? = nil, clock: ClockRule? = nil, fen: String? = nil) -> AppModel {
        let m = AppModel(folder: folder, isReal: false)
        m.shortestThought = 0
        m.isWatched = true
        m.settings.warns = false
        m.settings.isAlone = level != nil
        m.settings.level = level ?? 1
        m.settings.side = .white
        m.settings.clock = clock
        m.start = fen.flatMap { try? ChessCore.Position(fen: $0) }
        m.begin()
        return m
    }
    private func play(_ m: AppModel, _ t: String) { for one in t.split(separator: " ") { m.type(String(one)); _ = m.enter() } }
    private func file(_ id: String) -> ChessCore.Game? { GameStore(folder: folder.appendingPathComponent("games")).load(id).game }
    private func wait(_ check: () -> Bool) async { for _ in 0..<600 where !check() { try? await Task.sleep(for: .milliseconds(10)) } }

    @Test func aRunningGameIsNeverLost() async throws {
        let m = model()
        play(m, "e4 e5 Nf3")
        let one = try #require(m.game)
        #expect(file(one.id)?.steps == one.steps)
        // Another game, one from a file, a review and other pages in between
        m.choose(); m.begin()
        play(m, "d4")
        let two = try #require(m.game)
        #expect(two.id != one.id && file(one.id)?.steps == one.steps)
        m.read(text: "1. c4 c5 *")
        await wait { !m.isImporting }
        m.page = .puzzles; m.page = .play
        #expect(m.game?.steps == two.steps)
        m.open(one.id)
        #expect(m.game?.steps == one.steps && file(two.id)?.steps == two.steps)
        #expect(AppModel(folder: folder, isReal: false).game?.steps == one.steps)
    }
    @Test func aNewGameWithoutAMoveKeepsTheLastOneOnTheBoardForNextTime() throws {
        let m = model()
        play(m, "e4")
        let one = try #require(m.game)
        m.choose(); m.begin()
        m.leave()
        #expect(m.game?.steps.isEmpty == true)
        #expect(AppModel(folder: folder, isReal: false).game?.id == one.id)
    }
    @Test func aFinishedGameStaysWhenAMoveIsTakenBack() throws {
        let m = model()
        play(m, "f3 e5 g4 Qh4#")
        let over = try #require(m.game)
        #expect(over.isOver)
        m.takeBack()
        play(m, "d5")
        #expect(m.game?.id != over.id && file(over.id)?.result == over.result && file(m.game!.id)?.steps.count == 4)
        #expect(m.lines.count == 2)
    }
    @Test func aGameThatCannotBeSavedIsToldAndTriedAgain() throws {
        let m = model()
        play(m, "e4")
        let games = folder.appendingPathComponent("games"), id = try #require(m.game?.id)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: games.path)
        play(m, "e5 Nf3")
        #expect(m.troubles.count == 1 && m.game?.steps.count == 3)
        #expect(m.saved(id)?.steps.count == 3)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: games.path)
        play(m, "Nc6")
        #expect(file(id)?.steps.count == 4)
    }
    @Test func theComputerPlaysOnlyItsOwnTurn() async throws {
        let m = model(1)
        play(m, "e4")
        #expect(m.isThinking && !m.canPlay)
        // Everything that could disturb it
        play(m, "d5"); m.press(52); m.press(36)
        #expect(m.game?.steps.count == 1)
        m.takeBack()
        #expect(m.game?.steps.isEmpty == true && !m.isThinking)
        try? await Task.sleep(for: .milliseconds(300))
        #expect(m.game?.steps.isEmpty == true)
        play(m, "d4")
        await wait { m.game?.steps.count == 2 }
        #expect(m.game?.steps.count == 2 && !m.isThinking)
        m.pause()
        #expect(m.isPaused && !m.canPlay)
        m.pause()
        play(m, "c4")
        m.page = .settings
        #expect(!m.isThinking)
        m.page = .play
        await wait { m.game?.steps.count == 4 }
        #expect(m.game?.steps.count == 4)
    }
    @Test func aQuestionStopsTheComputerAndNothingIsLost() async throws {
        let m = model(2)
        play(m, "e4")
        m.ask(.resign)
        #expect(!m.isThinking && m.question == .resign)
        m.answer(false)
        await wait { m.game?.steps.count == 2 }
        #expect(m.game?.steps.count == 2)
        m.ask(.resign); m.answer(true)
        #expect(m.game?.result?.outcome.winner == .black && file(m.game!.id)?.isOver == true)
        // A decided game takes nothing more
        play(m, "d4"); m.ask(.resign)
        #expect(m.question == nil && m.game?.steps.count == 2)
    }
    @Test func theClockRunsOutForTheRightSide() async throws {
        let m = model(clock: ClockRule(1, 0))
        play(m, "e4 e5")
        #expect(m.isTicking)
        m.isWatched = false
        #expect(!m.isTicking)
        let left = m.clocks
        try? await Task.sleep(for: .milliseconds(1_200))
        m.isWatched = true
        #expect(m.clocks == left)
        // The rest of the minute, put in by hand
        m.passTime(61)
        #expect(m.clocks[.white] == "0:00.0" && m.clocks[.black] == "1:00")
        #expect(m.game?.result?.outcome.winner == .black && !m.isTicking && file(m.game!.id)?.isOver == true)
    }
    @Test func aHintThatIsNotWaitedForCanBeAskedAgain() async throws {
        let m = model()
        m.askHint()
        play(m, "e4")
        #expect(!m.isHinting)
        m.askHint()
        #expect(m.isHinting)
        m.page = .puzzles
        #expect(!m.isHinting)
    }
    @Test func aWinCountsOnce() throws {
        let m = model()
        play(m, "e4 e5 Bc4 Nc6 Qh5 Nf6 Qxf7#")
        m.takeBack()
        #expect(!m.canBringBack && m.lines.count { $0.isOver } == 1)
    }
    @Test func pauseStaysWhenNoNewGameIsStarted() {
        let m = model(clock: ClockRule(5, 0))
        play(m, "e4 e5")
        m.pause()
        m.choose()
        m.isChoosing = false
        #expect(m.isPaused && !m.isTicking)
        m.choose(); m.begin()
        #expect(!m.isPaused)
    }
    @Test func halfAReviewIsKept() async throws {
        let m = model()
        play(m, "e4 e5 Bc4 Nc6 Qh5 Nf6 Qxf7#")
        let g = try #require(m.game)
        m.look(at: g)
        m.review?.start()
        await wait { (m.review?.game.review?.scores.count ?? 0) > 0 }
        m.leave()
        #expect((file(g.id)?.review?.scores.count ?? 0) > 0)
    }
    @Test func manyGamesAreWrittenTogether() async throws {
        let m = model()
        play(m, "e4 e5")
        m.read(text: Demo.opera)
        await wait { !m.isImporting }
        let url = folder.appendingPathComponent("out.pgn"), ids = m.lines.map(\.id)
        await m.write(ids + ["missing"], to: url)
        #expect(PGN.read(try Data(contentsOf: url)).games.count == 2 && m.troubles.count == 1 && m.notice?.text.hasPrefix("2 games") == true)
    }
    @Test func playAgainKeepsPlayersAndClock() {
        let m = model(clock: ClockRule(5, 3))
        play(m, "f3 e5 g4 Qh4#")
        m.settings.isAlone = true
        m.settings.clock = nil
        m.again()
        #expect(m.game?.personSide == nil && m.game?.clock == ClockRule(5, 3) && m.game?.steps.isEmpty == true)
    }
    @Test func lessonsTellADeadEndAndKeepAStep() async throws {
        let m = model(), l = m.lessons!
        m.page = .lessons
        l.open(try #require(Lesson.all.first { $0.id == "pawn" }), at: 1)
        l.press(Squares.named("d2")!); l.press(Squares.named("d3")!)
        #expect(l.stuck && l.word != nil && !l.isDone)
        l.again()
        for (a, b) in [("d2", "e3"), ("e3", "d4"), ("d4", "c5")] { l.press(Squares.named(a)!); l.press(Squares.named(b)!) }
        #expect(l.isDone)
        l.open(try #require(Lesson.all.first { $0.id == "king" }), at: 1)
        for (a, b) in [("e2", "e3"), ("e3", "e4"), ("e4", "e5")] { l.press(Squares.named(a)!); l.press(Squares.named(b)!) }
        #expect(l.isDone)
        // An ending goes on after a look at another page
        let (lesson, n) = try #require(Lesson.all.lazy.compactMap { l in l.steps.firstIndex { $0.goal == .win }.map { (l, $0) } }.first)
        l.open(lesson, at: n)
        let own = try #require(l.position?.legalMoves.first { l.position?.after($0)?.hasLegalMove == true })
        l.press(own.from); l.press(own.to)
        let after = try #require(l.position)
        m.page = .settings
        m.page = .lessons
        await wait { l.position != after }
        #expect(l.position?.turn == .white && l.position?.number == after.number + 1)
    }
    @Test func deletingTheGameOnTheBoardLeavesNoGhost() async throws {
        let m = model(1)
        play(m, "e4")
        let id = try #require(m.game?.id)
        m.page = .games
        m.ask(.delete([id])); m.answer(true)
        #expect(m.game == nil && m.lines.isEmpty && file(id) == nil)
        m.leave(); m.page = .play
        try? await Task.sleep(for: .milliseconds(200))
        #expect(m.game == nil && file(id) == nil)
    }
    @Test func aWarningHoldsTheMoveBack() async throws {
        let m = model()
        play(m, "e4 e5 Nf3 Nc6")
        m.settings.warns = true
        play(m, "Nxe5")
        #expect(m.checking != nil && !m.canPlay)
        play(m, "d4")
        await wait { m.warning != nil }
        #expect(m.warning?.move == Move("f3e5") && m.game?.steps.count == 4)
        m.answerWarning(playsIt: true)
        #expect(m.game?.steps.count == 5)
        // Going away while it is looked at plays nothing by itself
        play(m, "a6")
        m.page = .puzzles
        #expect(m.checking == nil)
        try? await Task.sleep(for: .milliseconds(200))
        #expect(m.game?.steps.count == 5)
    }
    @Test func aHintIsPossibleAndCounted() async throws {
        let m = model()
        m.askHint()
        await wait { m.hint != nil }
        #expect(m.hint.map { m.game!.position.isLegal($0) } == true && m.game?.hints == 1)
        play(m, "e4")
        #expect(m.hint == nil)
    }
    @Test func theEditorOnlyGivesWhatCanBePlayed() throws {
        let m = model()
        m.choose(); m.edit()
        let e = try #require(m.editor)
        e.clear()
        #expect(e.refusal != nil && e.castling.isEmpty)
        e.brush = .piece(Piece(.white, .rook)); e.press(0, isDropped: false); e.press(7, isDropped: false)
        #expect(e.refusal == nil && e.pieces.count == 4)
        e.castling = ["K", "Q", "k"]
        #expect(e.position.canCastle(.white, short: true) && !e.position.canCastle(.black, short: true))
        e.undo(); e.undo()
        #expect(e.pieces.count == 2)
        e.take("nonsense")
        #expect(e.refusal != nil && e.pieces.count == 2)
        e.take("8/8/8/8/8/8/4k3/4K2R w K - 0 1")
        #expect(e.refusal != nil)
    }
    @Test func moreThanOneModelSettingsAndProgressComeBack() throws {
        let m = model()
        m.settings.style = .simple
        m.solved(Puzzle.all[0], isClean: true)
        let n = AppModel(folder: folder, isReal: false)
        #expect(n.settings == m.settings && n.record.clean == [Puzzle.all[0].id] && n.troubles.isEmpty)
    }
    @Test func thousandsOfPastedGamesStayQuick() async throws {
        let m = model(), one = Demo.opera + "\n\n"
        let t = Date()
        m.read(text: String(repeating: one, count: 1_000))
        for _ in 0..<3_000 where m.isImporting { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(m.lines.count { $0.isImported } == 1_000 && Date().timeIntervalSince(t) < 30)
    }
}
