import ChessCore
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
let words = Array(CommandLine.arguments.dropFirst())
switch words.first {
case "bench":
    let e = Engine()
    var nodes = 0
    let t = Date()
    for f in ["r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", "r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P1b1/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10", "8/8/8/8/8/3k4/8/3KBN2 w - - 0 1"] {
        let p = try! Position(fen: f)
        var g = Game(start: p)
        let r = e.search(p, limit: Limit(seconds: Double(words.dropFirst().first ?? "2")!))
        for m in r.line { g.play(m) }
        nodes += r.nodes
        print("depth \(r.depth) score \(r.score) nodes \(r.nodes)", g.steps.indices.map(g.notation).joined(separator: " "))
    }
    print(Int(Double(nodes) / -t.timeIntervalSinceNow), "nodes a second")
case "match":
    // match <level> <level> <games> [nodes of the full level]
    let a = Int(words[1])!, b = Int(words[2])!, games = Int(words[3])!, nodes = words.count > 4 ? Int(words[4])! : 400_000
    Match.run(a, b, games, nodes)
case "puzzles": Maker.run(Double(words[1])!, words[2], words.count > 3 ? Int(words[3])! : 0) // puzzles <seconds> <file> [first game]
case "choose": Maker.choose(words[1], words[2]) // choose <file> <PuzzleList.swift>
case "look":
    // look <nodes> <moves>...: value after each move of a line
    var g = Game()
    let e = Engine()
    for w in words.dropFirst(2) {
        guard case .move(let m) = g.position.read(w) else { print("no", w); break }
        g.play(m)
        let f = e.search(g.position, past: g.past(), limit: Limit(nodes: Int(words[1])!))
        print(w, "White", g.turn == .white ? f.score : -f.score, "depth", f.depth, f.line.prefix(6).map(\.text).joined(separator: " "))
    }
case "same":
    // same <nodes> <nodes> <games>: the engine against itself with more or less time
    let a = Int(words[1])!, b = Int(words[2])!, games = Int(words[3])!
    var points = 0.0, draws = 0, ends: [String: Int] = [:]
    onTwoCores(games, { n, e in
        var g = Match.opening(n / 2, e)
        let f = Engine(megabytes: 16)
        while !g.isOver { let isA = (g.turn == .white) == (n % 2 == 0); g.play((isA ? e : f).search(g.position, past: g.past(), limit: Limit(nodes: isA ? a : b)).move!) }
        return g
    }) { n, g in
        let w = g.result!.outcome.winner
        points += w == nil ? 0.5 : (w == .white) == (n % 2 == 0) ? 1 : 0
        if w == nil { draws += 1 }
        ends[g.result!.ending.rawValue, default: 0] += 1
    }
    print("\(a) against \(b) nodes: \(Int(points / Double(games) * 100)) %, \(draws) drawn of \(games)", ends)
default: print("bench | match | puzzles")
}
