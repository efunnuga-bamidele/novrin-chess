/// Why a position or a text is not taken, in plain words.
public struct Refusal: Error, Equatable, Sendable {
    public let text: String
    public init(_ text: String) { self.text = text }
}

extension Position {
    public static let start = try! Position(fen: "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")

    /// From pieces on squares. Checks that chess can be played from here.
    public init(_ pieces: [Square: Piece], turn: Side, castling rights: Set<Character> = [], passing: Square? = nil, quiet: Int = 0, number: Int = 1) throws(Refusal) {
        self.init()
        for (s, p) in pieces where (0..<64).contains(s) { put(p, s) }
        self.turn = turn
        for s in Side.allCases {
            switch count(s, .king) {
            case 0: throw Refusal("\(s.name) has no king.")
            case 1: break
            default: throw Refusal("\(s.name) has more than one king.")
            }
            if board(s).nonzeroBitCount > 16 { throw Refusal("\(s.name) has more than 16 pieces.") }
            if count(s, .pawn) > 8 { throw Refusal("\(s.name) has more than 8 pawns.") }
        }
        if boards[0] & (.rank(0) | .rank(7)) != 0 { throw Refusal("A pawn cannot stand on the first or last row.") }
        if Attacks.shared.king[king(.white)].has(king(.black)) { throw Refusal("The kings stand next to each other.") }
        if isLeftInCheck { throw Refusal("\(turn.name) is to move, but could take the king.") }
        // Rights only with king and rook at home
        for (n, (letter, side, rook)) in [("K", Side.white, 7), ("Q", .white, 0), ("k", .black, 63), ("q", .black, 56)].enumerated() as EnumeratedSequence<[(Character, Side, Int)]> {
            if rights.contains(letter), king(side) == (side == .white ? 4 : 60), board(side, .rook).has(rook) { castling |= 1 << n }
        }
        self.quiet = min(max(quiet, 0), 100)
        self.number = min(max(number, 1), 9_999)
        key = freshKey
        if let s = passing, Squares.rank(s) == (turn == .white ? 5 : 2), !filled.has(s), !filled.has(s ^ 8 ^ 16), board(turn.other, .pawn).has(s ^ 8) { setPassing(s) }
    }

    public init(fen: String) throws(Refusal) {
        guard fen.utf8.count <= 200 else { throw Refusal("This text is too long for a position.") }
        let parts = fen.split(whereSeparator: \.isWhitespace)
        guard parts.count >= 1, parts.count <= 6 else { throw Refusal("This is not a position in FEN.") }
        let rows = parts[0].split(separator: "/", omittingEmptySubsequences: false)
        guard rows.count == 8 else { throw Refusal("A position in FEN has 8 rows; this one has \(rows.count).") }
        var pieces: [Square: Piece] = [:]
        for (i, row) in rows.enumerated() {
            var file = 0
            for c in row {
                if let n = c.wholeNumberValue, c.isASCII, (1...8).contains(n) { file += n } else {
                    guard c.isASCII, let k = Kind(letter: Character(c.uppercased())) else { throw Refusal("“\(c)” is not a piece in FEN.") }
                    if file < 8 { pieces[Squares.at(file, 7 - i)] = Piece(c.isUppercase ? .white : .black, k) }
                    file += 1
                }
                if file > 8 { break }
            }
            guard file == 8 else { throw Refusal("Row \(8 - i) does not have 8 squares.") }
        }
        var side = Side.white
        if parts.count > 1 {
            switch parts[1] {
            case "w": side = .white
            case "b": side = .black
            default: throw Refusal("It does not say who is to move.")
            }
        }
        var rights: Set<Character> = [], passing: Square?
        if parts.count > 2, parts[2] != "-" {
            rights = Set(parts[2])
            guard rights.isSubset(of: ["K", "Q", "k", "q"]) else { throw Refusal("The castling rights “\(parts[2])” are not known.") }
        }
        if parts.count > 3, parts[3] != "-" {
            guard let s = Squares.named(parts[3]) else { throw Refusal("“\(parts[3])” is not a square.") }
            passing = s
        }
        var counts = [0, 1]
        for i in 0..<2 where parts.count > 4 + i {
            guard let n = Int(parts[4 + i]), n >= 0 else { throw Refusal("“\(parts[4 + i])” is not a number.") }
            counts[i] = n
        }
        try self.init(pieces, turn: side, castling: rights, passing: passing, quiet: counts[0], number: counts[1])
    }

    public var fen: String {
        var out = ""
        for r in (0..<8).reversed() {
            var free = 0
            for f in 0..<8 {
                if let p = self[Squares.at(f, r)] {
                    if free > 0 { out += "\(free)"; free = 0 }
                    out += p.side == .white ? String(p.kind.letter) : p.kind.letter.lowercased()
                } else { free += 1 }
            }
            if free > 0 { out += "\(free)" }
            if r > 0 { out += "/" }
        }
        let rights = zip("KQkq", 0..<4).filter { castling >> $0.1 & 1 == 1 }.map { String($0.0) }.joined()
        return out + (turn == .white ? " w " : " b ") + (rights.isEmpty ? "-" : rights) + " " + (enPassant.map(Squares.name) ?? "-") + " \(quiet) \(number)"
    }
    /// All pieces with their squares.
    public var pieces: [Square: Piece] { (0..<64).reduce(into: [:]) { $0[$1] = self[$1] } }
}
