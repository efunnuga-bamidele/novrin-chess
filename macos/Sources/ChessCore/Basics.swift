/// A square as a number: a1 is 0, b1 is 1, h8 is 63.
public typealias Square = Int

public enum Side: Int, Codable, Sendable, CaseIterable {
    case white, black
    @inline(__always) public var other: Side { self == .white ? .black : .white }
    public var name: String { self == .white ? "White" : "Black" }
}

public enum Kind: Int, Codable, Sendable, CaseIterable {
    case pawn, knight, bishop, rook, queen, king
    public var name: String { ["pawn", "knight", "bishop", "rook", "queen", "king"][rawValue] }
    /// The letter of the notation; a pawn has `P`, which only FEN uses.
    public var letter: Character { ["P", "N", "B", "R", "Q", "K"][rawValue] }
    public init?(letter: Character) {
        guard let n = ["P", "N", "B", "R", "Q", "K"].firstIndex(of: letter) else { return nil }
        self.init(rawValue: n)
    }
    /// What players count: pawn 1, knight and bishop 3, rook 5, queen 9.
    public var points: Int { [1, 3, 3, 5, 9, 0][rawValue] }
}

public struct Piece: Hashable, Codable, Sendable {
    public let side: Side, kind: Kind
    public init(_ side: Side, _ kind: Kind) { self.side = side; self.kind = kind }
    public var name: String { "\(side.name.lowercased()) \(kind.name)" }
}

public enum Squares {
    @inline(__always) public static func file(_ s: Square) -> Int { s & 7 }
    @inline(__always) public static func rank(_ s: Square) -> Int { s >> 3 }
    @inline(__always) public static func at(_ file: Int, _ rank: Int) -> Square { rank << 3 | file }
    public static func name(_ s: Square) -> String { String(UnicodeScalar(UInt8(97 + file(s)))) + String(rank(s) + 1) }
    public static func isLight(_ s: Square) -> Bool { (file(s) + rank(s)) & 1 == 1 }
    public static func named(_ text: some StringProtocol) -> Square? {
        let u = Array(text.utf8)
        guard u.count == 2, (97...104).contains(u[0]), (49...56).contains(u[1]) else { return nil }
        return at(Int(u[0]) - 97, Int(u[1]) - 49)
    }
}

/// From, to, and what a pawn becomes.
public struct Move: Hashable, Sendable {
    public let raw: UInt16
    @inline(__always) init(raw: UInt16) { self.raw = raw }
    @inline(__always) public init(_ from: Square, _ to: Square, _ promotion: Kind? = nil) { raw = UInt16(from & 63 | (to & 63) << 6 | (promotion?.rawValue ?? 0) << 12) }
    static let none = Move(raw: 0)
    @inline(__always) public var from: Square { Int(raw & 63) }
    @inline(__always) public var to: Square { Int(raw >> 6 & 63) }
    @inline(__always) var promotionNumber: Int { Int(raw >> 12) }
    public var promotion: Kind? { promotionNumber == 0 ? nil : Kind(rawValue: promotionNumber) }
    /// `e2e4`, `e7e8q`.
    public var text: String { Squares.name(from) + Squares.name(to) + (promotion.map { $0.letter.lowercased() } ?? "") }
    public init?(_ text: some StringProtocol) {
        guard (4...5).contains(text.utf8.count), let a = Squares.named(text.prefix(2)), let b = Squares.named(text.dropFirst(2).prefix(2)), a != b else { return nil }
        var kind: Kind?
        if text.utf8.count == 5 {
            guard let k = text.last.flatMap({ $0.uppercased().first }).flatMap(Kind.init(letter:)), k != .pawn, k != .king else { return nil }
            kind = k
        }
        self.init(a, b, kind)
    }
}
extension Move: Codable {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer(), t = try c.decode(String.self)
        guard let m = Move(t) else { throw DecodingError.dataCorruptedError(in: c, debugDescription: "not a move") }
        self = m
    }
    public func encode(to encoder: any Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(text) }
}

/// SplitMix64. The same numbers on every Mac.
public struct Dice: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(_ start: UInt64) { state = start }
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        return Self.mix(state)
    }
    @inline(__always) static func mix(_ n: UInt64) -> UInt64 {
        var z = n
        z = (z ^ z >> 30) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ z >> 27) &* 0x94D0_49BB_1331_11EB
        return z ^ z >> 31
    }
    public mutating func below(_ n: Int) -> Int { Int(next() % UInt64(max(1, n))) }
}
