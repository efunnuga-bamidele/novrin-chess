/// The rules a second time, for checking only. A plain list of 64 squares and nothing taken from the app's core: written from the rule book,
/// slow and simple, so the same mistake is unlikely in both. The tests and the puzzle maker use it, the app does not.
public struct PlainChess: Sendable {
    /// Upper case is white. A dot is empty. Square 0 is a8, as FEN is written.
    var squares = [UInt8](repeating: 46, count: 64)
    public var isWhite = true
    /// White short, white long, black short, black long.
    var rights = [false, false, false, false]
    /// The square that was jumped over in the last move.
    var jumped = -1

    public struct Step: Hashable, Sendable {
        var from: Int, to: Int, becomes: UInt8 = 0
        public var text: String {
            func n(_ s: Int) -> String { String(UnicodeScalar(UInt8(97 + s % 8))) + "\(8 - s / 8)" }
            return n(from) + n(to) + (becomes == 0 ? "" : String(UnicodeScalar(becomes | 32)))
        }
    }

    public init(_ fen: String) {
        let parts = fen.split(separator: " ")
        var n = 0
        for c in parts[0].utf8 where c != 47 { if (49...56).contains(c) { n += Int(c) - 48 } else { squares[n] = c; n += 1 } }
        isWhite = parts[1] == "w"
        for (i, c) in "KQkq".enumerated() { rights[i] = parts[2].contains(c) }
        if parts[3] != "-" { let u = Array(parts[3].utf8); jumped = (56 - Int(u[1])) * 8 + Int(u[0]) - 97 }
    }

    private static let straight = [(0, 1), (0, -1), (1, 0), (-1, 0)], slant = [(1, 1), (1, -1), (-1, 1), (-1, -1)]
    private static let jumps = [(1, 2), (2, 1), (-1, 2), (-2, 1), (1, -2), (2, -1), (-1, -2), (-2, -1)]
    private func isOwn(_ p: UInt8, _ white: Bool) -> Bool { p != 46 && (p < 97) == white }

    func isHit(_ s: Int, byWhite: Bool) -> Bool {
        let r = s / 8, f = s % 8
        func at(_ a: Int, _ b: Int) -> UInt8 { (0..<8).contains(a) && (0..<8).contains(b) ? squares[a * 8 + b] : 0 }
        func me(_ c: UInt8) -> UInt8 { byWhite ? c : c | 32 }
        // A white pawn stands one row lower on the board, which is a higher number here
        let d = byWhite ? 1 : -1
        if at(r + d, f - 1) == me(80) || at(r + d, f + 1) == me(80) { return true }
        for (a, b) in Self.jumps where at(r + a, f + b) == me(78) { return true }
        for (a, b) in Self.straight + Self.slant where at(r + a, f + b) == me(75) { return true }
        for (ways, piece) in [(Self.straight, UInt8(82)), (Self.slant, 66)] {
            for (a, b) in ways {
                var x = r + a, y = f + b
                while at(x, y) == 46 { x += a; y += b }
                let p = at(x, y)
                if p == me(piece) || p == me(81) { return true }
            }
        }
        return false
    }
    public func isCheck(_ white: Bool) -> Bool { isHit(squares.firstIndex(of: white ? 75 : 107)!, byWhite: !white) }

    public func played(_ m: Step) -> PlainChess {
        var p = self
        let piece = squares[m.from]
        p.squares[m.from] = 46
        p.squares[m.to] = m.becomes == 0 ? piece : m.becomes
        p.jumped = -1
        if piece | 32 == 112 {
            if m.to == jumped { p.squares[m.to + (isWhite ? 8 : -8)] = 46 }
            if abs(m.from - m.to) == 16 { p.jumped = (m.from + m.to) / 2 }
        }
        if piece | 32 == 107 {
            if m.to - m.from == 2 { p.squares[m.to + 1] = 46; p.squares[m.to - 1] = isWhite ? 82 : 114 }
            if m.from - m.to == 2 { p.squares[m.to - 2] = 46; p.squares[m.to + 1] = isWhite ? 82 : 114 }
        }
        for (s, r) in [(60, [0, 1]), (63, [0]), (56, [1]), (4, [2, 3]), (7, [2]), (0, [3])] where m.from == s || m.to == s { for x in r { p.rights[x] = false } }
        p.isWhite.toggle()
        return p
    }
    public var steps: [Step] {
        var out: [Step] = []
        for s in 0..<64 where isOwn(squares[s], isWhite) {
            let r = s / 8, f = s % 8, kind = squares[s] | 32
            func add(_ to: Int) {
                if kind == 112, to < 8 || to > 55 { for c in "QRBN".utf8 { out.append(Step(from: s, to: to, becomes: isWhite ? c : c | 32)) } } else { out.append(Step(from: s, to: to)) }
            }
            func walk(_ ways: [(Int, Int)], far: Bool) {
                for (a, b) in ways {
                    var x = r + a, y = f + b
                    while (0..<8).contains(x), (0..<8).contains(y) {
                        let t = squares[x * 8 + y]
                        if isOwn(t, isWhite) { break }
                        add(x * 8 + y)
                        if t != 46 || !far { break }
                        x += a; y += b
                    }
                }
            }
            switch kind {
            case 112:
                let d = isWhite ? -8 : 8, home = isWhite ? 6 : 1
                if squares[s + d] == 46 { add(s + d); if r == home, squares[s + 2 * d] == 46 { add(s + 2 * d) } }
                for side in [-1, 1] where (0..<8).contains(f + side) {
                    let t = s + d + side
                    if squares[t] != 46 ? isOwn(squares[t], !isWhite) : t == jumped { add(t) }
                }
            case 110: walk(Self.jumps, far: false)
            case 98: walk(Self.slant, far: true)
            case 114: walk(Self.straight, far: true)
            case 113: walk(Self.straight + Self.slant, far: true)
            default:
                walk(Self.straight + Self.slant, far: false)
                let home = isWhite ? 60 : 4, n = isWhite ? 0 : 2
                if s == home, rights[n] || rights[n + 1], !isHit(home, byWhite: !isWhite) {
                    if rights[n], squares[home + 1] == 46, squares[home + 2] == 46, !isHit(home + 1, byWhite: !isWhite) { add(home + 2) }
                    if rights[n + 1], squares[home - 1] == 46, squares[home - 2] == 46, squares[home - 3] == 46, !isHit(home - 1, byWhite: !isWhite) { add(home - 2) }
                }
            }
        }
        return out.filter { !played($0).isCheck(isWhite) }
    }

    // MARK: Mates, by trying everything

    /// Every move that mates in at most `n` moves whatever the other side does.
    public func mates(in n: Int) -> [Step] { steps.filter { played($0).isLost(in: n - 1) } }
    /// The side to move is mated, or will be in at most `n` further moves of the other side.
    public func isLost(in n: Int) -> Bool {
        let all = steps
        if all.isEmpty { return isCheck(isWhite) }
        if n == 0 { return false }
        return all.allSatisfy { let p = played($0); return p.steps.contains { p.played($0).isLost(in: n - 1) } }
    }

    // MARK: Material, by trying everything to a depth and then all captures

    private static func worth(_ p: UInt8) -> Int { [112: 100, 110: 300, 98: 300, 114: 500, 113: 900][Int(p | 32)] ?? 0 }
    public var material: Int { squares.reduce(0) { $0 + ($1 == 46 ? 0 : ($1 < 97) == isWhite ? Self.worth($1) : -Self.worth($1)) } }
    private static let mated = 100_000

    /// What the side to move can count on, for itself.
    public func value(_ depth: Int, _ low: Int, _ high: Int) -> Int {
        let isInCheck = isCheck(isWhite)
        var low = low, all = steps
        if all.isEmpty { return isInCheck ? -Self.mated - depth : 0 }
        if depth <= 0, !isInCheck {
            let now = material
            if now >= high { return now }
            low = max(low, now)
            all = all.filter { squares[$0.to] != 46 || $0.becomes | 32 == 113 }
        }
        all.sort { (Self.worth(squares[$0.to]) * 16 - Self.worth(squares[$0.from])) > (Self.worth(squares[$1.to]) * 16 - Self.worth(squares[$1.from])) }
        for m in all {
            let v = -played(m).value(max(depth - 1, isInCheck && depth <= 0 ? -6 : 0), -high, -low)
            if v >= high { return v }
            low = max(low, v)
        }
        return low
    }

    /// Moves after which the side to move can count on at least `goal`, looking `depth` half moves ahead and at all captures after that.
    public func winners(_ goal: Int, _ depth: Int) -> [Step] { steps.filter { -played($0).value(depth, -goal, -goal + 1) >= goal } }
}
