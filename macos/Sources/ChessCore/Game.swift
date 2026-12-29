import Foundation

public enum Player: Hashable, Sendable {
    case person
    /// 1 to 8.
    case level(Int)
    public var isPerson: Bool { self == .person }
}

/// Time for each side and what each move adds, in seconds.
public struct ClockRule: Hashable, Codable, Sendable {
    public let base: Int, plus: Int
    public init(_ minutes: Int, _ plus: Int) { self.init(seconds: minutes * 60, plus) }
    public init(seconds: Int, _ plus: Int) { base = seconds; self.plus = plus }
    public static let common = [ClockRule(3, 2), .init(5, 0), .init(5, 3), .init(10, 0), .init(10, 5), .init(15, 10), .init(30, 0), .init(60, 0)]
    public var isSound: Bool { (1...86_400).contains(base) && (0...3_600).contains(plus) }
    public var name: String {
        let m = base % 60 == 0 ? "\(base / 60)" : String(format: "%d:%02d", base / 60, base % 60)
        return plus == 0 ? "\(m) min" : "\(m) min + \(plus) s"
    }
}
public struct Times: Hashable, Codable, Sendable {
    public var white: Double, black: Double
    public init(_ w: Double, _ b: Double) { white = w; black = b }
    public subscript(_ s: Side) -> Double {
        get { s == .white ? white : black }
        set { if s == .white { white = newValue } else { black = newValue } }
    }
}

public enum Outcome: String, Codable, Sendable {
    case white = "1-0", black = "0-1", draw = "1/2-1/2"
    public static func win(_ s: Side) -> Outcome { s == .white ? .white : .black }
    public var winner: Side? { self == .white ? .white : self == .black ? .black : nil }
}
public enum Ending: String, Codable, Sendable {
    case mate, stalemate, repetition, fifty, material, time, timeWithoutMate, resigned, agreed, length, unknown
}
public struct Result: Hashable, Codable, Sendable {
    public let outcome: Outcome, ending: Ending
    public init(_ o: Outcome, _ e: Ending) { outcome = o; ending = e }
    /// In a sentence.
    public var words: String {
        let w = outcome.winner?.name ?? "", l = outcome.winner?.other.name ?? ""
        switch ending {
        case .mate: return "Mate. \(w) wins."
        case .stalemate: return "Stalemate: no legal move, and no check. A draw."
        case .repetition: return "The same position for the third time. A draw."
        case .fifty: return "Fifty moves without a pawn move or a capture. A draw."
        case .material: return "Too few pieces to mate. A draw."
        case .time: return "\(l) has no time left. \(w) wins."
        case .timeWithoutMate: return "The time is up, but the other side cannot mate. A draw."
        case .resigned: return "\(l) gave up. \(w) wins."
        case .agreed: return "A draw was agreed."
        case .length: return "\(Game.longest / 2) moves were played, the most the app keeps. A draw."
        case .unknown: return outcome == .draw ? "A draw." : "\(w) won."
        }
    }
}

public struct Tag: Hashable, Codable, Sendable {
    public let name: String, value: String
    public init(_ n: String, _ v: String) { name = n; value = v }
}

/// One game: where it began, what was played, how it ended.
public struct Game: Sendable, Equatable, Identifiable {
    public struct Step: Hashable, Sendable {
        public let move: Move
        /// Time left for both after the move, with a clock.
        public var times: Times?
    }
    public static let longest = 1_200

    public private(set) var id: String
    public let start: Position
    public private(set) var steps: [Step] = []
    /// One more than steps.
    public private(set) var positions: [Position]
    /// Taken back; the last one comes back first.
    public private(set) var undone: [Step] = []
    public var white = Player.person, black = Player.person
    /// Names that were given. Empty: what the player is.
    public var whiteName = "", blackName = ""
    public let clock: ClockRule?
    /// Seconds the side to move has used for the move it is thinking about, or was when the game ended.
    public var spent = 0.0
    public private(set) var result: Result?
    /// From a file of others: nobody plays it here.
    public var isImported = false
    public var tags: [Tag] = []
    /// After this many half moves.
    public var comments: [Int: String] = [:]
    public var hints = 0, takenBack = 0
    /// Chooses what the computer overlooks and how it opens.
    public var seed: UInt64 = 0
    /// Whole seconds, as in the file.
    public var created = Date(timeIntervalSince1970: 0) { didSet { created = Self.whole(created) } }
    public var changed = Date(timeIntervalSince1970: 0) { didSet { changed = Self.whole(changed) } }
    private static func whole(_ d: Date) -> Date { Date(timeIntervalSince1970: d.timeIntervalSince1970.rounded()) }
    public var review: Review?

    public init(id: String = Game.newID(), start: Position = .start, clock: ClockRule? = nil) {
        self.id = id
        self.start = start
        self.clock = clock
        positions = [start]
        settle()
    }
    public static func newID() -> String { UUID().uuidString.lowercased() }
    static func isID(_ s: String) -> Bool { (1...64).contains(s.utf8.count) && s.utf8.allSatisfy { (48...57).contains($0) || (97...122).contains($0) || $0 == 45 } }

    // MARK: Looking

    public var position: Position { positions[positions.count - 1] }
    public var turn: Side { position.turn }
    public var isOver: Bool { result != nil }
    public var moves: [Move] { steps.map(\.move) }
    public var isUsualStart: Bool { start == .start }
    public subscript(_ s: Side) -> Player { get { s == .white ? white : black } set { if s == .white { white = newValue } else { black = newValue } } }
    public func givenName(_ s: Side) -> String { s == .white ? whiteName : blackName }
    /// Time left now.
    public func left(_ s: Side) -> Double? {
        guard let clock else { return nil }
        let t = steps.last(where: { $0.times != nil })?.times ?? Times(Double(clock.base), Double(clock.base))
        return max(0, t[s] - (s == turn ? spent : 0))
    }
    /// How often the position on the board has been there, itself included.
    public var repetitions: Int { count(positions.count - 1) }
    private func count(_ n: Int) -> Int {
        let p = positions[n]
        return positions[max(0, n - p.quiet)...n].reduce(0) { $0 + ($1.isSame(as: p) ? 1 : 0) }
    }
    /// Keys of what was there before, as far back as it can come again.
    public func past(_ n: Int? = nil) -> [UInt64] {
        let n = n ?? positions.count - 1
        return positions[max(0, n - positions[n].quiet)..<n].map(\.key)
    }
    public func notation(_ n: Int) -> String { positions[n].notation(steps[n].move) }
    /// `12.` or `12…` before the half move.
    public func number(_ n: Int) -> String { "\(positions[n].number)\(positions[n].turn == .white ? "." : "…")" }

    // MARK: Playing

    /// Takes a legal move. False when it is not, or the game is over. `used`: seconds of thinking, with a clock.
    @discardableResult public mutating func play(_ m: Move, isAutomatic: Bool = true) -> Bool {
        guard result == nil, steps.count < Self.longest, let next = position.after(m) else { return false }
        var times: Times?
        if let clock, !isImported {
            var t = Times(left(.white)!, left(.black)!)
            // The clock of a side starts after its first move
            t[turn] += Double(clock.plus)
            times = t
        }
        steps.append(Step(move: m, times: times))
        positions.append(next)
        undone = []
        spent = 0
        review = nil
        settle(isAutomatic: isAutomatic)
        return true
    }
    /// Ends the game when the rules say so. Without `isAutomatic` only by mate and stalemate.
    private mutating func settle(isAutomatic: Bool = true) {
        let p = position
        if !p.hasLegalMove { result = p.isCheck ? Result(.win(p.turn.other), .mate) : Result(.draw, .stalemate) }
        else if isAutomatic {
            if p.hasTooFewPieces { result = Result(.draw, .material) }
            else if repetitions >= 3 { result = Result(.draw, .repetition) }
            else if p.quiet >= 100 { result = Result(.draw, .fifty) }
            else if steps.count >= Self.longest { result = Result(.draw, .length) }
        }
    }
    /// Back by so many half moves. A game that had ended goes on.
    public mutating func takeBack(_ n: Int = 1) {
        for _ in 0..<min(n, steps.count) { undone.append(steps.removeLast()); positions.removeLast() }
        result = nil
        spent = 0
        review = nil
        takenBack += 1
    }
    /// Plays again what was taken back.
    public mutating func bringBack(_ n: Int = 1) {
        for _ in 0..<min(n, undone.count) where result == nil {
            let s = undone.removeLast()
            guard let next = position.after(s.move) else { undone = []; return }
            steps.append(s)
            positions.append(next)
            spent = 0
            settle()
        }
    }
    public mutating func resign(_ s: Side) { if result == nil { result = Result(.win(s.other), .resigned) } }
    public mutating func agreeDraw() { if result == nil { result = Result(.draw, .agreed) } }
    /// The side to move has no time left.
    public mutating func runOut() {
        guard result == nil, clock != nil else { return }
        result = position.couldMate(turn.other) ? Result(.win(turn.other), .time) : Result(.draw, .timeWithoutMate)
    }
    /// What a file says about the end. Mate and stalemate on the board count more.
    mutating func setResult(_ r: Result?) {
        if position.hasLegalMove { result = r }
    }
    /// Another game of the same kind, or a copy that can be continued.
    public mutating func renew(id: String = Game.newID()) { self.id = id }
    /// After taking back from the end: another game. What was taken back stays only in the finished one, so nothing is won twice.
    public mutating func branch() { renew(); undone = [] }

    /// What the result means for the person who played against the computer.
    public var personSide: Side? { white.isPerson && !black.isPerson ? .white : black.isPerson && !white.isPerson ? .black : nil }
}

// MARK: - In a file

/// The game as it stands in its file. Reading plays it through, so what comes out follows the rules.
extension Game: Codable {
    private enum Key: String, CodingKey { case id, start, moves, times, undone, undoneTimes, white, black, whiteName, blackName, clock, spent, result, isImported, tags, comments, hints, takenBack, seed, created, changed, review }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        func bad(_ k: Key, _ text: String) -> DecodingError { .dataCorruptedError(forKey: k, in: c, debugDescription: text) }
        let id = try c.decode(String.self, forKey: .id)
        guard Self.isID(id) else { throw bad(.id, "not a number of a game") }
        let clock = try c.decodeIfPresent(ClockRule.self, forKey: .clock)
        guard clock?.isSound != false else { throw bad(.clock, "impossible clock") }
        let first: Position
        if let f = try c.decodeIfPresent(String.self, forKey: .start) { do { first = try Position(fen: f) } catch { throw bad(.start, "impossible start") } } else { first = .start }
        self.id = id
        start = first
        self.clock = clock
        positions = [first]
        isImported = try c.decodeIfPresent(Bool.self, forKey: .isImported) ?? false
        func read(_ k: Key, _ t: Key) throws -> [Step] {
            let words = (try c.decodeIfPresent(String.self, forKey: k) ?? "").split(separator: " ")
            let times = try c.decodeIfPresent([Times].self, forKey: t)
            guard words.count <= Self.longest, times == nil || times!.count == words.count, times?.allSatisfy({ (0...1e7).contains($0.white) && (0...1e7).contains($0.black) }) != false else { throw bad(k, "wrong moves") }
            return try words.enumerated().map { n, w in
                guard let m = Move(w) else { throw bad(k, "not a move") }
                return Step(move: m, times: times?[n])
            }
        }
        for s in try read(.moves, .times) {
            guard let next = position.after(s.move) else { throw bad(.moves, "a move that is not legal") }
            steps.append(s)
            positions.append(next)
        }
        // Checked when they come back; a wrong one does no harm
        undone = try read(.undone, .undoneTimes)
        func player(_ k: Key) throws -> Player {
            let n = try c.decodeIfPresent(Int.self, forKey: k) ?? 0
            guard (0...8).contains(n) else { throw bad(k, "unknown player") }
            return n == 0 ? .person : .level(n)
        }
        white = try player(.white)
        black = try player(.black)
        whiteName = String((try c.decodeIfPresent(String.self, forKey: .whiteName) ?? "").prefix(250))
        blackName = String((try c.decodeIfPresent(String.self, forKey: .blackName) ?? "").prefix(250))
        let s = try c.decodeIfPresent(Double.self, forKey: .spent) ?? 0
        spent = s.isFinite ? max(0, s) : 0
        tags = Array((try c.decodeIfPresent([Tag].self, forKey: .tags) ?? []).prefix(PGN.mostTags))
        comments = try c.decodeIfPresent([Int: String].self, forKey: .comments) ?? [:]
        hints = max(0, try c.decodeIfPresent(Int.self, forKey: .hints) ?? 0)
        takenBack = max(0, try c.decodeIfPresent(Int.self, forKey: .takenBack) ?? 0)
        seed = try c.decodeIfPresent(UInt64.self, forKey: .seed) ?? 0
        created = Self.whole(Date(timeIntervalSince1970: min(max(try c.decodeIfPresent(Double.self, forKey: .created) ?? 0, -1e11), 1e11)))
        changed = Self.whole(Date(timeIntervalSince1970: min(max(try c.decodeIfPresent(Double.self, forKey: .changed) ?? 0, -1e11), 1e11)))
        settle(isAutomatic: false)
        if result == nil { result = try c.decodeIfPresent(Result.self, forKey: .result) }
        // A review can be made again, so a wrong one is only left out
        if let r = try? c.decodeIfPresent(Review.self, forKey: .review), r.isSound(for: self) { review = r }
    }
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(id, forKey: .id)
        if !isUsualStart { try c.encode(start.fen, forKey: .start) }
        func write(_ s: [Step], _ k: Key, _ t: Key) throws {
            if s.isEmpty { return }
            try c.encode(s.map(\.move.text).joined(separator: " "), forKey: k)
            let times = s.compactMap(\.times)
            if times.count == s.count { try c.encode(times, forKey: t) }
        }
        try write(steps, .moves, .times)
        try write(undone, .undone, .undoneTimes)
        func number(_ p: Player) -> Int { if case .level(let n) = p { n } else { 0 } }
        try c.encode(number(white), forKey: .white)
        try c.encode(number(black), forKey: .black)
        if !whiteName.isEmpty { try c.encode(whiteName, forKey: .whiteName) }
        if !blackName.isEmpty { try c.encode(blackName, forKey: .blackName) }
        try c.encodeIfPresent(clock, forKey: .clock)
        if spent > 0 { try c.encode(spent, forKey: .spent) }
        try c.encodeIfPresent(result, forKey: .result)
        if isImported { try c.encode(true, forKey: .isImported) }
        if !tags.isEmpty { try c.encode(tags, forKey: .tags) }
        if !comments.isEmpty { try c.encode(comments, forKey: .comments) }
        if hints > 0 { try c.encode(hints, forKey: .hints) }
        if takenBack > 0 { try c.encode(takenBack, forKey: .takenBack) }
        try c.encode(seed, forKey: .seed)
        try c.encode(created.timeIntervalSince1970, forKey: .created)
        try c.encode(changed.timeIntervalSince1970, forKey: .changed)
        try c.encodeIfPresent(review, forKey: .review)
    }
}
