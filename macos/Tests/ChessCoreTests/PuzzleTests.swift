@testable import ChessCore
import PlainChess
import Testing

/// Every puzzle is checked by the other rules in `PlainChess`, which share no code with the app.
@Suite struct PuzzleTests {
    static let parts = 8

    @Test func theListIsWhole() {
        let all = Puzzle.all
        #expect(all.count == PuzzleList.text.split(separator: "\n").count && all.count >= 190)
        #expect(Set(all.map(\.id)).count == all.count && Set(all.map(\.start.key)).count == all.count)
        #expect(zip(all, all.dropFirst()).allSatisfy { $0.difficulty <= $1.difficulty })
        for g in Puzzle.Goal.allCases { #expect(all.count { $0.goal == g } >= 25, "\(g)") }
        for p in all {
            var q = p.start
            for m in p.moves { guard let n = q.after(m) else { Issue.record("puzzle \(p.id): \(m.text) is not legal"); break }; q = n }
            if p.goal != .win { #expect(q.isMate && p.moves.count == 2 * Int(p.goal.rawValue.dropFirst(4))! - 1, "puzzle \(p.id)") }
        }
    }
    /// At each step exactly one move does what is asked: the stored one.
    @Test(arguments: 0..<parts) func oneSolutionOnly(part: Int) {
        for p in Puzzle.all where p.id % Self.parts == part {
            var q = PlainChess(p.start.fen)
            let own = q.material
            for (n, m) in p.moves.enumerated() {
                let steps = q.steps
                guard let s = steps.first(where: { $0.text == m.text }) else { Issue.record("puzzle \(p.id): \(m.text) is not there"); break }
                if n % 2 == 0 {
                    if p.goal == .win {
                        #expect(q.winners(own + 101, 4) == [s], "puzzle \(p.id), step \(n)")
                        #expect(-q.played(s).value(4, -30_000, 30_000) >= own + 250, "puzzle \(p.id), step \(n)")
                    } else {
                        let left = (p.moves.count - n + 1) / 2
                        #expect(q.mates(in: left) == [s], "puzzle \(p.id), step \(n)")
                        #expect(left == 1 || q.mates(in: left - 1).isEmpty, "puzzle \(p.id), step \(n) is quicker")
                    }
                }
                q = q.played(s)
            }
        }
    }
}
