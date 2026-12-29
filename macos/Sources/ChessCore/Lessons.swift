/// A short lesson: some boards, each with one thing to do.
public struct Lesson: Sendable, Identifiable {
    public enum Goal: Sendable, Equatable {
        /// One piece alone reaches all these squares. Other pieces stand still.
        case reach([Square])
        /// One piece alone takes everything of the other colour.
        case takeAll
        /// These moves; every second one is the answer.
        case moves([Move])
        /// Any move that mates.
        case mate
        /// Play until mate against the computer.
        case win
    }
    public struct Step: Sendable {
        public let text: String, done: String, goal: Goal
        public let pieces: [Square: Piece], turn: Side
        /// Nil for boards where one piece moves alone.
        public let position: Position?
        /// The piece that moves alone stands here.
        public let from: Square?
    }
    public let id: String, title: String, about: String, piece: Kind, steps: [Step]

    /// Where one piece can go when it is alone on the move.
    /// Whether one piece alone can still reach all `left`: stars, or with `takes` pieces to take. Looks through all its places.
    static func canReach(_ from: Square, _ pieces: [Square: Piece], _ left: Set<Square>, takes: Bool) -> Bool {
        struct State: Hashable { var at: Square, left: Set<Square> }
        let first = State(at: from, left: left)
        var seen: Set<State> = [first], open = [first]
        while let o = open.popLast() {
            if o.left.isEmpty { return true }
            var now = pieces.filter { $0.key != from && (!takes || $0.value.side == .white || o.left.contains($0.key)) }
            now[o.at] = pieces[from]
            for w in ways(o.at, now) { let n = State(at: w, left: o.left.subtracting([w])); if seen.insert(n).inserted { open.append(n) } }
        }
        return false
    }
    /// Only a pawn can miss its chance: it never goes back.
    public static func isStuck(_ from: Square, _ pieces: [Square: Piece], stars: Set<Square>) -> Bool {
        guard pieces[from]?.kind == .pawn else { return false }
        return !canReach(from, pieces, stars.isEmpty ? Set(pieces.filter { $0.value.side == .black }.keys) : stars, takes: stars.isEmpty)
    }
    public static func ways(_ from: Square, _ pieces: [Square: Piece]) -> [Square] {
        guard let p = pieces[from] else { return [] }
        let a = Attacks.shared
        var own: Board = 0, other: Board = 0, out: Board = 0
        for (s, q) in pieces { if q.side == p.side { own |= .one(s) } else { other |= .one(s) } }
        let all = own | other
        switch p.kind {
        case .knight: out = a.knight[from]
        case .bishop: out = a.bishop(from, all)
        case .rook: out = a.rook(from, all)
        case .queen: out = a.bishop(from, all) | a.rook(from, all)
        case .king: out = a.king[from]
        case .pawn:
            let up = p.side == .white ? 8 : -8, home = p.side == .white ? 1 : 6
            if (0..<64).contains(from + up), !all.has(from + up) { out |= .one(from + up); if from >> 3 == home, !all.has(from + 2 * up) { out |= .one(from + 2 * up) } }
            out |= a.pawn[p.side.rawValue * 64 + from] & other
        }
        out &= ~own
        var list: [Square] = []
        while out != 0 { list.append(out.pop()) }
        return list
    }

    private static func alone(_ text: String, _ board: String, _ stars: String = "", done: String = "Well done.") -> Step {
        var pieces: [Square: Piece] = [:]
        for w in board.split(separator: " ") {
            let isWhite = w.first!.isUppercase
            pieces[Squares.named(w.dropFirst())!] = Piece(isWhite ? .white : .black, Kind(letter: Character(w.first!.uppercased()))!)
        }
        let goal = stars.split(separator: " ").map { Squares.named($0)! }
        // The first one named moves
        return Step(text: text, done: done, goal: goal.isEmpty ? .takeAll : .reach(goal), pieces: pieces, turn: .white, position: nil, from: Squares.named(board.split(separator: " ")[0].dropFirst())!)
    }
    private static func play(_ text: String, _ fen: String, _ goal: Goal, done: String = "Well done.") -> Step {
        let p = try! Position(fen: fen)
        return Step(text: text, done: done, goal: goal, pieces: p.pieces, turn: p.turn, position: p, from: nil)
    }
    private static func line(_ s: String) -> Goal { .moves(s.split(separator: " ").map { Move($0)! }) }

    public static let all: [Lesson] = [
        Lesson(id: "rook", title: "The Rook", about: "Straight lines", piece: .rook, steps: [
            alone("The rook goes straight: forward, back, left or right, as far as it likes. Bring it to both stars.", "Ra1", "a6 f6"),
            alone("It cannot jump. Go round the pawn to the star.", "Rd1 Pd4", "d7"),
            alone("A piece takes by going to the square of the other piece. Take all three pawns.", "Rb2 pb6 pg6 pg3"),
        ]),
        Lesson(id: "bishop", title: "The Bishop", about: "Slanted lines", piece: .bishop, steps: [
            alone("The bishop goes along slanted lines, as far as it likes. Reach both stars.", "Bc1", "g5 d8"),
            alone("A bishop always stays on squares of one colour. That is why each side has two. Reach the stars.", "Bf1", "a6 c8 h3"),
            alone("Take all three pawns.", "Ba1 pd4 pg7 pf8"),
        ]),
        Lesson(id: "queen", title: "The Queen", about: "The strongest piece", piece: .queen, steps: [
            alone("The queen goes like a rook and like a bishop. Reach the stars.", "Qd1", "d5 g8 b3"),
            alone("Take all four pawns.", "Qe1 pe5 ph8 pa8 pa2"),
        ]),
        Lesson(id: "king", title: "The King", about: "One step at a time", piece: .king, steps: [
            alone("The king goes one square in any direction. Bring him to the star.", "Ke1", "e4 f5"),
            alone("When the king is lost, the game is lost, so he never goes to a square that is attacked. Take the two pawns.", "Ke2 pe4 pe5"),
        ]),
        Lesson(id: "knight", title: "The Knight", about: "The only one that jumps", piece: .knight, steps: [
            alone("The knight goes two squares straight and one to the side, like the letter L. Reach the stars.", "Nb1", "c3 e4"),
            alone("It jumps over everything in its way. Reach the star.", "Ng1 Pf2 Pg2 Ph2 Pe2", "f3 e5"),
            alone("With every step it changes the colour of its square. Take all three pawns.", "Nd4 pe6 pg5 ph3"),
        ]),
        Lesson(id: "pawn", title: "The Pawn", about: "Small, but it can grow", piece: .pawn, steps: [
            alone("A pawn goes one step forward, and from its first place also two. It never goes back. Bring it to the star.", "Pe2", "e5"),
            alone("A pawn takes one step slanted forward. Take all three pawns.", "Pd2 pe3 pd4 pc5"),
            play("A pawn that reaches the last row becomes another piece, nearly always a queen. Bring it there and choose the queen.", "8/4P1k1/8/8/8/8/8/4K3 w - - 0 1", line("e7e8q"), done: "Now you have a queen."),
            play("Sometimes a knight is better. Attack king and queen at the same time.", "8/2P1k3/1q6/8/8/8/8/7K w - - 0 1", line("c7c8n e7d7 c8b6"), done: "The king had to move, and the queen was yours."),
        ]),
        Lesson(id: "check", title: "Check and Mate", about: "How a game is won", piece: .king, steps: [
            play("When a king is attacked, it is check. Give check with the rook.", "4k3/8/8/8/8/8/8/R3K3 w - - 0 1", line("a1a8"), done: "Check. Black must do something about it now."),
            play("You are in check. There are three ways out: take the piece, put something between, or move the king. Take the rook.", "4k3/8/8/8/8/2B5/8/K3r3 w - - 0 1", line("c3e1")),
            play("Here nothing can take the rook. Put your bishop between.", "k7/8/8/8/1B6/8/5PPP/r5K1 w - - 0 1", .moves([Move("b4e1")!]), done: "The bishop now shields the king."),
            play("When there is no way out, it is mate, and the game is won. Mate with the queen.", "6k1/5ppp/8/8/8/8/5PPP/3Q2K1 w - - 0 1", .mate, done: "Mate! The king cannot leave the last row."),
            play("When a side has no legal move but is not in check, it is stalemate: a draw. The queen should mate here, not take the last squares away.", "k7/8/1K6/8/8/8/8/2Q5 w - - 0 1", .mate, done: "Mate. A queen on c7 would have been stalemate."),
        ]),
        Lesson(id: "castling", title: "Castling", about: "King and rook move together", piece: .rook, steps: [
            play("Once in a game king and rook may move together. The king goes two squares towards the rook, and the rook jumps over him. Move the king to g1.", "r3k2r/pppq1ppp/2npbn2/2b1p3/2B1P3/2NPBN2/PPPQ1PPP/R3K2R w KQkq - 0 1", line("e1g1"), done: "Your king is safe, and the rook is in the game."),
            play("It works to the other side too. Move the king to c1.", "r3k2r/pppq1ppp/2npbn2/2b1p3/2B1P3/2NPBN2/PPPQ1PPP/R3K2R w KQkq - 0 1", line("e1c1"), done: "Neither king nor rook may have moved before, nothing may stand between them, and the king may not be in check, or pass or reach an attacked square."),
            play("The black rook looks at f1, so the king cannot pass there. Castle to the other side.", "4kr2/8/8/8/8/8/PPP3PP/R3K2R w KQ - 0 1", line("e1c1")),
        ]),
        Lesson(id: "passing", title: "En Passant", about: "The strangest move", piece: .pawn, steps: [
            play("Black’s pawn goes two steps and lands beside yours. You may take it as if it had gone only one, but only at once. Take it.", "4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 2", line("e5d6"), done: "That was en passant, French for “in passing”."),
        ]),
        Lesson(id: "mates", title: "Simple Mates", about: "How to finish a won game", piece: .queen, steps: [
            play("Two rooks push the king to the edge, row by row. One holds a row, the other gives check. Mate.", "7k/R7/8/8/8/8/8/1R4K1 w - - 0 1", .mate, done: "One rook holds the seventh row, the other mates on the eighth."),
            play("The queen mates close to the king when something guards her. Find the mate.", "3k4/8/3K4/8/8/8/8/6Q1 w - - 0 1", .mate, done: "The king guards the squares in front, the queen does the rest."),
            play("Now a whole one: two rooks against the king. Take your time.", "8/8/8/4k3/8/8/8/R3K2R w - - 0 1", .win, done: "Mate. You can do this in every game now."),
            play("Queen and king against the king. Make his room smaller with the queen, bring your king, and beware of stalemate.", "8/8/8/4k3/8/8/8/3QK3 w - - 0 1", .win, done: "Mate. This ending comes in many games."),
        ]),
    ]
}
