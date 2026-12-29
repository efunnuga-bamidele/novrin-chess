import Foundation

/// What was solved and learned, and which game is on the board.
public struct Record: Codable, Equatable, Sendable {
    /// Numbers of puzzles. `solved` without help and at the first try is also in `clean`.
    public var solved: Set<Int> = [], clean: Set<Int> = []
    public var lessons: Set<String> = []
    public var table: String?
    public var puzzle: Int?
    public init() {}
    public static func joined(_ early: Record, _ late: Record) -> Record {
        var p = late
        p.solved.formUnion(early.solved)
        p.clean.formUnion(early.clean)
        p.lessons.formUnion(early.lessons)
        p.table = late.table ?? early.table
        p.puzzle = late.puzzle ?? early.puzzle
        return p
    }
}

public struct Settings: Codable, Equatable, Sendable {
    public enum Style: String, Codable, CaseIterable, Sendable { case carved, classic, simple }
    public enum Table: String, Codable, CaseIterable, Sendable { case walnut, meadow, slate }
    public enum Light: String, Codable, CaseIterable, Sendable { case system, light, dark }
    public enum Choice: String, Codable, CaseIterable, Sendable { case white, black, any }
    public var style = Style.carved, table = Table.walnut, light = Light.system
    public var hasNames = true, showsMoves = true, showsLast = true, warns = false, turnsBoard = false
    public var hasSound = true, volume = 0.5
    /// What was chosen for the last game.
    public var level = 2, isAlone = true, side = Choice.white
    public var clock: ClockRule?
    public init() {}
    /// Two files put together. The later one was begun with the usual values, so only what differs from them was chosen there.
    public static func joined(_ early: Settings, _ late: Settings) -> Settings {
        let usual = Settings()
        var s = late
        func take<T: Equatable>(_ k: WritableKeyPath<Settings, T>) { if late[keyPath: k] == usual[keyPath: k] { s[keyPath: k] = early[keyPath: k] } }
        take(\.style); take(\.table); take(\.light); take(\.hasNames); take(\.showsMoves); take(\.showsLast); take(\.warns); take(\.turnsBoard)
        take(\.hasSound); take(\.volume); take(\.level); take(\.isAlone); take(\.side); take(\.clock)
        return s
    }
    /// A setting that is missing or not known takes its usual value.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self), usual = Settings()
        func get<T: Decodable>(_ k: CodingKeys, _ usual: T) -> T { (try? c.decode(T.self, forKey: k)) ?? usual }
        style = get(.style, usual.style); table = get(.table, usual.table); light = get(.light, usual.light)
        hasNames = get(.hasNames, true); showsMoves = get(.showsMoves, true); showsLast = get(.showsLast, true); warns = get(.warns, false); turnsBoard = get(.turnsBoard, false)
        hasSound = get(.hasSound, true)
        let v = get(.volume, 0.5)
        volume = v.isFinite ? min(1, max(0, v)) : 0.5
        level = min(8, max(1, get(.level, 2))); isAlone = get(.isAlone, true); side = get(.side, .white)
        clock = (try? c.decodeIfPresent(ClockRule.self, forKey: .clock)).flatMap { $0 }.flatMap { $0.isSound ? $0 : nil }
    }
}
