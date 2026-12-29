import Foundation

/// How good a position is, in hundredths of a pawn, for the side to move. Own numbers, made by formulas.
/// Everything has two values, one for the opening and one for the ending, blended by the pieces that are left.
enum Evaluation {
    static let worth = [100, 325, 340, 500, 980, 0]

    struct Tables: @unchecked Sendable {
        /// By side, kind and square: opening in the first, ending in the second. Worth of the piece included.
        let early, late: UnsafeMutablePointer<Int32>
        /// By side and square: squares in front on the own and the neighbour files.
        let ahead: UnsafeMutablePointer<Board>
        let near: UnsafeMutablePointer<Board>
        static let shared = Tables()
        private init() {
            early = .allocate(capacity: 768); late = .allocate(capacity: 768)
            ahead = .allocate(capacity: 128); near = .allocate(capacity: 128)
            for s in 0..<64 {
                let f = s & 7, r = s >> 3
                /// 0 at the edge, 3 in the middle.
                let cf = min(f, 7 - f), cr = min(r, 7 - r), middle = cf + cr
                func values(_ k: Kind) -> (Int, Int) {
                    switch k {
                    case .pawn:
                        let step = [0, 0, 4, 10, 18, 34, 60, 0][r], end = [0, 4, 8, 18, 36, 66, 105, 0][r]
                        let heart = cf == 3 ? [0, -14, 6, 20, 24, 18, 10, 0][r] : cf == 2 ? [0, -4, 4, 9, 12, 10, 5, 0][r] : 0
                        return (82 + step / 2 + heart, 108 + end / 2 - (cf == 0 ? 4 : 0))
                    case .knight: return (302 + 9 * middle - (r == 0 ? 14 : 0) + (r >= 3 && r <= 5 && cf >= 2 ? 10 : 0), 298 + 8 * middle)
                    case .bishop: return (322 + 5 * middle - (r == 0 ? 12 : 0) + (f == r || f == 7 - r ? 6 : 0), 318 + 4 * middle)
                    case .rook: return (478 + 4 * cf + (r == 6 ? 18 : 0), 528 + (r == 6 ? 14 : 0) + (r > 3 ? 5 : 0))
                    case .queen: return (985 + 2 * middle - (r > 1 && r < 5 ? 4 : 0), 958 + 7 * middle)
                    case .king:
                        let home = r == 0 ? [22, 34, 14, -12, -4, -10, 36, 24][f] : -14 - 18 * min(r, 4) - 5 * cf
                        return (home, 13 * middle - 32)
                    }
                }
                for k in Kind.allCases {
                    let (a, b) = values(k)
                    early[k.rawValue * 64 + s] = Int32(a); late[k.rawValue * 64 + s] = Int32(b)
                    early[(6 + k.rawValue) * 64 + (s ^ 56)] = Int32(a); late[(6 + k.rawValue) * 64 + (s ^ 56)] = Int32(b)
                }
                var w: Board = 0, b: Board = 0
                for t in 0..<64 where abs((t & 7) - f) <= 1 { if t >> 3 > r { w |= .one(t) }; if t >> 3 < r { b |= .one(t) } }
                ahead[s] = w; ahead[64 + s] = b
                // Around the king, and one row further to the front
                let k = Attacks.shared.king[s] | .one(s)
                near[s] = k | k << 8; near[64 + s] = k | k >> 8
            }
        }
    }
    private static func files(_ s: Square) -> Board { .fileA << UInt64(s & 7) }
    private static func neighbours(_ s: Square) -> Board { let f = files(s); return (f & ~Board.fileA) >> 1 | (f & ~Board.fileH) << 1 }
    private static func far(_ a: Square, _ b: Square) -> Int { max(abs((a & 7) - (b & 7)), abs((a >> 3) - (b >> 3))) }

    static func value(_ p: UnsafePointer<Position>) -> Int {
        let t = Tables.shared, a = Attacks.shared, boards = p.pointee.boards, all = boards[6] | boards[7]
        var early = 0, late = 0, phase = 0
        let whitePawns = boards[0] & boards[6], blackPawns = boards[0] & boards[7]
        // Squares that pawns attack
        let guardedW = (whitePawns & ~Board.fileA) &<< 7 | (whitePawns & ~Board.fileH) &<< 9, guardedB = (blackPawns & ~Board.fileH) &>> 7 | (blackPawns & ~Board.fileA) &>> 9
        let kings = (((boards[5] & boards[6]).first), (boards[5] & boards[7]).first)

        for side in 0..<2 {
            let own = boards[6 &+ side], other = boards[7 &- side], sign = side == 0 ? 1 : -1, base = side &* 384
            let ownPawns = side == 0 ? whitePawns : blackPawns, otherPawns = side == 0 ? blackPawns : whitePawns
            let hit = side == 0 ? guardedB : guardedW, guarded = side == 0 ? guardedW : guardedB
            let ownKing = side == 0 ? kings.0 : kings.1, otherKing = side == 0 ? kings.1 : kings.0
            let zone = t.near[(1 &- side) &* 64 &+ otherKing], free = ~own & ~hit
            var e = 0, l = 0, danger = 0, hunters = 0

            var b = ownPawns
            while b != 0 {
                let s = b.pop()
                e &+= Int(t.early[base &+ s]); l &+= Int(t.late[base &+ s])
                let rank = side == 0 ? s >> 3 : 7 &- s >> 3, line = files(s), front = t.ahead[side &* 64 &+ s]
                if front & line & ownPawns != 0 { e &-= 9; l &-= 20 }
                if neighbours(s) & ownPawns == 0 { e &-= 11; l &-= 13 } else if guarded.has(s) { e &+= 5; l &+= 4 }
                if front & otherPawns == 0 {
                    // Passed: nobody can stop it but pieces
                    let r = max(0, rank &- 1)
                    var bonus = r &* r &* 6 &+ 8
                    let next = side == 0 ? s &+ 8 : s &- 8
                    if all.has(next) { bonus = bonus &* 3 / 5 }
                    l &+= bonus &+ (far(otherKing, next) &* 5 &- far(ownKing, next) &* 2) &* r / 2
                    e &+= bonus / 3
                    if other & ~boards[0] & ~boards[5] == 0 {
                        // Only the king could catch it
                        let goal = side == 0 ? 56 &+ (s & 7) : s & 7, steps = min(5, 7 &- rank), tempo = p.pointee.turn.rawValue == side ? 0 : 1
                        if far(otherKing, goal) &- tempo > steps, front & line & all == 0 { l &+= 420 }
                    }
                }
            }
            b = own & boards[1]
            while b != 0 {
                let s = b.pop(), reach = a.knight[s]
                e &+= Int(t.early[base &+ 64 &+ s]); l &+= Int(t.late[base &+ 64 &+ s]); phase &+= 1
                let n = (reach & free).nonzeroBitCount &- 4
                e &+= n &* 5; l &+= n &* 4
                if hit.has(s) { e &-= 34; l &-= 28 } else if guarded.has(s) { e &+= 7; l &+= 5 }
                let z = (reach & zone).nonzeroBitCount
                if z > 0 { hunters &+= 1; danger &+= 6 &+ 4 &* z }
            }
            b = own & boards[2]
            if b & .light != 0, b & ~.light != 0 { e &+= 26; l &+= 46 }
            while b != 0 {
                let s = b.pop(), reach = a.bishop(s, all & ~(own & boards[4]))
                e &+= Int(t.early[base &+ 128 &+ s]); l &+= Int(t.late[base &+ 128 &+ s]); phase &+= 1
                let n = (reach & free).nonzeroBitCount &- 6
                e &+= n &* 5; l &+= n &* 5
                if hit.has(s) { e &-= 34; l &-= 28 }
                let z = (reach & zone).nonzeroBitCount
                if z > 0 { hunters &+= 1; danger &+= 5 &+ 4 &* z }
            }
            b = own & boards[3]
            while b != 0 {
                let s = b.pop(), reach = a.rook(s, all & ~(own & (boards[3] | boards[4]))), line = files(s)
                e &+= Int(t.early[base &+ 192 &+ s]); l &+= Int(t.late[base &+ 192 &+ s]); phase &+= 2
                let n = (reach & free).nonzeroBitCount &- 7
                e &+= n &* 3; l &+= n &* 5
                if line & ownPawns == 0 { let isOpen = line & otherPawns == 0; e &+= isOpen ? 26 : 12; l &+= isOpen ? 10 : 7 }
                if hit.has(s) { e &-= 46; l &-= 36 }
                let z = (reach & zone).nonzeroBitCount
                if z > 0 { hunters &+= 1; danger &+= 8 &+ 5 &* z }
            }
            b = own & boards[4]
            while b != 0 {
                let s = b.pop(), reach = a.bishop(s, all) | a.rook(s, all)
                e &+= Int(t.early[base &+ 256 &+ s]); l &+= Int(t.late[base &+ 256 &+ s]); phase &+= 4
                let n = (reach & free).nonzeroBitCount &- 12
                e &+= n &* 2; l &+= n &* 4
                if hit.has(s) { e &-= 60; l &-= 50 }
                let z = (reach & zone).nonzeroBitCount
                if z > 0 { hunters &+= 1; danger &+= 14 &+ 7 &* z }
            }
            e &+= Int(t.early[base &+ 320 &+ ownKing]); l &+= Int(t.late[base &+ 320 &+ ownKing])
            // Pawns before the own king
            let shield = t.near[side &* 64 &+ ownKing] & t.ahead[side &* 64 &+ ownKing] & ownPawns
            if ownKing & 7 < 3 || ownKing & 7 > 4 { e &+= min(3, shield.nonzeroBitCount) &* 13 &- 26 } else { e &-= 12 }
            for f in max(0, (ownKing & 7) &- 1)...min(7, (ownKing & 7) &+ 1) where files(f) & ownPawns == 0 { e &-= files(f) & otherPawns == 0 ? 22 : 10 }
            // An attack counts when several take part, best with the queen
            if hunters > 1 {
                if own & boards[4] == 0 { danger /= 3 }
                let d = danger &* (hunters &+ 1) / 3
                e &+= min(420, d &* d / 90); l &+= min(90, d / 5)
            }
            early &+= sign &* e; late &+= sign &* l
        }
        phase = min(24, phase)
        var v = (early &* phase &+ late &* (24 &- phase)) / 24

        // Endings that the count alone judges wrongly
        let strong = v > 0 ? 0 : 1, own = boards[6 &+ strong], weak = boards[7 &- strong]
        if own & boards[0] == 0 {
            func force(_ s: Board) -> Int { (s & (boards[1] | boards[2])).nonzeroBitCount &* 330 &+ (s & boards[3]).nonzeroBitCount &* 500 &+ (s & boards[4]).nonzeroBitCount &* 950 }
            let mine = force(own), theirs = force(weak)
            if mine &- theirs < 400 || (mine == 660 && own & boards[1] == own & ~boards[5]) { v /= 8 } else if weak & boards[0] == 0 || theirs == 0 {
                // Drive the king to the edge and come near. With bishop and knight only two corners do
                let k = strong == 0 ? kings.1 : kings.0, m = strong == 0 ? kings.0 : kings.1, f = k & 7, r = k >> 3
                var push = (6 &- min(f, 7 &- f) &- min(r, 7 &- r)) &* 14
                if own & boards[2] != 0, own & boards[1] != 0, own & (boards[3] | boards[4]) == 0 {
                    let isLight = own & boards[2] & .light != 0
                    push = (7 &- min(far(k, isLight ? 7 : 0), far(k, isLight ? 56 : 63))) &* 24 &+ push / 3
                }
                push &+= (7 &- far(k, m)) &* 9
                v &+= strong == 0 ? push : -push
            }
        } else if phase <= 2, boards[2] & boards[6] != 0, boards[2] & boards[7] != 0, boards[1] | boards[3] | boards[4] == 0, (boards[2] & .light).nonzeroBitCount == 1 { v = v / 2 }
        // The nearer to fifty moves, the less it is worth
        let quiet = p.pointee.quiet
        if quiet > 20 { v = v &* (120 &- quiet) / 100 }
        return (p.pointee.turn == .white ? v : -v) &+ 11
    }

    /// What a capture brings when both sides go on taking on that square with their least piece first.
    static func exchange(_ p: UnsafePointer<Position>, _ m: Move) -> Int {
        let to = m.to, boards = p.pointee.boards, a = Attacks.shared
        var all = p.pointee.filled, side = p.pointee.turn.rawValue, kind = p.pointee.kindNumber(m.from)
        let taken = p.pointee.kindNumber(to)
        return withUnsafeTemporaryAllocation(of: Int.self, capacity: 40) { gain in
            var n = 0
            gain[0] = taken < 6 ? worth[taken] : 0
            if kind == 0, to == p.pointee.passing { gain[0] = worth[0]; all ^= .one(to ^ 8) }
            if m.promotionNumber != 0 { gain[0] &+= worth[m.promotionNumber] &- worth[0]; kind = m.promotionNumber }
            all ^= .one(m.from)
            let slant = boards[2] | boards[4], straight = boards[3] | boards[4]
            var hitters = p.pointee.attackers(to, all) & all
            while n < 38 {
                side = 1 &- side
                let mine = hitters & boards[6 &+ side]
                if mine == 0 { break }
                var k = 0
                while mine & boards[k] == 0 { k &+= 1 }
                // The king cannot take what is still guarded
                if k == 5, hitters & boards[7 &- side] != 0 { break }
                n &+= 1
                gain[n] = (kind == 5 ? 20_000 : worth[kind]) &- gain[n &- 1]
                kind = k
                let from = mine & boards[k]
                all ^= from & (0 &- from)
                if k == 0 || k == 2 || k == 4 { hitters |= a.bishop(to, all) & slant }
                if k == 3 || k == 4 { hitters |= a.rook(to, all) & straight }
                hitters &= all
            }
            while n > 0 { gain[n &- 1] = -max(-gain[n &- 1], gain[n]); n &-= 1 }
            return gain[0]
        }
    }
}
