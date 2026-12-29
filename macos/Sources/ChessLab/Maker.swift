import ChessCore
import Foundation
import PlainChess

/// Finds puzzles in games the levels play against each other.
enum Maker {
    struct Found: Sendable { let goal: Puzzle.Goal, start: Position, moves: [Move] }
    /// Half moves the plain search looks ahead for a won piece, before captures only.
    static let ahead = 4
    static let gain = 250, others = 100

    /// Exactly one move at every step, against the defence that holds longest.
    static func mate(_ p: Position, _ n: Int) -> [Move]? {
        let first = p.mates(in: n)
        guard first.count == 1, let after = p.after(first[0]) else { return nil }
        if n == 1 { return first }
        // It must really take so long
        guard !after.isLost(in: n - 2) else { return nil }
        for d in after.legalMoves { if let next = after.after(d), next.mates(in: n - 2).isEmpty || n == 2, let rest = mate(next, n - 1) { return first + [d] + rest } }
        return nil
    }
    static func win(_ p: Position, _ e: Engine) -> [Move]? {
        let base = PlainChess(p.fen).material
        var now = p, line: [Move] = []
        for _ in 0..<3 {
            let plain = PlainChess(now.fen)
            // From the same side, against what was there at the beginning
            let good = plain.winners(base + others + 1, ahead)
            guard good.count == 1, let m = Move(good[0].text), -plain.played(good[0]).value(ahead, -100_000, 100_000) >= base + gain else { return nil }
            line.append(m)
            let after = now.after(m)!
            if after.legalMoves.isEmpty { return nil }
            // Already in hand, and it stays there
            let held = PlainChess(after.fen)
            if -held.material >= base + gain, -held.value(2, -100_000, 100_000) >= base + gain { return line }
            let r = e.search(after, limit: Limit(nodes: 60_000))
            guard let d = r.move, r.mate == nil else { return nil }
            line.append(d)
            now = after.after(d)!
        }
        return nil
    }
    static func harvest(_ n: Int, _ e: Engine) -> [Found] {
        let pair = [(3, 4), (4, 4), (4, 5), (3, 3), (2, 4), (5, 5)][n % 6], f = Engine(megabytes: 4)
        let g = Match.game(pair.0, pair.1, 1_000 + n, f, f, 1_000)
        var out: [Found] = [], last = 0, isMate = false
        e.forget()
        for (i, p) in g.positions.enumerated() where i > 8 && !p.legalMoves.isEmpty {
            let r = e.search(p, limit: Limit(nodes: 12_000)), ahead = p.turn == .white ? p.points : -p.points
            defer { last = r.score; isMate = r.mate ?? 0 > 0 }
            if let m = r.mate, m > 0 {
                // One from each attack, and not when everything mates
                if isMate || m > 3 || ahead > 15 { continue }
                if m == 3, p.legalMoves.count > 45 { continue }
                if let l = mate(p, m) { out.append(Found(goal: [.mate1, .mate2, .mate3][m - 1], start: p, moves: l)) }
            } else if r.score > 220, -last < r.score - 200, ahead < 4, ahead > -7, r.score < 1_100, out.last?.goal != .win,
                      // Cheap first: the second best move must be much worse
                      e.search(p, limit: Limit(nodes: 8_000), without: [r.move!]).score < r.score - 170 {
                if let l = win(p, e) { out.append(Found(goal: .win, start: p, moves: l)) }
            }
        }
        return out
    }
    /// What can be counted, from 1 to 5.
    static func difficulty(_ f: Found) -> Double {
        let p = f.start, m = f.moves[0], after = p.after(m)!
        var d: Double = switch f.goal { case .mate1: 1; case .mate2: 2.3; case .mate3: 3.5; case .win: 1.2 + 0.9 * Double(f.moves.count / 2) }
        if !after.isCheck, !p.isCapture(m) { d += f.goal == .mate1 ? 0 : 1 }
        // Gives something up
        if f.goal != .mate1, after.legalMoves.contains(where: { $0.to == m.to }), let k = p[m.from]?.kind, k.points > (p[m.to]?.kind.points ?? 0) { d += 0.6 }
        if m.promotion != nil, m.promotion != .queen { d += 0.8 }
        d += Double(min(50, p.legalMoves.count) - 30) / 40
        if p.pieces.count < 10 { d -= 0.3 }
        return min(5, max(1, d))
    }
    /// The same idea is taken only a few times.
    static func pattern(_ f: Found) -> String {
        let end = f.moves.dropLast().reduce(f.start) { $0.after($1)! }, m = f.moves.last!
        let king = end.pieces.first { $0.value == Piece(end.turn.other, .king) }!.key
        return "\(f.goal) \(f.start[f.moves[0].from]!.kind) \(end[m.from]!.kind) \(m.to % 8 - king % 8) \(m.to / 8 - king / 8)"
    }
    static func run(_ seconds: Double, _ out: String, _ first: Int) {
        let end = Date().addingTimeInterval(seconds)
        var all: [Found] = []
        onTwoCores(100_000, { n, e in Date() < end ? harvest(first + n, e) : [] }) { _, f in all += f }
        try! all.map { "\($0.goal.rawValue)|\($0.start.fen)|\($0.moves.map(\.text).joined(separator: " "))\n" }.joined().appendTo(out)
        print(Dictionary(grouping: all, by: \.goal.rawValue).mapValues(\.count))
    }
    /// From everything found to the list in the app.
    static func choose(_ path: String, _ target: String) {
        var seen: Set<UInt64> = [], patterns: [String: Int] = [:], out: [(Double, Found)] = []
        let want: [Puzzle.Goal: Int] = [.mate1: 40, .mate2: 65, .mate3: 40, .win: 60]
        let all = try! String(contentsOfFile: path, encoding: .utf8).split(separator: "\n").map { l in
            let p = l.split(separator: "|")
            return Found(goal: .init(rawValue: String(p[0]))!, start: try! Position(fen: String(p[1])), moves: p[2].split(separator: " ").map { Move($0)! })
        }
        for most in 1...6 {
            for f in all where !(f.goal == .win && f.moves.count == 1 && out.count { $0.1.goal == .win && $0.1.moves.count == 1 } >= 12) && !seen.contains(f.start.key) && out.count(where: { $0.1.goal == f.goal }) < want[f.goal]! && patterns[pattern(f), default: 0] < most {
                seen.insert(f.start.key)
                patterns[pattern(f), default: 0] += 1
                out.append((difficulty(f), f))
            }
        }
        out.sort { ($0.0, $0.1.start.fen) < ($1.0, $1.1.start.fen) }
        let lines = out.enumerated().map { n, f in Puzzle(id: n + 1, goal: f.1.goal, difficulty: Int(f.0.rounded()), start: f.1.start, moves: f.1.moves).line }
        try! ("/// Made by `ChessLab`, see docs/design.md. The numbers in front stay: solved puzzles are remembered by them.\nenum PuzzleList {\n    static let text = \"\"\"\n" + lines.map { "    \($0)\n" }.joined() + "    \"\"\"\n}\n").write(toFile: target, atomically: true, encoding: .utf8)
        print(lines.count, Dictionary(grouping: out, by: \.1.goal.rawValue).mapValues(\.count), Dictionary(grouping: out) { Int($0.0.rounded()) }.mapValues(\.count))
    }
}
extension String {
    func appendTo(_ path: String) throws {
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        let h = FileHandle(forWritingAtPath: path)!
        h.seekToEndOfFile(); try h.write(contentsOf: Data(utf8)); try h.close()
    }
}
