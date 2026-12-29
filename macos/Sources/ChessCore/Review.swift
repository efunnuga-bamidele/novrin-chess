import Foundation

/// What the engine thought of every position of a game.
public struct Review: Codable, Equatable, Sendable {
    /// Seen from White, one for each position looked at so far.
    public private(set) var scores: [Int] = []
    /// The best move there, and how it goes on.
    public private(set) var lines: [[Move]] = []
    public static let nodes = 200_000
    static let longestLine = 8

    init() {}
    public func isDone(for g: Game) -> Bool { scores.count == g.positions.count }
    func isSound(for g: Game) -> Bool {
        guard scores.count == lines.count, scores.count <= g.positions.count, scores.allSatisfy({ abs($0) <= Engine.limit }) else { return false }
        for (n, l) in lines.enumerated() {
            var p = g.positions[n]
            for m in l { guard let next = p.after(m) else { return false }; p = next }
        }
        return true
    }

    /// Looks at all positions that were not looked at yet. `progress` gets the review so far after each. Ends early when it is stopped.
    public static func make(for g: Game, engine: Engine, stop: Stop, nodes: Int = nodes, progress: (Review) -> Void = { _ in }) -> Review {
        var r = g.review ?? Review()
        if r.scores.count > g.positions.count { r = Review() }
        engine.forget()
        while r.scores.count < g.positions.count, !stop.isSet {
            let n = r.scores.count, p = g.positions[n]
            var f = engine.search(p, past: g.past(n), limit: Limit(nodes: nodes, depth: 30), stop: stop)
            if stop.isSet { break }
            // The end by a rule that the position alone does not show
            if n == g.positions.count - 1, let e = g.result?.ending, [.repetition, .fifty, .material].contains(e) { f = Finding() }
            r.scores.append(p.turn == .white ? f.score : -f.score)
            r.lines.append(p.hasLegalMove ? Array(f.line.prefix(longestLine)) : [])
            progress(r)
        }
        return r
    }

    /// Chance to win, 0 to 1, from hundredths of a pawn.
    public static func chance(_ score: Int) -> Double {
        if Engine.mate(score) != nil { return score > 0 ? 1 : 0 }
        return 1 / (1 + pow(10, -Double(score) / 400))
    }
    /// For White, before the first move and after each.
    public var curve: [Double] { scores.map(Self.chance) }
    /// `+1.3`, `−0.4`, `Mate in 3`, seen from White.
    public static func words(_ score: Int) -> String {
        if let m = Engine.mate(score) { return m == 0 ? "Mate" : "\(m > 0 ? "White" : "Black") mates in \(abs(m))" }
        return (score > 0 ? "+" : score < 0 ? "−" : "") + String(format: "%.1f", Double(abs(score)) / 100)
    }

    public enum Weight: Int, Sendable, Comparable {
        case inaccuracy, mistake, blunder
        public static func < (a: Weight, b: Weight) -> Bool { a.rawValue < b.rawValue }
        public var name: String { ["Inaccuracy", "Mistake", "Blunder"][rawValue] }
        public var sign: String { ["?!", "?", "??"][rawValue] }
    }
    public struct Mistake: Sendable, Equatable, Identifiable {
        /// Which half move.
        public let step: Int, side: Side, weight: Weight, loss: Double
        public let better: Move, reason: String?
        public var id: Int { step }
    }
    /// In the order of the game.
    public func mistakes(in g: Game) -> [Mistake] {
        (0..<max(0, min(scores.count - 1, g.steps.count))).compactMap { n in
            let p = g.positions[n], m = g.steps[n].move, sign = p.turn == .white ? 1 : -1
            guard let better = lines[n].first, better != m else { return nil }
            let before = Self.chance(sign * scores[n]), after = Self.chance(sign * scores[n + 1]), loss = before - after
            guard loss >= 0.1 else { return nil }
            return Mistake(step: n, side: p.turn, weight: loss >= 0.3 ? .blunder : loss >= 0.2 ? .mistake : .inaccuracy, loss: loss, better: better,
                           reason: Reason.words(p, played: m, best: lines[n], before: sign * scores[n], answer: lines[n + 1], after: sign * scores[n + 1]))
        }
    }
}

/// Why a move was bad, only when it can be shown.
public enum Reason {
    /// `before` and `after` are seen from the side that moved; `best` and `answer` are the best lines there.
    public static func words(_ p: Position, played m: Move, best: [Move], before: Int, answer: [Move], after: Int) -> String? {
        guard let q = p.after(m) else { return nil }
        let us = p.turn, them = us.other
        if q.isStalemate { return before > 200 ? "This is stalemate: \(them.name) has no legal move, so the game is a draw." : nil }
        // Mate that comes now
        if let k = Engine.mate(after), k < 0, let a = answer.first, Engine.mate(before).map({ $0 > 0 }) ?? true, ends(q, answer, -k) {
            return k == -1 ? "Now \(them.name) mates at once with \(q.notation(a))." : "Now \(them.name) can force mate in \(-k) moves, beginning with \(q.notation(a))."
        }
        // Mate that was there
        if let k = Engine.mate(before), k > 0, Engine.mate(after).map({ $0 < 0 }) ?? true, let b = best.first, ends(p, best, k) {
            return k == 1 ? "\(p.notation(b)) would have been mate." : "\(p.notation(b)) would have forced mate in \(k) moves."
        }
        func exchange(_ p: Position, _ m: Move) -> Int { withUnsafePointer(to: p) { Evaluation.exchange($0, m) } }
        let taken = p[m.to].map { Evaluation.worth[$0.kind.rawValue] } ?? 0
        // Something that can be taken now
        if let a = answer.first, let lost = q[a.to], a.promotion == nil, before - after >= 150, exchange(q, a) - taken >= 200 {
            let isGuarded = q.after(a)!.legalMoves.contains { $0.to == a.to }
            return "\(them.name) can now take the \(lost.kind.name) on \(Squares.name(a.to)). " + (isGuarded ? "It is not guarded well enough." : "Nothing guards it.")
        }
        // Something that could have been won
        if let b = best.first, let won = p[b.to], b.promotion == nil, before - after >= 150, exchange(p, b) >= 200, b.to != m.to {
            return "\(p.notation(b)) would have won the \(won.kind.name) on \(Squares.name(b.to))."
        }
        return nil
    }
    /// Whether the mate is certain: short ones are tried out in every way, longer ones must be shown by the line as far as it goes.
    private static func ends(_ p: Position, _ line: [Move], _ n: Int) -> Bool {
        if n <= 2, let m = line.first, let q = p.after(m) { return q.isLost(in: n - 1) }
        return line.count >= min(2 * n - 1, Review.longestLine)
    }
}

/// Whether a move should be thought over again.
public struct Warning: Equatable, Sendable {
    public let move: Move
    /// Only what can be shown.
    public let reason: String?
    /// Nil when the move is not that bad, or everything was decided before.
    public static func check(_ g: Game, _ m: Move, engine: Engine, stop: Stop, nodes: Int = 120_000) -> Warning? {
        let p = g.position
        guard p.legalMoves.count > 1, let q = p.after(m) else { return nil }
        let best = engine.search(p, past: g.past(), limit: Limit(nodes: nodes, seconds: 1.5), stop: stop)
        guard !stop.isSet, best.move != m else { return nil }
        if q.isMate { return nil }
        let next = engine.search(q, past: g.past() + [p.key], limit: Limit(nodes: nodes, seconds: 1.5), stop: stop), after = q.hasLegalMove ? -next.score : 0
        guard !stop.isSet, Review.chance(best.score) - Review.chance(after) >= 0.15, best.score > -500, after < 500 else { return nil }
        return Warning(move: m, reason: Reason.words(p, played: m, best: best.line, before: best.score, answer: next.line, after: after))
    }
}
