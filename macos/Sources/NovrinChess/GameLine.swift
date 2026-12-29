import ChessCore
import Foundation

typealias Game = ChessCore.Game

extension Game {
    /// Who plays, in words.
    func name(_ s: Side) -> String {
        let n = givenName(s)
        if !n.isEmpty { return n }
        if case .level(let l) = self[s] { return "Level \(l), \(Level[l].name)" }
        return isImported ? "Unknown" : personSide != nil ? "You" : s.name
    }
}

/// What the list shows of a saved game.
struct GameLine: Identifiable, Equatable, Sendable {
    let id: String, white: String, black: String, result: String, about: String
    let created: Date, changed: Date
    let isImported: Bool, isOver: Bool
    /// The level that was beaten without a hint or not, or nil.
    let beaten: Int?, isAlone: Bool
    /// In small letters, for the search.
    let text: String

    init(_ g: Game) {
        id = g.id
        white = g.name(.white)
        black = g.name(.black)
        result = g.result?.outcome.rawValue.replacingOccurrences(of: "1/2", with: "½") ?? "running"
        created = g.created
        changed = g.changed
        isImported = g.isImported
        isOver = g.isOver
        if let s = g.personSide, !g.isImported, g.result?.outcome.winner == s, case .level(let n) = g[s.other] { beaten = n } else { beaten = nil }
        isAlone = g.hints == 0 && g.takenBack == 0
        let moves = (g.steps.count + 1) / 2, opening = Openings.name(g) ?? (g.isUsualStart ? nil : "Own position")
        let event = g.tags.first { $0.name == "Event" }?.value, date = g.tags.first { $0.name == "Date" }?.value
        about = [opening, moves == 1 ? "1 move" : "\(moves) moves", g.isImported ? event.flatMap { $0 == "?" ? nil : $0 } : nil, g.isImported ? date.flatMap { $0.hasPrefix("?") ? nil : $0 } : nil].compactMap { $0 }.joined(separator: " · ")
        text = [white, black, result, about, created.formatted(date: .long, time: .omitted), g.tags.map(\.value).joined(separator: " ")].joined(separator: " ").lowercased()
    }
}
