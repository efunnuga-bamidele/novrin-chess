/// Everything that counts for the rules at one moment, apart from what was played before.
public struct Position: Sendable {
    /// Six kinds, then white and black.
    var boards = SIMD8<UInt64>(repeating: 0)
    public internal(set) var turn = Side.white
    /// Bits: white short, white long, black short, black long.
    var castling = 0
    /// The square behind a pawn that has just gone two steps, only when it can really be taken there. 64: none.
    var passing = 64
    /// Half moves since a pawn moved or something was taken.
    public internal(set) var quiet = 0
    public internal(set) var number = 1
    public internal(set) var key: UInt64 = 0

    // MARK: Looking

    @inline(__always) func board(_ k: Kind) -> Board { boards[k.rawValue] }
    @inline(__always) func board(_ s: Side) -> Board { boards[6 &+ s.rawValue] }
    @inline(__always) func board(_ s: Side, _ k: Kind) -> Board { boards[6 &+ s.rawValue] & boards[k.rawValue] }
    @inline(__always) var filled: Board { boards[6] | boards[7] }
    @inline(__always) func king(_ s: Side) -> Square { board(s, .king).first }
    /// 0 to 5, or 6 for an empty square.
    @inline(__always) func kindNumber(_ s: Square) -> Int {
        let b = Board.one(s)
        if filled & b == 0 { return 6 }
        if boards[0] & b != 0 { return 0 }
        if boards[1] & b != 0 { return 1 }
        if boards[2] & b != 0 { return 2 }
        if boards[3] & b != 0 { return 3 }
        if boards[4] & b != 0 { return 4 }
        return 5
    }
    public subscript(_ s: Square) -> Piece? {
        guard (0..<64).contains(s), let k = Kind(rawValue: kindNumber(s)) else { return nil }
        return Piece(boards[6].has(s) ? .white : .black, k)
    }
    public func canCastle(_ s: Side, short: Bool) -> Bool { castling >> (s.rawValue * 2 + (short ? 0 : 1)) & 1 == 1 }
    public var enPassant: Square? { passing < 64 ? passing : nil }
    public func count(_ s: Side, _ k: Kind) -> Int { board(s, k).nonzeroBitCount }
    /// What players count, white less black.
    public var points: Int { Kind.allCases.reduce(0) { $0 + $1.points * (count(.white, $1) - count(.black, $1)) } }
    /// The same position for the rule of repetition.
    public func isSame(as p: Position) -> Bool { key == p.key && boards == p.boards && turn == p.turn && castling == p.castling && passing == p.passing }

    // MARK: Attacks

    /// Pieces of both sides that attack the square.
    @inline(__always) func attackers(_ s: Square, _ filled: Board) -> Board {
        let a = Attacks.shared
        return a.pawn[64 + s] & boards[0] & boards[6] | a.pawn[s] & boards[0] & boards[7] | a.knight[s] & boards[1] | a.king[s] & boards[5]
            | a.bishop(s, filled) & (boards[2] | boards[4]) | a.rook(s, filled) & (boards[3] | boards[4])
    }
    @inline(__always) func isAttacked(_ s: Square, by side: Side) -> Bool {
        let a = Attacks.shared, own = board(side)
        if a.pawn[side == .white ? 64 + s : s] & boards[0] & own != 0 { return true }
        if (a.knight[s] & boards[1] | a.king[s] & boards[5]) & own != 0 { return true }
        let f = filled
        return a.bishop(s, f) & (boards[2] | boards[4]) & own != 0 || a.rook(s, f) & (boards[3] | boards[4]) & own != 0
    }
    @inline(__always) var isCheckInside: Bool { isAttacked(king(turn), by: turn.other) }
    public var isCheck: Bool { isCheckInside }
    /// The side that has just moved left its king in check.
    @inline(__always) var isLeftInCheck: Bool { isAttacked(king(turn.other), by: turn) }

    // MARK: Moving

    @inline(__always) private mutating func flip(_ s: Side, _ k: Int, _ at: Square) {
        let b = Board.one(at)
        boards[k] ^= b
        boards[6 &+ s.rawValue] ^= b
        key ^= Keys.shared.piece[(s.rawValue &* 6 &+ k) &* 64 &+ at]
    }
    mutating func put(_ p: Piece, _ at: Square) { flip(p.side, p.kind.rawValue, at) }
    /// The position after a move that must be at least possible for the piece.
    @inline(__always) func playing(_ m: Move) -> Position {
        var p = self
        let from = m.from, to = m.to, us = turn, them = us.other, kind = kindNumber(from), taken = kindNumber(to)
        let keys = Keys.shared
        if passing < 64 { p.key ^= keys.passing[passing & 7]; p.passing = 64 }
        p.quiet &+= 1
        if taken < 6 { p.flip(them, taken, to); p.quiet = 0 }
        p.flip(us, kind, from)
        p.flip(us, m.promotionNumber == 0 ? kind : m.promotionNumber, to)
        if kind == 0 {
            p.quiet = 0
            if to == passing { p.flip(them, 0, to ^ 8) }
        } else if kind == 5, abs(from &- to) == 2 {
            // Castling
            let isShort = to > from
            p.flip(us, 3, isShort ? to &+ 1 : to &- 2)
            p.flip(us, 3, isShort ? to &- 1 : to &+ 1)
        }
        if castling != 0 {
            let left = castling & keys.keeps[from] & keys.keeps[to]
            if left != castling { p.key ^= keys.castling[castling] ^ keys.castling[left]; p.castling = left }
        }
        if us == .black { p.number &+= 1 }
        p.turn = them
        p.key ^= keys.turn
        if kind == 0, abs(from &- to) == 16 { p.setPassing((from &+ to) >> 1) }
        return p
    }
    /// Notes the square only when a pawn of the side to move can legally take there.
    mutating func setPassing(_ s: Square) {
        var takers = Attacks.shared.pawn[(turn == .white ? 64 : 0) + s] & board(turn, .pawn)
        while takers != 0 {
            let from = takers.pop()
            var p = self
            p.flip(turn, 0, from); p.flip(turn, 0, s); p.flip(turn.other, 0, s ^ 8)
            if !p.isAttacked(p.king(turn), by: turn.other) {
                passing = s
                key ^= Keys.shared.passing[s & 7]
                return
            }
        }
    }
    /// The other side moves, nothing else changes. Only for the search.
    @inline(__always) func passed() -> Position {
        var p = self
        if passing < 64 { p.key ^= Keys.shared.passing[passing & 7]; p.passing = 64 }
        p.turn = turn.other
        p.key ^= Keys.shared.turn
        p.quiet &+= 1
        return p
    }

    // MARK: All moves

    static let most = 512
    /// Moves that may still leave the own king in check. Returns how many were written. `isLoud`: only captures and promotions to a queen.
    @inline(__always) func moves(into list: UnsafeMutablePointer<Move>, isLoud: Bool = false) -> Int {
        var n = 0
        let a = Attacks.shared, us = turn, own = board(us), other = board(us.other), all = own | other, free = ~all
        @inline(__always) func add(_ from: Square, _ to: Board) { var t = to; while t != 0 { list[n] = Move(from, t.pop()); n &+= 1 } }
        let goal = isLoud ? other : ~own
        // Pawns
        let pawns = board(us, .pawn), up = us == .white ? 8 : -8, last = Board.rank(us == .white ? 7 : 0)
        @inline(__always) func addPawns(_ to: Board, _ step: Int) {
            var t = to & ~last
            while t != 0 { let s = t.pop(); list[n] = Move(s &- step, s); n &+= 1 }
            t = to & last
            while t != 0 {
                let s = t.pop()
                list[n] = Move(s &- step, s, .queen); n &+= 1
                if !isLoud { for k in [Kind.knight, .rook, .bishop] { list[n] = Move(s &- step, s, k); n &+= 1 } }
            }
        }
        let steps = (us == .white ? pawns &<< 8 : pawns &>> 8) & free
        addPawns(isLoud ? steps & last : steps, up)
        if !isLoud {
            var two = us == .white ? (steps & Board.rank(2)) &<< 8 & free : (steps & Board.rank(5)) &>> 8 & free
            while two != 0 { let s = two.pop(); list[n] = Move(s &- 2 &* up, s); n &+= 1 }
        }
        let left = (us == .white ? pawns &<< 7 : pawns &>> 9) & ~Board.fileH, right = (us == .white ? pawns &<< 9 : pawns &>> 7) & ~Board.fileA
        addPawns(left & other, up &- 1)
        addPawns(right & other, up &+ 1)
        if passing < 64 {
            var t = a.pawn[(us == .white ? 64 : 0) &+ passing] & pawns
            while t != 0 { list[n] = Move(t.pop(), passing); n &+= 1 }
        }
        // Pieces
        var b = board(us, .knight)
        while b != 0 { let s = b.pop(); add(s, a.knight[s] & goal) }
        b = own & (boards[2] | boards[4])
        while b != 0 { let s = b.pop(); add(s, a.bishop(s, all) & goal) }
        b = own & (boards[3] | boards[4])
        while b != 0 { let s = b.pop(); add(s, a.rook(s, all) & goal) }
        let k = king(us)
        add(k, a.king[k] & goal)
        if !isLoud, castling != 0 {
            let shift = us.rawValue * 2, home = us == .white ? 4 : 60, them = us.other
            if castling >> shift & 1 == 1, all & (.one(home + 1) | .one(home + 2)) == 0, !isAttacked(home, by: them), !isAttacked(home + 1, by: them) { list[n] = Move(home, home + 2); n &+= 1 }
            if castling >> shift & 2 == 2, all & (.one(home - 1) | .one(home - 2) | .one(home - 3)) == 0, !isAttacked(home, by: them), !isAttacked(home - 1, by: them) { list[n] = Move(home, home - 2); n &+= 1 }
        }
        return n
    }
    public var legalMoves: [Move] {
        withUnsafeTemporaryAllocation(of: Move.self, capacity: Self.most) { b in
            let list = b.baseAddress!, n = moves(into: list)
            return (0..<n).compactMap { playing(list[$0]).isLeftInCheck ? nil : list[$0] }
        }
    }
    public func legalMoves(from s: Square) -> [Move] { legalMoves.filter { $0.from == s } }
    public func isLegal(_ m: Move) -> Bool { legalMoves.contains(m) }
    public var hasLegalMove: Bool {
        withUnsafeTemporaryAllocation(of: Move.self, capacity: Self.most) { b in
            let list = b.baseAddress!, n = moves(into: list)
            for i in 0..<n where !playing(list[i]).isLeftInCheck { return true }
            return false
        }
    }
    public var isMate: Bool { isCheck && !hasLegalMove }
    public var isStalemate: Bool { !isCheck && !hasLegalMove }
    /// Nil when the move is not legal.
    public func after(_ m: Move) -> Position? { isLegal(m) ? playing(m) : nil }
    public func isCapture(_ m: Move) -> Bool { kindNumber(m.to) < 6 || isEnPassant(m) }
    public func isEnPassant(_ m: Move) -> Bool { m.to == passing && kindNumber(m.from) == 0 }
    public func isCastling(_ m: Move) -> Bool { kindNumber(m.from) == 5 && abs(m.from - m.to) == 2 }

    // MARK: Material

    /// Nobody can ever mate: king against king, at most one knight more, or only bishops on squares of one colour.
    public var hasTooFewPieces: Bool {
        if boards[0] | boards[3] | boards[4] != 0 { return false }
        if boards[1] != 0 { return boards[2] == 0 && boards[1].nonzeroBitCount == 1 }
        return boards[2] & .light == 0 || boards[2] & ~.light == 0
    }
    /// Whether this side could still mate if the other one helped. Counts when the other side has run out of time.
    public func couldMate(_ s: Side) -> Bool {
        let own = board(s), other = board(s.other)
        if own & (boards[0] | boards[3] | boards[4]) != 0 { return true }
        let knights = own & boards[1], bishops = own & boards[2]
        if knights != 0 {
            // With one knight alone something of the other side must stand in its king's way; a queen cannot, it could always take or cover
            return (knights | bishops).nonzeroBitCount > 1 || other & (boards[0] | boards[1] | boards[2] | boards[3]) != 0
        }
        guard bishops != 0 else { return false }
        return bishops & .light != 0 && bishops & ~.light != 0 || other & (boards[0] | boards[1]) != 0 || other & boards[2] & (bishops & .light != 0 ? ~.light : .light) != 0
    }

    /// Counts all positions `depth` half moves on. Known numbers exist for some positions, which shows that the rules are right.
    public func perft(_ depth: Int) -> Int {
        if depth == 0 { return 1 }
        return withUnsafeTemporaryAllocation(of: Move.self, capacity: Self.most) { b in
            let list = b.baseAddress!, n = moves(into: list)
            var sum = 0
            for i in 0..<n {
                let p = playing(list[i])
                if !p.isLeftInCheck { sum += depth == 1 ? 1 : p.perft(depth - 1) }
            }
            return sum
        }
    }
    /// The key worked out from nothing, to check the one that is carried along.
    var freshKey: UInt64 {
        let k = Keys.shared
        var out = k.castling[castling] ^ (turn == .black ? k.turn : 0) ^ (passing < 64 ? k.passing[passing & 7] : 0)
        for s in 0..<64 { if let p = self[s] { out ^= k.piece[(p.side.rawValue * 6 + p.kind.rawValue) * 64 + s] } }
        return out
    }
}
extension Position: Equatable {
    public static func == (a: Position, b: Position) -> Bool { a.isSame(as: b) && a.quiet == b.quiet && a.number == b.number }
}

/// Fixed random numbers that together give each position its key.
struct Keys: @unchecked Sendable {
    let piece, castling, passing: UnsafeMutablePointer<UInt64>
    let turn: UInt64
    /// Which castling rights stay when something moves from or to a square.
    let keeps: UnsafeMutablePointer<Int>
    static let shared = Keys()
    private init() {
        var dice = Dice(0x4E6F_7672_696E)
        func table(_ n: Int) -> UnsafeMutablePointer<UInt64> { let p = UnsafeMutablePointer<UInt64>.allocate(capacity: n); for i in 0..<n { p[i] = dice.next() }; return p }
        piece = table(768); castling = table(16); passing = table(8)
        castling[0] = 0
        turn = dice.next()
        keeps = .allocate(capacity: 64)
        keeps.initialize(repeating: 15, count: 64)
        keeps[4] = 12; keeps[7] = 14; keeps[0] = 13; keeps[60] = 3; keeps[63] = 11; keeps[56] = 7
    }
}
