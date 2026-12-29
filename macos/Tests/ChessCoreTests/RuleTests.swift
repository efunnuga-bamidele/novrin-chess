import PlainChess
import Testing
@testable import ChessCore

@Suite struct RuleTests {
    /// Well-known counts, published in many places.
    static let known: [(String, [Int])] = [
        ("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", [20, 400, 8_902, 197_281, 4_865_609]),
        ("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", [48, 2_039, 97_862, 4_085_603]),
        ("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", [14, 191, 2_812, 43_238, 674_624, 11_030_083]),
        ("r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", [6, 264, 9_467, 422_333, 15_833_292]),
        ("rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", [44, 1_486, 62_379, 2_103_487]),
        ("r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P1b1/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10", [46, 2_079, 89_890, 3_894_594]),
    ]
    @Test(arguments: known.indices) func perft(_ n: Int) throws {
        let (fen, counts) = Self.known[n], p = try Position(fen: fen)
        for (i, c) in counts.enumerated() { #expect(p.perft(i + 1) == c, "depth \(i + 1) of \(fen)") }
    }

    /// Positions that no game leads to, but that can be set up: both sets of rules agree on them too.
    @Test(arguments: 0..<4) func sameOnOddPositions(_ start: Int) throws {
        var dice = Dice(UInt64(start) &+ 7_000), found = 0
        while found < 1_500 {
            var all: [Square: Piece] = [:]
            // Kings and rooks often at home, so castling is there
            all[dice.below(3) > 0 ? 4 : dice.below(64)] = Piece(.white, .king)
            let k = dice.below(3) > 0 ? 60 : dice.below(64)
            guard all[k] == nil else { continue }
            all[k] = Piece(.black, .king)
            for (s, side) in [(0, Side.white), (7, .white), (56, .black), (63, .black)] where all[s] == nil && dice.below(2) == 0 { all[s] = Piece(side, .rook) }
            for _ in 0..<dice.below(16) {
                let s = dice.below(64), kind = [Kind.pawn, .pawn, .knight, .bishop, .rook, .queen][dice.below(6)]
                if all[s] == nil, kind != .pawn || (8..<56).contains(s) { all[s] = Piece(dice.below(2) == 0 ? .white : .black, kind) }
            }
            let turn: Side = dice.below(2) == 0 ? .white : .black
            // A square behind a pawn that could just have moved two
            let passing = all.filter { $1 == Piece(turn.other, .pawn) && Squares.rank($0) == (turn == .white ? 4 : 3) }.keys.sorted().map { turn == .white ? $0 + 8 : $0 - 8 }.first { all[$0] == nil && all[turn == .white ? $0 + 8 : $0 - 8] == nil }
            guard let p = (try? Position(all, turn: turn, castling: ["K", "Q", "k", "q"], passing: passing)) ?? (try? Position(all, turn: turn, castling: ["K", "Q", "k", "q"])) else { continue }
            found += 1
            let plain = PlainChess(p.fen)
            #expect(Set(p.legalMoves.map(\.text)) == Set(plain.steps.map(\.text)), "\(p.fen)")
            for s in plain.steps { #expect(p.after(Move(s.text)!)!.legalMoves.count == plain.played(s).steps.count, "\(p.fen) \(s.text)") }
        }
    }
    /// `Kg1` is not another way to castle.
    @Test func aStepOfTheKingIsNotCastling() throws {
        let p = try Position(fen: "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
        #expect(p.read("Kg1") == .impossible && p.read("Kc1") == .impossible && p.read("O-O") == .move(Move("e1g1")!) && p.read("e1c1") == .move(Move("e1c1")!))
    }

    /// Thousands of positions from random games: both sets of rules know the same moves, and key, FEN and notation hold.
    @Test(arguments: 0..<8) func sameAsPlainRules(_ start: Int) throws {
        var dice = Dice(UInt64(start) &+ 99)
        let from = Self.known[start % Self.known.count].0
        for _ in 0..<25 {
            var p = try Position(fen: start == 6 ? "4k3/pppppppp/8/8/8/8/PPPPPPPP/4K3 w - - 0 1" : from), plain = PlainChess(p.fen)
            for _ in 0..<120 {
                let all = p.legalMoves, texts = Set(all.map(\.text))
                #expect(texts == Set(plain.steps.map(\.text)), "\(p.fen)")
                #expect(p.isCheck == plain.isCheck(plain.isWhite))
                #expect(p.key == p.freshKey)
                let again = try Position(fen: p.fen)
                #expect(again == p && again.key == p.key && again.fen == p.fen)
                #expect(p.hasLegalMove == !all.isEmpty)
                guard !all.isEmpty else { break }
                // Every move has a notation of its own that can be read again
                let notes = all.map(p.notation)
                #expect(Set(notes).count == all.count)
                for (m, n) in zip(all, notes) { #expect(p.read(n) == .move(m), "\(n) in \(p.fen)"); #expect(p.read(m.text) == .move(m), "\(m.text) in \(p.fen)") }
                let loud = withUnsafeTemporaryAllocation(of: Move.self, capacity: Position.most) { b in Set((0..<p.moves(into: b.baseAddress!, isLoud: true)).map { b[$0] }) }
                #expect(loud.intersection(all) == Set(all.filter { p.isCapture($0) && ($0.promotion ?? .queen) == .queen || $0.promotion == .queen }))
                let m = all[dice.below(all.count)]
                plain = plain.played(plain.steps.first { $0.text == m.text }!)
                p = p.after(m)!
            }
        }
    }

    private func game(_ moves: String, from fen: String? = nil) throws -> Game {
        var g = Game(start: try fen.map { try Position(fen: $0) } ?? .start)
        for w in moves.split(separator: " ") {
            guard case .move(let m) = g.position.read(w) else { Issue.record("\(w) cannot be played"); return g }
            let isPlayed = g.play(m)
            #expect(isPlayed, "\(w) was refused")
        }
        return g
    }

    @Test func endings() throws {
        #expect(try game("f3 e5 g4 Qh4").result == Result(.black, .mate))
        #expect(try game("Qb6", from: "k7/8/8/8/1Q6/2K5/8/8 w - - 0 1").result == Result(.draw, .stalemate))
        #expect(try game("Nf3 Nf6 Ng1 Ng8 Nf3 Nf6 Ng1").result == nil)
        #expect(try game("Nf3 Nf6 Ng1 Ng8 Nf3 Nf6 Ng1 Ng8").result == Result(.draw, .repetition))
        #expect(try game("Kxd2", from: "4k3/8/8/8/8/8/3r4/4K3 w - - 0 1").result == Result(.draw, .material))
        #expect(try game("Ke2", from: "4k3/8/8/8/8/8/3R4/4K3 w - - 99 80").result == Result(.draw, .fifty))
        #expect(try game("Rd8", from: "7k/6pp/8/8/8/8/3R4/4K3 w - - 99 80").result == Result(.white, .mate), "mate comes before the fifty moves")
        // Castling rights lost in between make it another position
        #expect(try game("Ke2 Ke7 Ke1 Ke8 Ke2 Ke7 Ke1 Ke8 Ke2", from: "r3k3/8/8/8/8/8/8/4K2R w Kq - 0 1").result == nil)
        #expect(try game("Ke2 Ke7 Ke1 Ke8 Ke2 Ke7 Ke1 Ke8 Ke2 Ke7", from: "r3k3/8/8/8/8/8/8/4K2R w Kq - 0 1").result == Result(.draw, .repetition))
    }
    @Test func enPassantOnlyWhenLegal() throws {
        #expect(try game("e4").position.enPassant == nil)
        #expect(try game("e4 a6 e5 d5").position.enPassant == Squares.named("d6"))
        // Taking would open the row to the king
        let p = try Position(fen: "8/8/8/8/k2Pp2Q/8/8/3K4 b - d3 0 1")
        #expect(p.enPassant == nil && !p.legalMoves.contains(Move("e4d3")!))
        // An en passant that can be taken makes the first position another one than the later ones
        let g = try game("e4 a6 e5 d5 Nf3 Nf6 Ng1 Ng8 Nf3 Nf6 Ng1 Ng8")
        #expect(g.result == nil && g.repetitions == 2)
    }
    @Test func tooFewPieces() throws {
        for (fen, few) in [("4k3/8/8/8/8/8/8/4K3", true), ("4k3/8/8/8/8/8/8/4KN2", true), ("4kb2/8/8/8/8/8/8/2B1K3", true), ("2b1k3/8/8/8/8/8/8/2B1K3", false), ("4k3/8/8/8/8/8/8/3NKN2", false), ("4k1n1/8/8/8/8/8/8/4KN2", false), ("4k3/7p/8/8/8/8/8/4K3", false)] {
            #expect(try Position(fen: fen + " w - - 0 1").hasTooFewPieces == few, "\(fen)")
        }
        for (fen, can) in [("4k3/7p/8/8/8/8/8/4K3", false), ("4k3/7p/8/8/8/8/8/4KN2", true), ("4k2q/8/8/8/8/8/8/4KN2", false), ("4k3/7q/8/8/8/8/8/4KB2", false), ("4k3/7n/8/8/8/8/8/4KB2", true), ("4k3/7p/8/8/8/8/8/3NKN2", true)] {
            #expect(try Position(fen: fen + " w - - 0 1").couldMate(.white) == can, "\(fen)")
        }
    }
    @Test func refusals() {
        for (fen, word) in [("", "FEN"), ("8/8/8/8/8/8/8/8 w - - 0 1", "no king"), ("kk6/8/8/8/8/8/8/K7 w - - 0 1", "more than one king"), ("k7/8/8/8/8/8/8/KP6 w - - 0 1", "pawn"), ("kK6/8/8/8/8/8/8/8 w - - 0 1", "next to"),
                            ("k7/8/8/8/8/8/8/R3K3 w - - 0 1", "take the king"), ("9/8/8/8/8/8/8/K1k5 w - - 0 1", "piece"), ("ppppppppp/8/8/8/8/8/8/K1k5 w", "8 squares"), ("K1k5/8/8/8/8/8/8 w", "8 rows"), ("K1k5/8/8/8/8/8/8/8 x", "who"),
                            ("K1k5/8/8/8/8/8/8/8 w X - 0 1", "castling"), ("K1k5/8/8/8/8/8/8/8 w - z9 0 1", "square"), ("K1k5/8/8/8/8/8/8/8 w - - -1 1", "number"), ("QQQQQQQQ/QQQQQQQQ/8/8/8/8/8/K6k w - - 0 1", "16"), (String(repeating: "8/", count: 500), "too long")] {
            #expect { _ = try Position(fen: fen) } throws: { ($0 as? Refusal)?.text.contains(word) == true }
        }
        // Rights that cannot be are dropped, large counters are limited
        let p = try! Position(fen: "r3k3/8/8/8/8/8/8/4K2R w KQkq e3 5000 99999999")
        #expect(p.fen == "r3k3/8/8/8/8/8/8/4K2R w Kq - 100 9999")
    }
    @Test func reading() throws {
        let p = try Position(fen: "r3k2r/1P6/8/3pP3/8/2N3N1/8/R3K2R w KQkq d6 0 1")
        for (t, m) in [("O-O", "e1g1"), ("0-0-0", "e1c1"), ("o-o", "e1g1"), ("exd6", "e5d6"), ("ed6 e.p.", "e5d6"), ("exd6e.p.", "e5d6"), ("b8Q", "b7b8q"), ("bxa8=N", "b7a8n"), ("b7a8r", "b7a8r"), ("nce4", "c3e4"), ("Nge4!?", "g3e4"), ("Nc3-e4", "c3e4"), ("Kd1+", "e1d1")] {
            #expect(p.read(t) == .move(Move(m)!), "\(t) \(p.read(t))")
        }
        #expect(p.read("Ne4") == .unclear && p.read("b8") == .impossible && p.read("Qa1") == .impossible && p.read("hello") == .unknown && p.read("") == .unknown && p.read(String(repeating: "e", count: 900)) == .unknown)
        #expect(try Position(fen: "4k3/8/8/8/8/8/1b6/4K3 b - - 0 1").read("bc3") == .move(Move("b2c3")!))
    }
    @Test func takingBack() throws {
        var g = try game("e4 e5 Qh5 Nc6 Bc4 Nf6 Qxf7")
        #expect(g.result?.ending == .mate)
        let whole = g
        g.takeBack(2)
        #expect(g.result == nil && g.steps.count == 5 && g.undone.count == 2 && g.position == whole.positions[5])
        g.bringBack(2)
        #expect(g.steps == whole.steps && g.result == whole.result && g.undone.isEmpty)
        g.takeBack()
        let good = g.play(Move("h5e5")!), bad = g.play(Move("a1a8")!)
        #expect(good && g.undone.isEmpty && !bad)
    }
    @Test func clocks() {
        var g = Game(clock: ClockRule(5, 3))
        g.spent = 10
        #expect(g.left(.white) == 290 && g.left(.black) == 300)
        g.play(Move("e2e4")!)
        #expect(g.left(.white) == 293 && g.spent == 0)
        g.spent = 400
        #expect(g.left(.black) == 0)
        g.runOut()
        #expect(g.result == Result(.white, .time))
        g.takeBack()
        #expect(g.left(.white) == 300 && g.result == nil)
    }
}
