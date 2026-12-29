import Foundation
import PlainChess
import Testing
@testable import ChessCore

@Suite struct EngineTests {
    /// Positions with a forced mate, checked by trying everything; the engine must see them.
    @Test(arguments: [("6k1/5ppp/8/8/8/8/5PPP/3Q2K1 w - - 0 1", 1), ("7k/R7/8/8/8/8/8/1R4K1 w - - 0 1", 1), ("r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 4 4", 1),
                       ("kbK5/pp6/1P6/8/8/8/8/R7 w - - 0 1", 2), ("k7/2K5/8/8/8/8/8/7R b - - 0 1", -1), ("7k/8/5K2/8/8/8/8/6Q1 w - - 0 1", 1), ("8/8/8/8/1p6/kp6/8/K2R4 w - - 0 1", nil)] as [(String, Int?)])
    func knownMates(_ fen: String, _ mate: Int?) throws {
        let p = try Position(fen: fen), f = Engine(megabytes: 4).search(p, limit: Limit(nodes: 400_000))
        if let mate {
            #expect(f.mate == mate)
            let plain = PlainChess(fen)
            if mate > 0 {
                #expect(p.mates(in: mate).contains(f.move!) && Set(p.mates(in: mate).map(\.text)) == Set(plain.mates(in: mate).map(\.text)))
                if mate > 1 { #expect(p.mates(in: mate - 1).isEmpty) }
            } else { #expect(p.isLost(in: -mate) && plain.isLost(in: -mate)) }
        }
        var q = p
        for m in f.line { #expect(q.isLegal(m)); q = q.after(m)! }
    }
    @Test func noMateInNoMoves() { #expect(Position.start.mates(in: 0).isEmpty && !Position.start.isLost(in: -1)) }
    /// It wins the simple endings by itself, also the hard one with bishop and knight.
    @Test(arguments: ["8/8/8/4k3/8/8/8/3QK3 w - - 0 1", "8/8/8/4k3/8/8/8/3RK3 w - - 0 1", "8/8/8/4k3/8/8/8/2B1KB2 w - - 0 1", "8/8/8/4k3/8/8/8/2B1KN2 w - - 0 1", "4k3/8/8/8/8/8/4P3/4K3 w - - 0 1"])
    func endings(_ fen: String) throws {
        var g = Game(start: try Position(fen: fen))
        let e = Engine(megabytes: 16)
        while !g.isOver { g.play(e.search(g.position, past: g.past(), limit: Limit(nodes: 60_000)).move!) }
        #expect(g.result == Result(.white, .mate), "\(PGN.text(g))")
    }
    @Test func seesDraws() throws {
        // Black is lost but can check for ever
        let f = Engine(megabytes: 8).search(try Position(fen: "6k1/6p1/6Pp/8/8/8/1q6/R4K1R b - - 0 1"), limit: Limit(nodes: 100_000))
        #expect(f.move != nil)
        // Taking the last pawn is a stalemate, moving on wins
        let s = try Position(fen: "k7/P7/K7/8/8/8/8/6B1 w - - 0 1")
        #expect(Engine(megabytes: 4).search(s, limit: Limit(nodes: 20_000)).score == 0 || !s.after(Engine(megabytes: 4).search(s, limit: Limit(nodes: 20_000)).move!)!.isStalemate)
        // The third time is a draw, and the side that is better avoids it
        var g = Game(start: try Position(fen: "8/7k/8/8/8/8/1Q6/K7 w - - 0 1"))
        for m in ["b2a2", "h7g7", "a2a3", "g7h7", "a3a2", "h7g7", "a2a3", "g7h7"] { g.play(Move(m)!) }
        let m = Engine(megabytes: 4).search(g.position, past: g.past(), limit: Limit(nodes: 50_000))
        #expect(m.move != Move("a3a2")! && m.score > 500)
    }
    @Test func alwaysEndsAndAlwaysAnswers() throws {
        let e = Engine(megabytes: 4), stop = Stop()
        stop.now()
        #expect(e.search(.start, limit: Limit(), stop: stop).move != nil)
        #expect(e.search(.start, limit: Limit(nodes: 1)).move != nil)
        #expect(e.search(.start, limit: Limit(seconds: 0)).move != nil)
        #expect(e.search(try Position(fen: "k7/8/1Q6/8/8/8/8/K7 b - - 0 1"), limit: Limit()).move == nil)
        // The heaviest boards that are accepted, and very long games
        for fen in ["QQQQQQQQ/QQQQQQQ1/8/8/8/8/1k6/3K4 w - - 0 1", "qqqqkqqq/qqqqqqqq/8/8/8/8/QQQQQQQQ/QQQQKQQQ w - - 0 1", "nnnnknnn/nnnnnnnn/8/8/8/8/NNNNNNNN/NNNNKNNN w - - 0 1"] {
            guard let p = try? Position(fen: fen) else { continue }
            #expect(p.legalMoves.count < Position.most)
            let t = Date(), f = e.search(p, past: Array(repeating: 1, count: 2_000), limit: Limit(seconds: 0.3))
            #expect(f.move.map(p.isLegal) == true && -t.timeIntervalSinceNow < 3)
        }
    }
    @Test func stopsQuickly() async throws {
        let stop = Stop(), began = Date()
        let t = Task.detached { Engine(megabytes: 4).search(.start, limit: Limit(), stop: stop) }
        try await Task.sleep(for: .milliseconds(150))
        stop.now()
        let asked = Date(), f = await t.value
        #expect(f.move != nil && Date().timeIntervalSince(asked) < 1 && asked.timeIntervalSince(began) > 0.1)
    }
    /// The value of a position is the same seen from the other side, and the plain count of exchanges agrees with taking everything.
    @Test func mirrored() throws {
        var dice = Dice(8)
        for n in 0..<40 {
            var p = try Position(fen: RuleTests.known[n % 6].0)
            for _ in 0..<60 {
                let all = p.legalMoves
                guard !all.isEmpty else { break }
                p = p.after(all[dice.below(all.count)])!
                var turned: [Square: Piece] = [:]
                for (s, q) in p.pieces { turned[s ^ 56] = Piece(q.side.other, q.kind) }
                var q = try Position(turned, turn: p.turn.other)
                q.quiet = p.quiet
                let a = withUnsafePointer(to: p, Evaluation.value), b = withUnsafePointer(to: q, Evaluation.value)
                #expect(a == b, "\(p.fen)")
            }
        }
    }
    @Test func exchanges() throws {
        for (fen, move, value) in [("4k3/8/3p4/4p3/8/5N2/8/4K3 w - - 0 1", "f3e5", 100 - 325), ("4k3/8/8/4p3/8/5N2/8/4K3 w - - 0 1", "f3e5", 100), ("4k3/8/8/4r3/8/8/4R3/4RK2 w - - 0 1", "e2e5", 500), ("4k3/4q3/8/4r3/8/8/4R3/4RK2 w - - 0 1", "e2e5", 500), ("k3r3/4q3/8/4p3/8/8/4R3/K3R3 w - - 0 1", "e2e5", 80)] {
            let p = try Position(fen: fen)
            #expect(withUnsafePointer(to: p) { Evaluation.exchange($0, Move(move)!) } == value, "\(fen)")
        }
    }

    /// The full measurement is in docs/design.md. Here a short one, that shows no level was swapped or broken.
    @Test(arguments: [2, 3, 4, 5, 6, 7]) func levelsRise(_ n: Int) {
        var points = 0.0
        let games = n == 7 ? 6 : 24
        for i in 0..<games {
            let a = Engine(megabytes: 2), b = Engine(megabytes: 2)
            var g = Game(), dice = Dice(UInt64(i / 2 * 31 + n))
            for _ in 0..<4 { let all = g.position.legalMoves; g.play(all[dice.below(all.count)]) }
            g.seed = dice.next()
            while !g.isOver { let isUp = (g.turn == .white) == (i % 2 == 0); g.play(Level[isUp ? n : n - 1].move(in: g, engine: isUp ? a : b)!) }
            points += g.result!.outcome.winner.map { ($0 == .white) == (i % 2 == 0) ? 1 : 0 } ?? 0.5
        }
        #expect(points > Double(games) * 0.6, "level \(n) got \(points) of \(games)")
    }
    @Test func levelsAlwaysPlayLegally() throws {
        let e = Engine(megabytes: 2)
        for (n, (fen, _)) in RuleTests.known.enumerated() {
            for l in Level.all {
                var g = Game(start: try Position(fen: fen))
                g.seed = UInt64(n)
                for _ in 0..<8 where !g.isOver { let m = try #require(l.move(in: g, engine: e, nodes: 2_000)); let ok = g.play(m); #expect(ok) }
            }
        }
        let stop = Stop()
        stop.now()
        for l in Level.all { #expect(l.move(in: Game(start: try Position(fen: RuleTests.known[1].0)), engine: e, stop: stop) != nil) }
        #expect(Level[8].seconds(left: 0.1, plus: 0) <= 0.03 && Level[8].seconds(left: 600, plus: 5) == 5)
    }
    @Test func openings() {
        #expect(Openings.count >= 35)
        var g = Game()
        for m in "e2e4 e7e5 g1f3 b8c6 f1c4".split(separator: " ") { g.play(Move(m)!) }
        #expect(Openings.name(g) == "Italian Game")
    }
}

@Suite struct ReviewTests {
    func game(_ s: String) -> Game { PGN.read(Data(s.utf8)).games[0] }
    func review(_ s: String) -> (Game, Review, [Review.Mistake]) {
        let g = game(s), r = Review.make(for: g, engine: Engine(megabytes: 8), stop: Stop(), nodes: 40_000)
        return (g, r, r.mistakes(in: g))
    }
    @Test func findsMistakesAndSaysWhy() throws {
        let (g, r, all) = review("1. e4 e5 2. Bc4 Nc6 3. Qh5 Nf6 4. Qxf7# 1-0")
        #expect(r.isDone(for: g) && r.isSound(for: g))
        let m = try #require(all.first { $0.step == 5 })
        #expect(m.weight == .blunder && m.reason == "Now White mates at once with Qxf7#." && m.side == .black, "\(m)")
        let (_, _, hung) = review("1. e4 e5 2. Nf3 Nc6 3. Bc4 Nf6 4. d3 h6 5. Nxe5 Nxe5 *")
        #expect(hung.contains { $0.step == 8 && $0.reason?.hasPrefix("Black can now take the knight on e5.") == true }, "\(hung)")
        let (_, _, missed) = review("1. f3 e5 2. g4 a6 *")
        #expect(missed.contains { $0.step == 3 && $0.reason == "Qh4# would have been mate." }, "\(missed)")
        let (_, _, still) = review("[FEN \"k7/8/1K6/8/8/8/8/2Q5 w - - 0 1\"]\n\n1. Qc7 1/2-1/2")
        #expect(still.first?.reason?.contains("stalemate") == true || still.first?.reason?.contains("would have been mate") == true)
        // An even exchange is no mistake
        let (_, _, even) = review("1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 4. Bxc6 dxc6 *")
        #expect(even.isEmpty, "\(even)")
    }
    @Test func stopsAndGoesOn() {
        var g = game("1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 *")
        let stop = Stop(), e = Engine(megabytes: 2)
        let half = Review.make(for: g, engine: e, stop: stop, nodes: 2_000) { if $0.scores.count == 3 { stop.now() } }
        #expect(half.scores.count == 3 && !half.isDone(for: g))
        g.review = half
        let whole = Review.make(for: g, engine: e, stop: Stop(), nodes: 2_000)
        #expect(whole.isDone(for: g) && Array(whole.scores.prefix(3)) == half.scores)
        g.review = whole
        #expect(try! JSONDecoder().decode(Game.self, from: JSONEncoder().encode(g)) == g)
        g.takeBack()
        #expect(g.review == nil)
    }
    @Test func warnings() throws {
        let e = Engine(megabytes: 4)
        var g = Game()
        for m in "e2e4 e7e5 g1f3 b8c6".split(separator: " ") { g.play(Move(m)!) }
        let found = Warning.check(g, Move("f3e5")!, engine: e, stop: Stop()), w = try #require(found)
        #expect(w.reason?.contains("knight on e5") == true)
        #expect(Warning.check(g, Move("f1c4")!, engine: e, stop: Stop(), nodes: 20_000) == nil)
    }
}

@Suite struct WeakLevelTests {
    /// A board full of queens: every level still answers soon, and stops when it is told to.
    @Test(arguments: 1...6) func manyQueens(_ n: Int) throws {
        let p = try Position(fen: "3q1qrk/1q1q1qpp/q1q5/8/8/5Q1Q/PP1Q1Q1Q/KR1Q1Q2 w - - 0 1")
        var g = Game(start: p)
        g.seed = 3
        var t = Date()
        let m = Level[n].move(in: g, engine: Engine(megabytes: 1), seconds: 5)
        #expect(m.map(p.isLegal) == true && Date().timeIntervalSince(t) < 6)
        t = Date()
        let stop = Stop()
        stop.now()
        #expect(Level[n].move(in: g, engine: Engine(megabytes: 1), stop: stop).map(p.isLegal) == true && Date().timeIntervalSince(t) < 0.5)
    }
}

@Suite struct LessonTests {
    @Test func everyStepCanBeDone() throws {
        for l in Lesson.all {
            for (n, s) in l.steps.enumerated() {
                let name = "\(l.id) \(n + 1)"
                switch s.goal {
                case .reach(let stars):
                    #expect(solve(s, stars), "\(name)")
                case .takeAll:
                    #expect(solve(s, []), "\(name)")
                case .moves(let all):
                    var p = try #require(s.position)
                    for m in all { p = try #require(p.after(m), "\(name)") }
                    #expect(all.count & 1 == 1)
                case .mate: #expect(!s.position!.mates(in: 1).isEmpty, "\(name)")
                case .win:
                    var g = Game(start: s.position!)
                    let e = Engine(megabytes: 8)
                    while !g.isOver { g.play(e.search(g.position, past: g.past(), limit: Limit(nodes: 20_000)).move!) }
                    #expect(g.result == Result(.white, .mate), "\(name)")
                }
            }
        }
        #expect(Set(Lesson.all.map(\.id)).count == Lesson.all.count)
    }
    /// Looks through all places of the piece, with what is left.
    private func solve(_ s: Lesson.Step, _ stars: [Square]) -> Bool {
        struct State: Hashable { var at: Square, left: Set<Square> }
        let foes = Set(s.pieces.filter { $0.value.side == .black }.keys), first = State(at: s.from!, left: stars.isEmpty ? foes : Set(stars))
        var seen: Set<State> = [first], open = [first]
        while let o = open.popLast() {
            if o.left.isEmpty { return true }
            var pieces = s.pieces.filter { $0.key != s.from && (!stars.isEmpty || $0.value.side == .white || o.left.contains($0.key)) }
            pieces[o.at] = s.pieces[s.from!]
            for w in Lesson.ways(o.at, pieces) { let n = State(at: w, left: o.left.subtracting([w])); if seen.insert(n).inserted { open.append(n) } }
        }
        return false
    }
}
