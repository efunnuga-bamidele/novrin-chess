extension Position {
    /// The usual notation: `Nf3`, `exd5`, `O-O`, `e8=Q#`. The move must be legal.
    public func notation(_ m: Move) -> String {
        guard let p = self[m.from] else { return m.text }
        var out = ""
        if isCastling(m) { out = m.to > m.from ? "O-O" : "O-O-O" } else {
            if p.kind == .pawn { if isCapture(m) { out += Squares.name(m.from).prefix(1) } } else {
                out.append(p.kind.letter)
                let others = p.kind == .king ? [] : legalMoves.filter { $0.to == m.to && $0.from != m.from && self[$0.from] == p }
                if !others.isEmpty {
                    let n = Squares.name(m.from)
                    if !others.contains(where: { Squares.file($0.from) == Squares.file(m.from) }) { out += n.prefix(1) }
                    else if !others.contains(where: { Squares.rank($0.from) == Squares.rank(m.from) }) { out += n.suffix(1) }
                    else { out += n }
                }
            }
            if isCapture(m) { out += "x" }
            out += Squares.name(m.to)
            if let k = m.promotion { out += "=\(k.letter)" }
        }
        let next = playing(m)
        return out + (next.isCheck ? next.hasLegalMove ? "+" : "#" : "")
    }

    /// The move spoken in words.
    public func words(_ m: Move, withSide: Bool = true) -> String {
        guard let p = self[m.from] else { return m.text }
        var out: String
        if isCastling(m) { out = m.to > m.from ? "castles short" : "castles long" } else {
            out = "\(p.kind.name) \(Squares.name(m.from)) "
            if isEnPassant(m) { out += "takes pawn, en passant, on " } else if let t = self[m.to] { out += "takes \(t.kind.name) on " } else { out += "to " }
            out += Squares.name(m.to)
            if let k = m.promotion { out += ", becomes a \(k.name)" }
        }
        let next = playing(m)
        return (withSide ? "\(p.side.name): " : "") + out + (next.isCheck ? next.hasLegalMove ? ", check" : ", mate" : next.hasLegalMove ? "" : ", stalemate")
    }

    public enum Reading: Equatable, Sendable { case move(Move), unknown, impossible, unclear }
    /// Reads a move as people and other programs write it: `e4`, `Nf3`, `ngf3`, `exd8Q+`, `0-0`, `e2e4`, `e2-e4`.
    public func read(_ text: some StringProtocol) -> Reading {
        guard text.utf8.count <= 16 else { return .unknown }
        var t = Array(text.filter { !"+#!?.:=()-–x×/ ".contains($0) })
        let plain = String(t).uppercased()
        let all = legalMoves
        if plain == "OO" || plain == "00" || plain == "OOO" || plain == "000" {
            let to = plain.count == 2 ? 2 : -2
            return all.first { isCastling($0) && $0.to - $0.from == to }.map(Reading.move) ?? .impossible
        }
        if t.count > 4, t.suffix(2) == ["e", "p"] { t.removeLast(2) }
        // Two squares, perhaps with a letter in front and behind
        var promotion: Kind?
        if let c = t.last, t.count > 2, !c.isNumber, let k = Kind(letter: Character(c.uppercased())), k != .pawn, k != .king { promotion = k; t.removeLast() }
        guard t.count >= 2, let to = Squares.named(String(t.suffix(2)).lowercased()) else { return .unknown }
        t.removeLast(2)
        /// Moves that fit to what is known, and what that says.
        func fit(_ kind: Kind?, _ rest: ArraySlice<Character>) -> Reading {
            var file: Int?, rank: Int?
            for c in rest {
                if let n = c.wholeNumberValue, c.isASCII, (1...8).contains(n), rank == nil { rank = n - 1 }
                else if let a = c.lowercased().first?.asciiValue, (97...104).contains(a), file == nil, rank == nil { file = Int(a) - 97 }
                else { return .unknown }
            }
            // A pawn on the last row must say what it becomes; other pieces never do
            let found = all.filter { m in
                // `Kg1` is a step of the king, never castling
                !(kind == .king && rest.count < 2 && isCastling(m)) && m.to == to && m.promotion == promotion && (kind == nil || self[m.from]?.kind == kind) && (file == nil || Squares.file(m.from) == file) && (rank == nil || Squares.rank(m.from) == rank)
            }
            return found.count == 1 ? .move(found[0]) : found.isEmpty ? .impossible : .unclear
        }
        guard let c = t.first else { return fit(.pawn, []) }
        // `e2e4` names two squares and no piece
        if t.count == 2 { let r = fit(nil, t[...]); if c.isLowercase, Squares.named(String(t)) != nil { return r } }
        // A capital is a piece. A small `b` is a file first, a bishop when no pawn can do it
        if let k = Kind(letter: c) { return fit(k, t.dropFirst()) }
        let pawn = fit(t.count == 1 ? .pawn : nil, t[...])
        if case .move = pawn { return pawn }
        if let k = Kind(letter: Character(c.uppercased())) { let r = fit(k, t.dropFirst()); return r == .unknown || (c == "b" && r == .impossible) ? pawn : r }
        return pawn
    }
}
