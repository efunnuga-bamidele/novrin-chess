/// 64 squares in one number, a1 in the lowest bit.
typealias Board = UInt64

extension Board {
    @inline(__always) static func one(_ s: Square) -> Board { 1 &<< UInt64(truncatingIfNeeded: s) }
    @inline(__always) func has(_ s: Square) -> Bool { self & .one(s) != 0 }
    @inline(__always) var first: Square { trailingZeroBitCount }
    @inline(__always) mutating func pop() -> Square { let s = trailingZeroBitCount; self &= self &- 1; return s }
    static let fileA: Board = 0x0101_0101_0101_0101, fileH: Board = 0x8080_8080_8080_8080
    static let light: Board = 0x55AA_55AA_55AA_55AA
    @inline(__always) static func rank(_ r: Int) -> Board { 0xFF << UInt64(r * 8) }
}

/// Which squares a piece reaches. Lines are worked out by subtraction on the whole board, rows by a small table.
struct Attacks: @unchecked Sendable {
    let knight, king, file, diagonal, anti: UnsafeMutablePointer<Board>
    /// By side and square: the squares a pawn attacks.
    let pawn: UnsafeMutablePointer<Board>
    /// By file and the six inner squares of the row.
    private let row: UnsafeMutablePointer<UInt8>

    static let shared = Attacks()
    private init() {
        func table() -> UnsafeMutablePointer<Board> { let p = UnsafeMutablePointer<Board>.allocate(capacity: 64); p.initialize(repeating: 0, count: 64); return p }
        knight = table(); king = table(); file = table(); diagonal = table(); anti = table()
        pawn = .allocate(capacity: 128); pawn.initialize(repeating: 0, count: 128)
        row = .allocate(capacity: 512); row.initialize(repeating: 0, count: 512)
        func inside(_ f: Int, _ r: Int) -> Bool { (0..<8).contains(f) && (0..<8).contains(r) }
        for s in 0..<64 {
            let f = Squares.file(s), r = Squares.rank(s)
            for (a, b) in [(1, 2), (2, 1), (2, -1), (1, -2), (-1, -2), (-2, -1), (-2, 1), (-1, 2)] where inside(f + a, r + b) { knight[s] |= .one(Squares.at(f + a, r + b)) }
            for a in -1...1 { for b in -1...1 where (a != 0 || b != 0) && inside(f + a, r + b) { king[s] |= .one(Squares.at(f + a, r + b)) } }
            for a in [-1, 1] {
                if inside(f + a, r + 1) { pawn[s] |= .one(Squares.at(f + a, r + 1)) }
                if inside(f + a, r - 1) { pawn[64 + s] |= .one(Squares.at(f + a, r - 1)) }
            }
            for t in 0..<64 where t != s {
                let g = Squares.file(t), q = Squares.rank(t)
                if g == f { file[s] |= .one(t) }
                if g - f == q - r { diagonal[s] |= .one(t) }
                if g - f == r - q { anti[s] |= .one(t) }
            }
        }
        for f in 0..<8 {
            for inner in 0..<64 {
                let filled = inner << 1
                var reach = 0
                for g in stride(from: f + 1, to: 8, by: 1) { reach |= 1 << g; if filled >> g & 1 == 1 { break } }
                for g in stride(from: f - 1, through: 0, by: -1) { reach |= 1 << g; if filled >> g & 1 == 1 { break } }
                row[inner << 3 | f] = UInt8(reach)
            }
        }
    }
    @inline(__always) private func line(_ s: Square, _ filled: Board, _ mask: Board) -> Board {
        let own = Board.one(s), o = filled & mask
        let up = o &- (own &<< 1), down = (o.byteSwapped &- (own.byteSwapped &<< 1)).byteSwapped
        return (up ^ down) & mask
    }
    @inline(__always) func bishop(_ s: Square, _ filled: Board) -> Board { line(s, filled, diagonal[s]) | line(s, filled, anti[s]) }
    @inline(__always) func rook(_ s: Square, _ filled: Board) -> Board {
        let up = UInt64(truncatingIfNeeded: s & 56)
        let inner = Int(truncatingIfNeeded: (filled &>> (up &+ 1)) & 63)
        return line(s, filled, file[s]) | UInt64(row[inner << 3 | s & 7]) &<< up
    }
}
