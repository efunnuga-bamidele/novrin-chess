import Foundation
import os

/// Tells a search to end. Can be used from every thread.
public final class Stop: Sendable {
    private let flag = OSAllocatedUnfairLock(initialState: false)
    public init() {}
    public func now() { flag.withLock { $0 = true } }
    public var isSet: Bool { flag.withLock { $0 } }
}

public struct Limit: Sendable {
    public var nodes: Int, seconds: Double, depth: Int
    public init(nodes: Int = .max, seconds: Double = .infinity, depth: Int = Engine.deepest) { self.nodes = nodes; self.seconds = seconds; self.depth = depth }
}

/// What a search found, for the side to move.
public struct Finding: Sendable, Equatable {
    public var move: Move?
    /// Hundredths of a pawn; near 30,000 it is a forced mate.
    public var score = 0
    public var depth = 0, nodes = 0
    public var line: [Move] = []
    /// Moves until mate: 1 is mate at once, negative when the side to move is mated.
    public var mate: Int? { Engine.mate(score) }
}

/// Own chess engine: alpha-beta with a table of known positions. One search at a time; not to be shared between threads.
public final class Engine: @unchecked Sendable {
    public static let deepest = 60
    static let limit = 32_000, mated = 30_000, sure = 29_000, most = 128
    /// Whole moves until mate, from either side's view; negative when this side is mated.
    static func mate(_ score: Int) -> Int? { score > sure ? (mated - score + 1) / 2 : score < -sure ? -((mated + score + 1) / 2) : nil }

    private struct Entry { var key: UInt64 = 0, data: UInt64 = 0 }
    private let table: UnsafeMutablePointer<Entry>, mask: Int
    private let stack: UnsafeMutablePointer<Position>
    private let moves: UnsafeMutablePointer<Move>, ranks: UnsafeMutablePointer<Int32>
    private let history: UnsafeMutablePointer<Int32>
    private let killers: UnsafeMutablePointer<Move>
    private let values: UnsafeMutablePointer<Int32>
    private let lines: UnsafeMutablePointer<Move>, lengths: UnsafeMutablePointer<Int>
    private let keys: UnsafeMutablePointer<UInt64>
    private let shorter: UnsafeMutablePointer<Int8>
    private static let room = Position.most, mostPast = 256
    private var pastCount = 0, nodes = 0, nodeLimit = Int.max, end = UInt64.max, isStopped = false, age: UInt64 = 0
    private var stop = Stop()

    /// `megabytes` for known positions.
    public init(megabytes: Int = 32) {
        var n = 1 << 10
        while n * 2 * MemoryLayout<Entry>.stride <= megabytes << 20 { n *= 2 }
        mask = n - 1
        table = .allocate(capacity: n); table.initialize(repeating: Entry(), count: n)
        func make<T>(_ n: Int, _ v: T) -> UnsafeMutablePointer<T> { let p = UnsafeMutablePointer<T>.allocate(capacity: n); p.initialize(repeating: v, count: n); return p }
        stack = make(Self.most + 2, Position())
        moves = make((Self.most + 2) * Self.room, Move.none); ranks = make((Self.most + 2) * Self.room, 0)
        history = make(2 * 4_096, 0); killers = make((Self.most + 2) * 2, Move.none); values = make(Self.most + 2, 0)
        lines = make((Self.most + 2) * (Self.most + 2), Move.none); lengths = make(Self.most + 2, 0)
        keys = make(Self.mostPast + Self.most + 2, 0)
        shorter = make(64 * 64, 0)
        for d in 1..<64 { for n in 1..<64 { shorter[d * 64 + n] = Int8(min(12, 0.55 + log(Double(d)) * log(Double(n)) / 2.15)) } }
    }
    deinit {
        for p in [UnsafeMutableRawPointer(table), .init(stack), .init(moves), .init(ranks), .init(history), .init(killers), .init(values), .init(lines), .init(lengths), .init(keys), .init(shorter)] { p.deallocate() }
    }
    /// Forgets everything, so that the same search gives the same result.
    public func forget() { table.update(repeating: Entry(), count: mask + 1); history.update(repeating: 0, count: 8_192); age = 0 }

    // MARK: The search from outside

    /// `past`: keys of earlier positions that can come again. `without`: moves that are not looked at in the first position.
    /// Gives a legal move whenever there is one, also when it is stopped at once.
    public func search(_ position: Position, past: [UInt64] = [], limit: Limit, without: Set<Move> = [], stop: Stop = Stop(), progress: (Finding) -> Void = { _ in }) -> Finding {
        var found = Finding()
        let all = position.legalMoves.filter { !without.contains($0) }
        guard !all.isEmpty else { found.score = position.isCheck ? -Self.mated : 0; return found }
        found.move = all[0]
        found.line = [all[0]]
        self.stop = stop
        isStopped = stop.isSet
        nodes = 0
        nodeLimit = max(1, limit.nodes)
        let began = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        end = limit.seconds < 1e6 ? began + UInt64(max(0, limit.seconds) * 1e9) : .max
        age = (age + 1) & 63
        for n in 0..<8_192 { history[n] /= 4 }
        killers.update(repeating: .none, count: Self.most * 2)
        let recent = past.suffix(Self.mostPast)
        pastCount = recent.count
        for (n, k) in recent.enumerated() { keys[n] = k }
        stack[0] = position
        keys[pastCount] = position.key
        var root = all
        var score = 0
        for depth in 1...max(1, min(limit.depth, Self.deepest)) {
            var window = depth >= 5 && abs(score) < Self.sure ? 22 : Self.limit, low = max(-Self.limit, score - window), high = min(Self.limit, score + window)
            while true {
                let (v, best) = first(&root, depth, low, high)
                if isStopped {
                    // The first move is always looked at first, so a move found better than it can be trusted
                    if let best, best != found.move, v > low { found.move = best; found.score = v; found.line = line }
                    break
                }
                if v <= low, low > -Self.limit { window *= 3; low = max(-Self.limit, v - window) }
                else if v >= high, high < Self.limit { window *= 3; high = min(Self.limit, v + window); if let best { bring(best, &root) } }
                else {
                    score = v
                    if let best { found.move = best; found.line = line; bring(best, &root) }
                    found.score = v
                    found.depth = depth
                    break
                }
            }
            found.nodes = nodes
            if isStopped { break }
            progress(found)
            // A mate that was looked at to its end cannot get shorter
            if let m = Self.mate(found.score), depth >= abs(m) * 2 + 1 { break }
            if end != .max, clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - began > UInt64(Double(end - began) * 0.6) { break }
        }
        found.nodes = nodes
        return found
    }
    private var line: [Move] { (0..<lengths[0]).map { lines[$0] } }
    private func bring(_ m: Move, _ root: inout [Move]) { if let n = root.firstIndex(of: m), n > 0 { root.remove(at: n); root.insert(m, at: 0) } }

    private func first(_ root: inout [Move], _ depth: Int, _ low: Int, _ high: Int) -> (Int, Move?) {
        var alpha = low, best: Move?, value = -Self.limit
        lengths[0] = 0
        values[0] = Int32(Evaluation.value(stack))
        let isCheck = stack[0].isCheckInside
        for (n, m) in root.enumerated() {
            enter(m, 0)
            var v: Int
            if n == 0 { v = -look(depth - 1, -high, -alpha, 1, true) } else {
                let r = n > 3 && depth > 2 && !isCheck && !stack[0].isCapture(m) ? 1 : 0
                v = -look(depth - 1 - r, -alpha - 1, -alpha, 1, true)
                if v > alpha, r > 0 || v < high, !isStopped { v = -look(depth - 1, -high, -alpha, 1, true) }
            }
            if isStopped { return (value, best) }
            if v > value {
                value = v
                if v > alpha { alpha = v; best = m; keep(m, 0); if v >= high { break } }
            }
        }
        return (value, best)
    }

    // MARK: Inside

    @inline(__always) private func enter(_ m: Move, _ ply: Int) {
        stack[ply &+ 1] = stack[ply].playing(m)
        keys[pastCount &+ ply &+ 1] = stack[ply &+ 1].key
    }
    @inline(__always) private func keep(_ m: Move, _ ply: Int) {
        let w = Self.most &+ 2, own = lines + ply &* w, next = lines + (ply &+ 1) &* w, n = min(lengths[ply &+ 1], Self.most &- ply &- 1)
        own[0] = m
        for i in 0..<max(0, n) { own[i &+ 1] = next[i] }
        lengths[ply] = max(0, n) &+ 1
    }
    @inline(__always) private func count() {
        nodes &+= 1
        if nodes >= nodeLimit { isStopped = true } else if nodes & 1_023 == 0 { if stop.isSet || (end != .max && clock_gettime_nsec_np(CLOCK_UPTIME_RAW) >= end) { isStopped = true } }
    }
    /// Was there before: once since the search began, or twice in the game.
    @inline(__always) private func isRepeated(_ ply: Int) -> Bool {
        let at = pastCount &+ ply, key = keys[at], back = min(at, stack[ply].quiet)
        var n = 4, seen = 0
        while n <= back {
            if keys[at &- n] == key { if n <= ply { return true }; seen &+= 1; if seen == 2 { return true } }
            n &+= 2
        }
        return false
    }

    // An entry: move 16, score 16, value 16, depth 8, kind 2 (1 at most, 2 at least, 3 exact), age 6
    @inline(__always) private func store(_ key: UInt64, _ m: Move, _ score: Int, _ value: Int, _ depth: Int, _ kind: UInt64, _ ply: Int) {
        let e = table + Int(truncatingIfNeeded: key) & mask, old = e.pointee
        var move = m
        if old.key == key {
            if move == .none { move = Move(raw: UInt16(truncatingIfNeeded: old.data)) }
            if kind != 3, old.data >> 58 == age, Int(old.data >> 48 & 255) > depth &+ 3 { return }
        } else if old.data >> 58 == age, Int(old.data >> 48 & 255) > depth &+ 4, kind != 3 { return }
        let s = score > Self.sure ? score &+ ply : score < -Self.sure ? score &- ply : score
        e.pointee = Entry(key: key, data: UInt64(move.raw) | UInt64(UInt16(bitPattern: Int16(clamping: s))) << 16 | UInt64(UInt16(bitPattern: Int16(clamping: value))) << 32 | UInt64(max(0, min(255, depth))) << 48 | kind << 56 | age << 58)
    }

    private func look(_ depthGiven: Int, _ low: Int, _ high: Int, _ ply: Int, _ mayPass: Bool) -> Int {
        lengths[ply] = 0
        let p = stack + ply
        if isRepeated(ply) || p.pointee.hasTooFewPieces { count(); return 0 }
        let isCheck = p.pointee.isCheckInside
        // Mate comes before the fifty moves
        if p.pointee.quiet >= 100, !isCheck || p.pointee.hasLegalMove { count(); return 0 }
        var depth = depthGiven
        if isCheck { depth &+= 1 }
        if depth <= 0 { return calm(low, high, ply, 0) }
        count()
        if isStopped { return 0 }
        if ply >= Self.most &- 1 { return Evaluation.value(p) }
        // No better than a mate that was already found
        var alpha = max(low, ply &- Self.mated)
        let beta = min(high, Self.mated &- ply &- 1)
        if alpha >= beta { return alpha }
        let isWide = beta &- alpha > 1, key = p.pointee.key

        var known = Move.none, value: Int
        let e = table[Int(truncatingIfNeeded: key) & mask]
        if e.key == key {
            known = Move(raw: UInt16(truncatingIfNeeded: e.data))
            var s = Int(Int16(bitPattern: UInt16(truncatingIfNeeded: e.data >> 16)))
            if s > Self.sure { s &-= ply } else if s < -Self.sure { s &+= ply }
            let kind = e.data >> 56 & 3
            if !isWide, Int(e.data >> 48 & 255) >= depth, p.pointee.quiet < 80, kind == 3 || (kind == 2 && s >= beta) || (kind == 1 && s <= alpha) { return s }
            value = Int(Int16(bitPattern: UInt16(truncatingIfNeeded: e.data >> 32)))
        } else { value = Evaluation.value(p) }
        values[ply] = Int32(truncatingIfNeeded: value)
        let isImproving = !isCheck && ply > 1 && value > Int(values[ply &- 2])
        let us = p.pointee.turn, pieces = p.pointee.board(us) & ~(p.pointee.board(.pawn) | p.pointee.board(.king))

        if !isWide, !isCheck, abs(beta) < Self.sure {
            // So good that a few moves will not change it
            if depth <= 6, value &- 78 &* depth &+ (isImproving ? 40 : 0) >= beta { return value }
            // Good even when the other side moves twice
            if mayPass, depth >= 3, value >= beta, pieces != 0 {
                stack[ply &+ 1] = p.pointee.passed()
                keys[pastCount &+ ply &+ 1] = stack[ply &+ 1].key
                let v = -look(depth &- 3 &- depth / 4 &- min(2, (value &- beta) / 180), -beta, 1 &- beta, ply &+ 1, false)
                if isStopped { return 0 }
                if v >= beta { return v > Self.sure ? beta : v }
            }
        }
        if depth >= 5, known == .none { depth &-= 1 }

        let list = moves + ply &* Self.room, rank = ranks + ply &* Self.room
        let n = p.pointee.moves(into: list)
        order(p, list, rank, n, known, ply)
        var best = -Self.limit, choice = Move.none, played = 0, quietPlayed = 0
        for i in 0..<n {
            pick(list, rank, i, n)
            let m = list[i], isQuiet = rank[i] < 1_000_000 && rank[i] > -1_000_000
            // Late quiet moves in a hopeless position, and captures that lose too much, are left out
            if best > -Self.sure, !isCheck, pieces != 0 {
                if isQuiet {
                    if depth <= 4, quietPlayed > (isImproving ? 5 : 3) &+ depth &* depth { continue }
                    if depth <= 5, value &+ 95 &+ 85 &* depth <= alpha { continue }
                } else if depth <= 4, rank[i] < 0, Evaluation.exchange(p, m) < -60 &* depth { continue }
            }
            enter(m, ply)
            if stack[ply &+ 1].isLeftInCheck { continue }
            played &+= 1
            var v: Int
            if played == 1 { v = -look(depth &- 1, -beta, -alpha, ply &+ 1, true) } else {
                var r = 0
                if depth >= 3, played > (isWide ? 4 : 2) {
                    r = Int(shorter[min(63, depth) &* 64 &+ min(63, played)])
                    if isWide { r &-= 1 }
                    if !isImproving { r &+= 1 }
                    if isCheck || !isQuiet { r /= 2 }
                    if isQuiet { r &-= Int(rank[i]) / 6_000 }
                    r = max(0, min(r, depth &- 2))
                }
                v = -look(depth &- 1 &- r, -alpha &- 1, -alpha, ply &+ 1, true)
                if v > alpha, r > 0, !isStopped { v = -look(depth &- 1, -alpha &- 1, -alpha, ply &+ 1, true) }
                if v > alpha, v < beta, !isStopped { v = -look(depth &- 1, -beta, -alpha, ply &+ 1, true) }
            }
            if isStopped { return 0 }
            if isQuiet { quietPlayed &+= 1 }
            if v > best {
                best = v
                if v > alpha {
                    alpha = v
                    choice = m
                    if isWide { keep(m, ply) }
                    if v >= beta {
                        if isQuiet { praise(m, us, depth, ply, list, rank, i) }
                        break
                    }
                }
            }
        }
        if played == 0 {
            // Moves may have been left out only when one was played
            return isCheck ? ply &- Self.mated : 0
        }
        store(key, choice, best, value, depth, best >= beta ? 2 : choice == .none ? 1 : 3, ply)
        return best
    }

    /// Only captures, until nothing hangs. In check, every way out.
    private func calm(_ low: Int, _ high: Int, _ ply: Int, _ deep: Int) -> Int {
        lengths[ply] = 0
        count()
        if isStopped { return 0 }
        let p = stack + ply
        if ply >= Self.most &- 1 { return Evaluation.value(p) }
        let isCheck = deep < 6 && p.pointee.isCheckInside
        var alpha = low, best = -Self.limit, value = 0
        if !isCheck {
            value = Evaluation.value(p)
            best = value
            if value >= high { return value }
            alpha = max(alpha, value)
        }
        let list = moves + ply &* Self.room, rank = ranks + ply &* Self.room
        let n = p.pointee.moves(into: list, isLoud: !isCheck)
        order(p, list, rank, n, .none, ply)
        var played = 0
        for i in 0..<n {
            pick(list, rank, i, n)
            let m = list[i]
            if !isCheck {
                // Even winning the piece would not be enough
                let taken = p.pointee.kindNumber(m.to)
                if m.promotionNumber == 0, value &+ (taken < 6 ? Evaluation.worth[taken] : 100) &+ 160 <= alpha { continue }
                if rank[i] < 0 { continue }
            }
            enter(m, ply)
            if stack[ply &+ 1].isLeftInCheck { continue }
            played &+= 1
            let v = -calm(-high, -alpha, ply &+ 1, deep &+ 1)
            if isStopped { return 0 }
            if v > best {
                best = v
                if v > alpha { alpha = v; keep(m, ply); if v >= high { break } }
            }
        }
        return isCheck && played == 0 ? ply &- Self.mated : best
    }

    /// Known move, captures that win, killers, quiet moves by history, captures that lose.
    @inline(__always) private func order(_ p: UnsafeMutablePointer<Position>, _ list: UnsafeMutablePointer<Move>, _ rank: UnsafeMutablePointer<Int32>, _ n: Int, _ known: Move, _ ply: Int) {
        let a = killers[ply &* 2], b = killers[ply &* 2 &+ 1], side = p.pointee.turn.rawValue &* 4_096, passing = p.pointee.passing
        for i in 0..<n {
            let m = list[i]
            if m == known { rank[i] = 100_000_000; continue }
            let kind = p.pointee.kindNumber(m.from)
            var taken = p.pointee.kindNumber(m.to)
            if kind == 0, m.to == passing { taken = 0 }
            if taken < 6 || m.promotionNumber == 4 {
                let gain = (taken < 6 ? Evaluation.worth[taken] : 0) &+ (m.promotionNumber == 4 ? 880 : 0)
                let isSafe = gain >= Evaluation.worth[kind] &+ (kind == 5 ? 1 : 0) || Evaluation.exchange(p, m) >= 0
                rank[i] = Int32(truncatingIfNeeded: (isSafe ? 10_000_000 : -10_000_000) &+ gain &* 16 &- Evaluation.worth[kind])
            } else if m.promotionNumber != 0 { rank[i] = -20_000_000 }
            else if m == a { rank[i] = 900_000 } else if m == b { rank[i] = 800_000 }
            else { rank[i] = history[side &+ m.from &* 64 &+ m.to] }
        }
    }
    @inline(__always) private func pick(_ list: UnsafeMutablePointer<Move>, _ rank: UnsafeMutablePointer<Int32>, _ i: Int, _ n: Int) {
        var b = i
        var j = i &+ 1
        while j < n { if rank[j] > rank[b] { b = j }; j &+= 1 }
        if b != i { let m = list[i], r = rank[i]; list[i] = list[b]; rank[i] = rank[b]; list[b] = m; rank[b] = r }
    }
    /// A quiet move was good; those tried before it were not.
    @inline(__always) private func praise(_ m: Move, _ us: Side, _ depth: Int, _ ply: Int, _ list: UnsafeMutablePointer<Move>, _ rank: UnsafeMutablePointer<Int32>, _ i: Int) {
        if killers[ply &* 2] != m { killers[ply &* 2 &+ 1] = killers[ply &* 2]; killers[ply &* 2] = m }
        let bonus = Int32(min(1_800, 32 &* depth &* depth)), side = us.rawValue &* 4_096
        func add(_ m: Move, _ b: Int32) { let h = history + (side &+ m.from &* 64 &+ m.to); h.pointee &+= b &- h.pointee &* abs(b) / 16_384 }
        add(m, bonus)
        for j in 0..<i where rank[j] < 1_000_000 && rank[j] > -1_000_000 { add(list[j], -bonus) }
    }
}
