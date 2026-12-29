import Foundation
import Testing
@testable import ChessCore

@Suite struct PGNTests {
    func read(_ s: String) -> PGN.Reading { PGN.read(Data(s.utf8)) }

    @Test func plainGame() {
        let r = read("""
        [Event "Tea \\"and\\" cake"]
        [Site "?"]
        [Date "2020.02.03"]
        [White "Ann"]
        [Black "Bo\\\\b"]
        [Result "1-0"]
        [Opening "Something"]

        1. e4 {A good start} e5 2.Nf3 $1 (2. f4 exf4 (2... d5 {x ) y}) 3. Nf3) Nc6 3. Bc4 ; to the end of the line 4. Qh5
        3... Nd4?! 4. O-O {[%clk 0:01:02] quick} 4... Nxf3+ 5. Qxf3 1-0

        1. d4 d5 *
        """)
        #expect(r.problems == [] && r.games.count == 2)
        let g = r.games[0]
        #expect(g.steps.count == 9 && g.whiteName == "Ann" && g.blackName == "Bo\\b" && g.result?.outcome == .white)
        #expect(g.tags.first { $0.name == "Event" }?.value == "Tea \"and\" cake")
        #expect(g.comments == [1: "A good start", 5: "to the end of the line 4. Qh5", 7: "quick"])
        #expect(r.games[1].result == nil && r.games[1].steps.count == 2)
        let again = read(PGN.text(r.games))
        #expect(again.problems == [] && again.games.map(\.steps) == r.games.map(\.steps) && again.games.map(\.comments) == r.games.map(\.comments) && again.games.map(\.tags).first == g.tags + [])
        #expect(PGN.text(again.games) == PGN.text(r.games))
        #expect(PGN.text(g).split(separator: "\n", omittingEmptySubsequences: false).allSatisfy { $0.count <= 80 })
    }
    @Test func damagedGamesAreNamedAndSkipped() {
        let good = "[Event \"x\"]\n[White \"C\"]\n[Black \"D\"]\n\n1. e4 e5 1/2-1/2\n\n"
        for (bad, word) in [("1. e4 e5 2. Ke3 Nc6 1-0", "“Ke3” is not possible"), ("1. e4 hello 1-0", "“hello” is not a move"), ("1. e4 {no end 1-0", "comment has no end"), ("1. e4 e5 (1... c5 2. Nf3 d6 1-0", "side line has no end"), ("1. e4 e5 2. Nf3 Nf6 3. -- *", "is not"), ("*", "no moves"),
                            ("1. f3 e5 2. g4 Qh4# 3. a3 *", "not possible"), ("1. Nf3 Nf6 2. Nd4 Nd5 3. Nc3 Nc6 4. Nb5 *", "more than one")] {
            let r = read(good + "[Event \"bad\"]\n[White \"A\"]\n[Black \"B\"]\n\n\(bad)\n\n" + good)
            #expect(r.games.count == 2 && r.games.allSatisfy { $0.whiteName == "C" }, "\(bad)")
            #expect(r.problems.count == 1 && r.problems[0].hasPrefix("Game 2 (A – B)") && r.problems[0].contains(word), "\(r.problems)")
        }
        #expect(read("[Variant \"Atomic\"]\n\n1. e4 *").problems[0].contains("another kind"))
        #expect(read("[FEN \"8/8/8/8/8/8/8/8 w - - 0 1\"]\n\n1. e4 *").problems[0].contains("no king"))
        #expect(!read("").problems.isEmpty && !read("hello world, this is a letter").problems.isEmpty)
        #expect(PGN.read(Data([0, 1, 2, 255])).problems.count == 1)
    }
    @Test func limits() {
        #expect(PGN.read(Data(count: PGN.mostBytes + 1)).problems == ["The file is larger than 32 MB."])
        // Deep side lines and endless things cost no stack and end
        let deep = read("1. e4 " + String(repeating: "(", count: 2_000_000) + " e5")
        #expect(deep.games.isEmpty && deep.problems.count == 1 && deep.problems[0].contains("side line has no end"))
        let tags = (0..<100).map { "[T\($0) \"\(String(repeating: "x", count: 5_000))\"]\n" }.joined()
        let r = read(tags + "\n1. e4 *")
        #expect(r.games.first?.tags.count == PGN.mostTags && r.games.first!.tags.allSatisfy { $0.value.count <= PGN.longestTag } && r.problems.count == 1)
        let long = (0..<700).map { ["Nf3 Nf6", "Ng1 Ng8"][$0 % 2] }.joined(separator: " ")
        #expect(read(long + " *").problems.first?.contains("more than 600 moves") == true)
        let many = read(String(repeating: "1. e4 *\n", count: PGN.mostGames + 5))
        #expect(many.games.count == PGN.mostGames && many.problems.count == 1)
    }
    /// One wrong game takes no other with it, however the games are set apart.
    @Test func theNextGameIsFound() {
        for t in ["1. e4 zz *\n\n1. d4 d5 *", "1. e4 zz 2. Nf3 {a * inside} 1-0\n1. d4 d5 *", "[Event \"a\"]\n\n1. e4 zz\n[Event \"b\"]\n\n1. d4 d5 *",
                  "[White \"a\"]\n\n1. e4 zz\n\n[White \"b\"]\n\n1. d4 d5 *", "[Event \"a\"]\n\n1. e4 (1. c4\n[Event \"b\"]\n\n1. d4 d5 *",
                  "1. e4 Kd5 (1... d5 1-0) 2. Nf3 Nf6 1-0\n\n1. d4 d5 *", "1. e4 Kd5 1-0 {White wins}\n\n1. d4 d5 *"] {
            let r = read(t)
            #expect(r.games.map(\.moves.count) == [2] && r.problems.count == 1, "\(t) \(r.problems)")
        }
    }
    @Test func aWordAfterTheResultBelongsToTheGame() {
        let r = read("1. e4 e5 1-0 {White resigns}\n\n1. d4 *")
        #expect(r.problems == [] && r.games.count == 2 && r.games[0].comments == [2: "White resigns"])
        // Without an end it takes no other game with it
        let open = read("[Event \"a\"]\n\n1. e4 e5 1-0 {White wins\n\n[Event \"b\"]\n\n1. d4 d5 *\n\n[Event \"c\"]\n\n1. c4 {fine} c5 0-1")
        #expect(open.games.count == 3 && open.games[0].comments.isEmpty && open.problems.count == 1)
    }
    /// Files made to be slow or huge.
    @Test(arguments: 0..<4) func floods(_ n: Int) {
        let t = Date()
        switch n {
        case 0:
            let g = read("1. e4 " + String(repeating: "{a}", count: 3_000_000) + " e5 *").games.first
            #expect(g?.steps.count == 2 && g!.comments[1]!.count <= PGN.longestComment)
        case 1: #expect(read(String(repeating: "1-0 ", count: 3_000_000)).problems.count == PGN.mostProblems + 1)
        case 2:
            let g = read("1. e4 {" + String(repeating: "e\u{301}\u{302}\u{303}\u{304}", count: 100_000) + "} *").games.first
            #expect(g!.comments[1]!.utf8.count <= 8 * PGN.longestComment)
        default:
            var seen = 0
            let r = PGN.read(Data(String(repeating: "1. e4 e5 *\n", count: 3_000).utf8)) { _ in seen += 1 }
            #expect(seen == 3_000 && r.games.isEmpty && r.problems.isEmpty)
        }
        #expect(Date().timeIntervalSince(t) < 20)
    }
    @Test func latinAndMarks() {
        var d = Data("[White \"M".utf8); d.append(0xFC); d.append(Data("ller\"]\r\n\r\n% a line for programs\r\n1.e4 e5 2.0-0?? *".utf8))
        #expect(PGN.read(d).problems.first?.contains("Müller") == true)
        #expect(PGN.read(Data([0xEF, 0xBB, 0xBF]) + Data("1.e2-e4 e7e5 2.Ng1f3! +- Nb8-c6 3.Bb5 a6 4.Bxc6 dc6 5.0-0 0-1".utf8)).games.first?.steps.count == 9)
    }
    /// Games go on after a draw that nobody claimed.
    @Test func playedOnAfterRepetition() {
        let r = read("1. Nf3 Nf6 2. Ng1 Ng8 3. Nf3 Nf6 4. Ng1 Ng8 5. e4 e5 1-0")
        #expect(r.games.first?.steps.count == 10)
        #expect(try! JSONDecoder().decode(Game.self, from: JSONEncoder().encode(r.games[0])).steps.count == 10)
    }
    /// Random games, also from odd positions, are the same after writing and reading; also in the app's own file.
    @Test func roundTrips() throws {
        var dice = Dice(5)
        for n in 0..<60 {
            var g = Game(start: try Position(fen: RuleTests.known[n % 6].0), clock: n % 3 == 0 ? ClockRule(5, 3) : nil)
            for _ in 0..<dice.below(200) { let all = g.position.legalMoves; if g.isOver || all.isEmpty { break }; g.spent = Double(dice.below(5)); g.play(all[dice.below(all.count)]) }
            if n % 4 == 0 { g.takeBack(3) }
            g.whiteName = "A \"b\" \\ {c} ü 棋"
            g.comments = [0: "first } one", 1: "second"]
            g.black = .level(3)
            guard !g.steps.isEmpty else { continue }
            let back = read(PGN.text(g))
            #expect(back.problems == [] && back.games.first?.moves == g.moves && back.games.first?.start == g.start && back.games.first?.whiteName == g.whiteName && back.games.first?.result?.outcome == g.result?.outcome, "\(PGN.text(g))")
            #expect(try JSONDecoder().decode(Game.self, from: JSONEncoder().encode(g)) == g)
        }
    }
    @Test func wrongFilesAreRefused() throws {
        var g = Game()
        g.play(Move("e2e4")!)
        let good = String(decoding: try JSONEncoder().encode(g), as: UTF8.self)
        for (a, b) in [("e2e4", "e2e5"), ("e2e4", "zz"), ("\"white\":0", "\"white\":9"), (g.id, "../../x"), ("e2e4", Array(repeating: "e2e4", count: 1_300).joined(separator: " "))] {
            let text = good.replacingOccurrences(of: a, with: b)
            #expect(text != good && (try? JSONDecoder().decode(Game.self, from: Data(text.utf8))) == nil, "\(b.prefix(20))")
        }
    }
    /// Anything at all may be in a file: reading ends and does not crash.
    @Test(arguments: 0..<4) func rubbish(_ n: Int) {
        var dice = Dice(UInt64(n))
        let base = Array("[Event \"x\"]\n[FEN \"r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1\"]\n\n1. O-O {a} (1. e4 $5) O-O-O 2. Rfe1 ; x\n % \n 1/2-1/2\n\n".utf8)
        for _ in 0..<1_500 {
            var b = base + base
            for _ in 0..<(1 + dice.below(12)) {
                switch dice.below(3) {
                case 0: b[dice.below(b.count)] = UInt8(truncatingIfNeeded: dice.next())
                case 1: b.remove(at: dice.below(b.count))
                default: b.insert(contentsOf: Array("[{(;%\"\\)}].".utf8).shuffled(using: &dice).prefix(3), at: dice.below(b.count))
                }
            }
            for g in PGN.read(Data(b)).games { #expect(g.positions.count == g.steps.count + 1) }
        }
    }
}
