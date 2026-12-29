import ChessCore
import Foundation

private final class Work<T>: @unchecked Sendable { var next = 0, out: [(Int, T)] = []; let lock = NSCondition() }
/// Runs `count` pieces of work on two cores, no more: other work shares this Mac.
func onTwoCores<T: Sendable>(_ count: Int, _ work: @escaping @Sendable (Int, Engine) -> T, _ done: (Int, T) -> Void) {
    let s = Work<T>()
    for _ in 0..<min(2, count) {
        let t = Thread {
            let e = Engine(megabytes: 16)
            while true {
                s.lock.lock(); let n = s.next; s.next += 1; s.lock.unlock()
                if n >= count { return }
                let r = work(n, e)
                s.lock.lock(); s.out.append((n, r)); s.lock.signal(); s.lock.unlock()
            }
        }
        t.stackSize = 16 << 20
        t.qualityOfService = .utility
        t.start()
    }
    for _ in 0..<count {
        s.lock.lock()
        while s.out.isEmpty { s.lock.wait() }
        let (n, r) = s.out.removeFirst()
        s.lock.unlock()
        done(n, r)
    }
}

enum Match {
    /// Four random half moves that leave the game even, so that no two games are alike.
    static func opening(_ n: Int, _ e: Engine) -> Game {
        var dice = Dice(UInt64(n) &* 7_919 &+ 3)
        while true {
            var g = Game()
            for _ in 0..<6 { let all = g.position.legalMoves; g.play(all[dice.below(all.count)]) }
            if !g.isOver, abs(e.search(g.position, limit: Limit(nodes: 8_000)).score) < 70 { g.seed = dice.next(); return g }
        }
    }
    static func game(_ white: Int, _ black: Int, _ n: Int, _ e: Engine, _ f: Engine, _ nodes: Int) -> Game {
        var g = opening(n, e)
        // Each has an engine of its own; otherwise one would profit from what the other has found
        e.forget(); f.forget()
        g.white = .level(white); g.black = .level(black)
        while !g.isOver {
            // Level 0 plays any move at all
            if (g.turn == .white ? white : black) == 0 { let all = g.position.legalMoves; g.play(all[Int((g.seed ^ g.position.key) >> 8) % all.count]); continue }
            let l = Level[g.turn == .white ? white : black]
            guard let m = l.move(in: g, engine: g.turn == .white ? e : f, nodes: l.number == 8 ? nodes : nil) else { break }
            g.play(m)
        }
        return g
    }
    static func run(_ a: Int, _ b: Int, _ games: Int, _ nodes: Int) {
        var points = 0.0, wins = 0, draws = 0, moves = 0
        let t = Date()
        onTwoCores(games, { n, e in game(n % 2 == 0 ? a : b, n % 2 == 0 ? b : a, n / 2, e, Engine(megabytes: 16), nodes) }) { n, g in
            let w = g.result?.outcome.winner
            if w == nil { draws += 1; points += 0.5 } else if (w == .white) == (n % 2 == 0) { wins += 1; points += 1 }
            moves += g.steps.count
        }
        print("level \(a) against level \(b): \(wins) won, \(draws) drawn, \(games - wins - draws) lost, \(String(format: "%.0f", points / Double(games) * 100)) %, \(moves / games) half moves a game, \(Int(-t.timeIntervalSinceNow)) s")
    }
}
