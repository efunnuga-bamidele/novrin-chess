import Foundation

/// The computer as a player, from a beginner to full strength.
public struct Level: Sendable, Equatable {
    public let number: Int, name: String, about: String
    /// Half moves it looks ahead before it only follows captures. Nil: the whole engine with this many nodes.
    let depth: Int
    /// Chance of not seeing a usual move of the other side, and of its own.
    let blind: Double, ownBlind: Double
    /// How far its judgement can be off, in hundredths of a pawn.
    let doubt: Int
    /// Follows captures to the end.
    let isCalm: Bool
    /// Half moves it knows from the list of openings.
    let book: Int
    let nodes: Int, seconds: Double

    public static let all = [
        Level(number: 1, name: "First Steps", about: "Knows how the pieces move and often leaves one standing.", depth: 1, blind: 0.8, ownBlind: 0.25, doubt: 110, isCalm: false, book: 2, nodes: 0, seconds: 0),
        Level(number: 2, name: "Newcomer", about: "Likes to take, and misses many threats.", depth: 2, blind: 0.68, ownBlind: 0.2, doubt: 100, isCalm: false, book: 2, nodes: 0, seconds: 0),
        Level(number: 3, name: "Relaxed", about: "Sees simple threats, not always.", depth: 2, blind: 0.46, ownBlind: 0.13, doubt: 75, isCalm: true, book: 4, nodes: 0, seconds: 0),
        Level(number: 4, name: "Steady", about: "Rarely gives a piece away.", depth: 2, blind: 0.24, ownBlind: 0.07, doubt: 50, isCalm: true, book: 6, nodes: 0, seconds: 0),
        Level(number: 5, name: "Keen", about: "Looks further and finds small tactics.", depth: 3, blind: 0.1, ownBlind: 0.04, doubt: 30, isCalm: true, book: 8, nodes: 0, seconds: 0),
        Level(number: 6, name: "Strong", about: "Overlooks nothing nearby.", depth: 0, blind: 0, ownBlind: 0, doubt: 0, isCalm: true, book: 12, nodes: 1_500, seconds: 5),
        Level(number: 7, name: "Very Strong", about: "Plans ahead and punishes mistakes.", depth: 0, blind: 0, ownBlind: 0, doubt: 0, isCalm: true, book: 14, nodes: 25_000, seconds: 5),
        Level(number: 8, name: "Full Strength", about: "Everything it can do, up to five seconds for a move.", depth: 0, blind: 0, ownBlind: 0, doubt: 0, isCalm: true, book: 14, nodes: .max, seconds: 5),
    ]
    public static subscript(_ n: Int) -> Level { all[min(max(n, 1), all.count) - 1] }

    /// The move this level plays. Nil only when there is no legal move. `seconds`: at most so long, for a clock or a test.
    public func move(in g: Game, engine: Engine, seconds most: Double? = nil, nodes: Int? = nil, stop: Stop = Stop()) -> Move? {
        let p = g.position, all = p.legalMoves
        guard all.count > 1 else { return all.first }
        var dice = Dice(g.seed &+ p.key &+ UInt64(number))
        if g.steps.count < book, g.isUsualStart, let m = Openings.move(p, &dice), all.contains(m) { return m }
        if depth == 0 { return engine.search(p, past: g.past(), limit: Limit(nodes: nodes ?? self.nodes, seconds: min(seconds, most ?? seconds)), stop: stop).move }
        var view = View(level: self, seed: Dice.mix(g.seed &+ UInt64(g.steps.count)), last: g.steps.last?.move, stop: stop)
        return view.choose(p, all, g, stop)
    }
    /// What the clock allows for one move.
    public func seconds(left: Double, plus: Double) -> Double { max(0.02, min(seconds, left / 28 + plus * 0.7, left * 0.3)) }
}

/// How a weak level looks at a position: not far, and not at everything.
private struct View {
    let level: Level, seed: UInt64, last: Move?, stop: Stop
    private var nodes = 0, end = 0
    /// Far more than a usual position needs. With many queens on the board it would take minutes otherwise. Every first move gets the same part.
    private static let most = 1_500_000

    init(level: Level, seed: UInt64, last: Move?, stop: Stop) { self.level = level; self.seed = seed; self.last = last; self.stop = stop }

    /// The same move in the same position is always seen, or never.
    private func chance(_ p: Position, _ m: Move, _ salt: UInt64) -> Double { Double(Dice.mix(p.key ^ seed ^ UInt64(m.raw) &* 0x9E37_79B9 ^ salt) >> 11) / Double(1 << 53) }
    /// People miss long and slanted lines, moves backwards, knights and quiet moves. They seldom miss taking back, or a queen that can be taken.
    private func isMissed(_ p: Position, _ m: Move, before: Move?, _ rate: Double) -> Bool {
        if rate == 0 { return false }
        let kind = p.kindNumber(m.from), taken = p.kindNumber(m.to)
        let files = abs((m.from & 7) - (m.to & 7)), rows = (m.to >> 3) - (m.from >> 3), far = max(files, abs(rows))
        var r = rate
        if taken < 6 {
            if before?.to == m.to { r *= 0.2 }
            if taken == 4 { r *= 0.55 }
            if kind == 0 { r *= 0.7 }
        } else { r *= 1.2 }
        if kind == 1 { r *= 1.2 }
        if kind != 1, files > 0, rows != 0, far > 2 { r *= 1.3 }
        if far > 4 { r *= 1.25 }
        if p.turn == .white ? rows < 0 : rows > 0 { r *= 1.25 }
        return chance(p, m, 7) < min(0.95, r)
    }

    mutating func choose(_ p: Position, _ all: [Move], _ g: Game, _ stop: Stop) -> Move? {
        var best = all[Int(Dice.mix(seed) % UInt64(all.count))], high = Int.min
        for m in all {
            if stop.isSet { break }
            // Out of check it looks at every move
            if !p.isCheck, isMissed(p, m, before: last, level.ownBlind) { continue }
            let next = p.playing(m)
            var v: Int
            end = nodes + Self.most / all.count
            if next.hasTooFewPieces || (next.quiet > 3 && g.positions.suffix(next.quiet + 1).contains { $0.isSame(as: next) }) { v = 0 }
            else { v = -look(next, level.depth - 1, -100_000, 100_000, 1, m) }
            // A value from a look that was broken off says nothing
            if stop.isSet { break }
            v += Int((chance(p, m, 99) - 0.5) * 2 * Double(level.doubt))
            if v > high { high = v; best = m }
        }
        return best
    }
    private mutating func look(_ p: Position, _ depth: Int, _ low: Int, _ high: Int, _ ply: Int, _ before: Move) -> Int {
        nodes += 1
        if nodes & 1_023 == 0, stop.isSet { end = 0 }
        if nodes > end { return withUnsafePointer(to: p, Evaluation.value) }
        let isCheck = p.isCheck
        var low = low, best = -100_000, isAny = false
        let isEnd = depth <= 0
        if isEnd {
            // It sees a mate on the board
            if isCheck, !p.hasLegalMove { return ply - 30_000 }
            let now = withUnsafePointer(to: p, Evaluation.value)
            if !level.isCalm || ply > 8 || nodes > 60_000 { return !isCheck && now < -300 && !p.hasLegalMove ? 0 : now }
            if now >= high { return now }
            best = now
            low = max(low, now)
        }
        var all = p.legalMoves
        if all.isEmpty { return isCheck ? ply - 30_000 : 0 }
        if isEnd { all = all.filter { p.kindNumber($0.to) < 6 || $0.promotion == .queen } }
        func rank(_ m: Move) -> Int { let t = p.kindNumber(m.to); return (t < 6 ? Evaluation.worth[t] * 16 - Evaluation.worth[p.kindNumber(m.from)] : -1) + m.promotionNumber * 100 }
        let order = all.map { ($0, rank($0)) }.sorted { ($0.1, $1.0.raw) > ($1.1, $0.0.raw) }
        for (m, _) in order {
            if isMissed(p, m, before: before, ply & 1 == 1 ? level.blind : level.ownBlind) { continue }
            isAny = true
            let v = -look(p.playing(m), depth - 1, -high, -low, ply + 1, m)
            if v > best { best = v; low = max(low, v); if v >= high { break } }
        }
        // Nothing was seen: it takes the position as it stands
        return isAny || isEnd ? best : withUnsafePointer(to: p, Evaluation.value)
    }
}
