import Foundation

/// A position with one right way. The moves of the user and the answers take turns; the first and the last are the user's.
public struct Puzzle: Sendable, Equatable, Identifiable {
    public enum Goal: String, Sendable, CaseIterable, Codable { case mate1, mate2, mate3, win }
    public let id: Int, goal: Goal, difficulty: Int
    public let start: Position, moves: [Move]

    public var side: Side { start.turn }
    public var title: String {
        switch goal {
        case .mate1: "Mate in one"
        case .mate2: "Mate in two"
        case .mate3: "Mate in three"
        case .win: "Win a piece"
        }
    }
    /// One line of the list: `number|goal|difficulty|FEN|moves`.
    public init?(_ line: some StringProtocol) {
        let p = line.split(separator: "|")
        guard p.count == 5, let id = Int(p[0]), let goal = Goal(rawValue: String(p[1])), let d = Int(p[2]), (1...5).contains(d), let start = try? Position(fen: String(p[3])) else { return nil }
        let moves = p[4].split(separator: " ").compactMap { Move($0) }
        guard moves.count & 1 == 1 else { return nil }
        self.id = id; self.goal = goal; difficulty = d; self.start = start; self.moves = moves
    }
    public init(id: Int, goal: Goal, difficulty: Int, start: Position, moves: [Move]) { self.id = id; self.goal = goal; self.difficulty = difficulty; self.start = start; self.moves = moves }
    public var line: String { "\(id)|\(goal.rawValue)|\(difficulty)|\(start.fen)|\(moves.map(\.text).joined(separator: " "))" }
    /// From easy to hard.
    public static let all: [Puzzle] = PuzzleList.text.split(separator: "\n").compactMap { Puzzle($0) }
}
