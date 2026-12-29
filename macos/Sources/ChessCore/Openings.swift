/// A small list of well-known first moves, so that games begin in different ways.
public enum Openings {
    private static let list: [(String, String)] = [
        ("Italian Game", "e4 e5 Nf3 Nc6 Bc4 Bc5 c3 Nf6 d3 d6"), ("Italian Game, Two Knights", "e4 e5 Nf3 Nc6 Bc4 Nf6 d3 Be7 O-O O-O"),
        ("Spanish Game", "e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6 O-O Be7 Re1 b5 Bb3 d6"), ("Spanish Game, Berlin", "e4 e5 Nf3 Nc6 Bb5 Nf6 O-O Nxe4 d4 Nd6"),
        ("Scotch Game", "e4 e5 Nf3 Nc6 d4 exd4 Nxd4 Nf6 Nc3 Bb4"), ("Four Knights Game", "e4 e5 Nf3 Nc6 Nc3 Nf6 Bb5 Bb4 O-O O-O"), ("Vienna Game", "e4 e5 Nc3 Nf6 Bc4 Nc6 d3 Bc5"),
        ("Russian Game", "e4 e5 Nf3 Nf6 Nxe5 d6 Nf3 Nxe4 d4 d5 Bd3"), ("Philidor Defence", "e4 e5 Nf3 d6 d4 Nf6 Nc3 Nbd7 Bc4 Be7"), ("King’s Gambit", "e4 e5 f4 exf4 Nf3 g5 h4 g4 Ne5"),
        ("Sicilian Defence", "e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 a6"), ("Sicilian Defence", "e4 c5 Nf3 Nc6 d4 cxd4 Nxd4 Nf6 Nc3 d6"), ("Sicilian Defence, Dragon", "e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 g6 Be3 Bg7"), ("Sicilian Defence, Closed", "e4 c5 Nc3 Nc6 g3 g6 Bg2 Bg7 d3 d6"),
        ("Sicilian Defence", "e4 c5 c3 Nf6 e5 Nd5 d4 cxd4 Nf3 Nc6"), ("French Defence", "e4 e6 d4 d5 Nc3 Nf6 Bg5 Be7 e5 Nfd7"), ("French Defence, Advance", "e4 e6 d4 d5 e5 c5 c3 Nc6 Nf3 Qb6"), ("French Defence, Exchange", "e4 e6 d4 d5 exd5 exd5 Nf3 Nf6 Bd3 Bd6"),
        ("Caro-Kann Defence", "e4 c6 d4 d5 Nc3 dxe4 Nxe4 Bf5 Ng3 Bg6"), ("Caro-Kann Defence, Advance", "e4 c6 d4 d5 e5 Bf5 Nf3 e6 Be2 Nd7"), ("Scandinavian Defence", "e4 d5 exd5 Qxd5 Nc3 Qa5 d4 Nf6 Nf3 c6"), ("Pirc Defence", "e4 d6 d4 Nf6 Nc3 g6 Nf3 Bg7 Be2 O-O"), ("Alekhine Defence", "e4 Nf6 e5 Nd5 d4 d6 Nf3 Bg4"),
        ("Queen’s Gambit Declined", "d4 d5 c4 e6 Nc3 Nf6 Bg5 Be7 e3 O-O Nf3"), ("Queen’s Gambit Accepted", "d4 d5 c4 dxc4 Nf3 Nf6 e3 e6 Bxc4 c5"), ("Slav Defence", "d4 d5 c4 c6 Nf3 Nf6 Nc3 dxc4 a4 Bf5"), ("London System", "d4 d5 Bf4 Nf6 e3 e6 Nf3 Bd6 Bg3 O-O"), ("London System", "d4 Nf6 Bf4 e6 Nf3 d5 e3 c5 c3 Nc6"),
        ("King’s Indian Defence", "d4 Nf6 c4 g6 Nc3 Bg7 e4 d6 Nf3 O-O Be2 e5"), ("Nimzo-Indian Defence", "d4 Nf6 c4 e6 Nc3 Bb4 e3 O-O Bd3 d5"), ("Queen’s Indian Defence", "d4 Nf6 c4 e6 Nf3 b6 g3 Bb7 Bg2 Be7"), ("Grünfeld Defence", "d4 Nf6 c4 g6 Nc3 d5 cxd5 Nxd5 e4 Nxc3 bxc3 Bg7"), ("Dutch Defence", "d4 f5 g3 Nf6 Bg2 e6 Nf3 Be7 O-O O-O"), ("Benoni Defence", "d4 Nf6 c4 c5 d5 e6 Nc3 exd5 cxd5 d6"),
        ("English Opening", "c4 e5 Nc3 Nf6 Nf3 Nc6 g3 d5 cxd5 Nxd5"), ("English Opening", "c4 c5 Nc3 Nc6 g3 g6 Bg2 Bg7"), ("Réti Opening", "Nf3 d5 g3 Nf6 Bg2 e6 O-O Be7 d3 O-O"), ("Réti Opening", "Nf3 Nf6 c4 e6 g3 d5 Bg2 Be7"),
    ]
    private struct Book: Sendable { var next: [UInt64: [Move]] = [:], names: [UInt64: String] = [:] }
    private static let book: Book = {
        var b = Book()
        for (name, line) in list {
            var p = Position.start
            for w in line.split(separator: " ") {
                guard case .move(let m) = p.read(w) else { preconditionFailure("\(w) in \(name)") }
                b.next[p.key, default: []].append(m)
                p = p.after(m)!
                b.names[p.key] = b.names[p.key].map { shared($0, name) } ?? name
            }
        }
        return b
    }()
    /// What two names have in common, or nothing.
    private static func shared(_ a: String, _ b: String) -> String {
        if a == b { return a }
        let x = a.split(separator: ",")[0..<(a.isEmpty ? 0 : 1)].first ?? "", y = b.split(separator: ",").first ?? ""
        return x == y ? String(x) : ""
    }
    /// Moves often met have a greater chance.
    public static func move(_ p: Position, _ dice: inout Dice) -> Move? { book.next[p.key].map { $0[dice.below($0.count)] } }
    static var count: Int { list.count }
    /// The name of the opening as far as it was followed.
    public static func name(_ g: Game) -> String? {
        guard g.isUsualStart else { return nil }
        return g.positions.prefix(20).reversed().lazy.compactMap { book.names[$0.key] }.first { !$0.isEmpty }
    }
}
