import Foundation

/// Games as text, as nearly all chess programs write and read them.
public enum PGN {
    public static let mostBytes = 32 << 20, mostGames = 5_000, mostTags = 40, longestTag = 250, longestComment = 1_000, mostProblems = 1_000

    public struct Reading: Sendable {
        public var games: [Game] = []
        /// What was not taken, and why. Each is a sentence.
        public var problems: [String] = []
    }

    // MARK: Writing

    public static func text(_ g: Game) -> String {
        let result = g.result?.outcome.rawValue ?? "*"
        func name(_ s: Side) -> String {
            let n = g.givenName(s)
            if !n.isEmpty { return n }
            if case .level(let l) = g[s] { return "Novrin Chess, level \(l)" }
            return g.isImported ? "?" : "Player"
        }
        func tag(_ n: String) -> String? { g.tags.first { $0.name == n }?.value }
        var tags = [Tag("Event", tag("Event") ?? (g.isImported ? "?" : "Game at home")), Tag("Site", tag("Site") ?? "?"), Tag("Date", tag("Date") ?? (g.isImported ? "????.??.??" : date(g.created))), Tag("Round", tag("Round") ?? "?"),
                    Tag("White", name(.white)), Tag("Black", name(.black)), Tag("Result", result)]
        if !g.isUsualStart { tags += [Tag("SetUp", "1"), Tag("FEN", g.start.fen)] }
        if let c = g.clock, tag("TimeControl") == nil { tags.append(Tag("TimeControl", c.plus == 0 ? "\(c.base)" : "\(c.base)+\(c.plus)")) }
        if let e = g.result?.ending, e == .time || e == .timeWithoutMate, tag("Termination") == nil { tags.append(Tag("Termination", "time forfeit")) }
        let known = Set(tags.map(\.name))
        tags += g.tags.filter { !known.contains($0.name) }
        var out = tags.map { "[\($0.name) \"\(clean($0.value).replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\""))\"]\n" }.joined() + "\n"

        var words: [String] = []
        func comment(_ n: Int) -> Bool {
            guard let c = g.comments[n].map(clean), !c.isEmpty else { return false }
            words += "{\(c.replacingOccurrences(of: "}", with: ")"))}".split(separator: " ").map(String.init)
            return true
        }
        var isNumberNeeded = !comment(0) || true
        for n in g.steps.indices {
            let p = g.positions[n]
            if p.turn == .white { words.append("\(p.number).") } else if isNumberNeeded { words.append("\(p.number)...") }
            words.append(p.notation(g.steps[n].move))
            isNumberNeeded = comment(n + 1)
        }
        words.append(result)
        var line = ""
        for w in words {
            if !line.isEmpty, line.count + 1 + w.count > 79 { out += line + "\n"; line = "" }
            line += line.isEmpty ? w : " " + w
        }
        return out + line + "\n"
    }
    public static func text(_ games: [Game]) -> String { games.map(text).joined(separator: "\n") }
    /// One line, nothing that cannot be seen.
    private static func clean(_ s: String) -> String { String(String.UnicodeScalarView(s.unicodeScalars.map { $0.properties.generalCategory == .control || $0.properties.generalCategory == .lineSeparator || $0.properties.generalCategory == .paragraphSeparator ? " " : $0 })) }
    static func date(_ d: Date) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        let p = c.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d.%02d.%02d", p.year ?? 0, p.month ?? 0, p.day ?? 0)
    }

    // MARK: Reading

    /// `each`: takes every game as soon as it is read; then they are not collected, so a large file needs little memory.
    public static func read(_ data: Data, now: Date = Date(), each: ((Game) -> Void)? = nil) -> Reading {
        var out = Reading()
        guard data.count <= mostBytes else { out.problems = ["The file is larger than 32 MB."]; return out }
        var bytes = [UInt8](data)
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes.removeFirst(3) }
        if bytes.contains(0) { out.problems = ["This is not a text file with games."]; return out }
        // Old programs write Latin-1
        if String(bytes: bytes, encoding: .utf8) == nil { bytes = Array(String(String.UnicodeScalarView(bytes.map { UnicodeScalar($0) })).utf8) }
        var r = Reader(b: bytes), number = 0, good = 0
        while r.findGame() {
            if out.problems.count >= mostProblems { out.problems.append("There is too much in it that is no game. The rest of the file was left out."); break }
            if good >= mostGames { out.problems.append("Only the first \(mostGames) games were read. The rest of the file was left out."); break }
            number += 1
            let (game, problem) = r.game(now)
            if let game { good += 1; if let each { each(game) } else { out.games.append(game) } }
            if let problem { out.problems.append("Game \(number)\(problem)") }
        }
        if number == 0, out.problems.isEmpty { out.problems = ["No game was found in it."] }
        return out
    }

    private struct Reader {
        let b: [UInt8]
        var i = 0
        /// Here the comment is as long as it may be.
        private var fullNote: Int?

        init(b: [UInt8]) { self.b = b }

        private func isSpace(_ c: UInt8) -> Bool { c == 32 || (9...13).contains(c) }
        private func isLineStart(_ n: Int) -> Bool { n == 0 || b[n - 1] == 10 || b[n - 1] == 13 }
        private func text(_ r: Range<Int>) -> String { String(decoding: b[r], as: UTF8.self) }
        /// `[Event ` at the start of a line that follows an empty one: a new game, whatever was left open before.
        private func isNewGame(_ n: Int) -> Bool {
            guard b[n] == 91, isLineStart(n), b[n...].starts(with: Array("[Event ".utf8)) else { return false }
            var k = n - 1, lines = 0
            while k >= 0, isSpace(b[k]) { if b[k] == 10 || (b[k] == 13 && (k + 1 >= b.count || b[k + 1] != 10)) { lines += 1 }; k -= 1 }
            return k < 0 || lines >= 2
        }
        mutating func skipLine() { while i < b.count, b[i] != 10, b[i] != 13 { i += 1 } }
        /// Goes to the next thing that is not empty.
        mutating func findGame() -> Bool {
            while i < b.count {
                if isSpace(b[i]) { i += 1 } else if b[i] == 37, isLineStart(i) { skipLine() } else { return true }
            }
            return false
        }
        private func isEvent(_ n: Int) -> Bool { b[n] == 91 && isLineStart(n) && b[n...].starts(with: Array("[Event ".utf8)) }
        /// Leaves the rest of a wrong game: up to its result, or to the tags of the next one.
        private mutating func toNextGame() {
            // A result in a side line is not the end of the game
            var depth = 0
            while i < b.count {
                let c = b[i]
                if isEvent(i) { return }
                if c == 91, isLineStart(i), i + 1 < b.count, (65...90).contains(b[i + 1]) {
                    // Any other tag only after an empty line
                    var k = i - 1, lines = 0
                    while k >= 0, isSpace(b[k]) { if b[k] == 10 { lines += 1 }; k -= 1 }
                    if lines >= 2 { return }
                }
                if c == 123 { while i < b.count, b[i] != 125, !isNewGame(i) { i += 1 }; if i < b.count, b[i] == 125 { i += 1 }; continue }
                if c == 59 { skipLine(); continue }
                if c == 40 { depth += 1 } else if c == 41 { depth = max(0, depth - 1) }
                if isSpace(c) || c == 91 || c == 40 || c == 41 || c == 125 { i += 1; continue }
                let a = i
                while i < b.count, !isSpace(b[i]), !"{}()[;".utf8.contains(b[i]) { i += 1 }
                if depth == 0, ["1-0", "0-1", "1/2-1/2", "*"].contains(text(a..<min(i, a + 8))) { _ = notesAfterEnd(); return }
            }
        }
        /// What is said after the result still belongs to that game. A comment without an end goes up to the next game, never over it.
        private mutating func notesAfterEnd() -> (notes: [Range<Int>], isOpen: Bool) {
            var out: [Range<Int>] = []
            while findGame(), b[i] == 123 {
                var n = i + 1
                while n < b.count, b[n] != 125 { if isNewGame(n) { i = n; return (out, true) }; n += 1 }
                if n >= b.count { i = n; return (out, true) }
                if out.count < PGN.longestComment { out.append((i + 1)..<n) }
                i = n + 1
            }
            return (out, false)
        }

        /// `[Name "value"]`. Nil when it is not one; then the line is left out.
        private mutating func tag() -> Tag? {
            var n = i + 1
            while n < b.count, b[n] == 32 || b[n] == 9 { n += 1 }
            let from = n
            while n < b.count, b[n] != 34, b[n] != 10, b[n] != 13, b[n] != 93, !isSpace(b[n]) { n += 1 }
            let name = text(from..<n)
            while n < b.count, b[n] == 32 || b[n] == 9 { n += 1 }
            guard !name.isEmpty, name.utf8.count <= 60, name.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 95 }), n < b.count, b[n] == 34 else { skipLine(); return nil }
            n += 1
            var value: [UInt8] = []
            while n < b.count, b[n] != 34, b[n] != 10, b[n] != 13 {
                if b[n] == 92, n + 1 < b.count, b[n + 1] == 34 || b[n + 1] == 92 { n += 1 }
                if value.count < 4_000 { value.append(b[n]) }
                n += 1
            }
            if n < b.count, b[n] == 34 { n += 1 }
            while n < b.count, b[n] == 32 || b[n] == 9 { n += 1 }
            if n < b.count, b[n] == 93 { n += 1 }
            i = n
            return Tag(name, String(String(decoding: value, as: UTF8.self).prefix(longestTag)))
        }

        /// One game, or what is wrong with it. Always goes on by at least one letter.
        mutating func game(_ now: Date) -> (Game?, String?) {
            let from = i
            defer { if i == from { i += 1 } }
            var tags: [Tag] = [], isFull = false
            while findGame(), b[i] == 91 {
                if !tags.isEmpty, isNewGame(i) { break }
                if let t = tag() { if tags.count < mostTags { if !tags.contains(where: { $0.name == t.name }) { tags.append(t) } } else { isFull = true } }
            }
            func value(_ n: String) -> String? { tags.first { $0.name == n }.map(\.value) }
            let names = [value("White"), value("Black")].map { n in n.map { $0 == "?" ? "" : $0 } ?? "" }
            let who = names.allSatisfy(\.isEmpty) ? "" : " (\(names[0].isEmpty ? "?" : names[0]) – \(names[1].isEmpty ? "?" : names[1]))"
            func wrong(_ s: String) -> (Game?, String?) { (nil, "\(who): \(s)") }

            if let v = value("Variant"), !["standard", "chess", "from position", "normal", ""].contains(v.lowercased()) { toNextGame(); return wrong("“\(v.prefix(40))” is another kind of chess.") }
            var g: Game
            if let f = value("FEN") {
                do { g = Game(start: try Position(fen: f)) } catch { toNextGame(); return wrong("it begins from an impossible position. \(error.text)") }
            } else { g = Game() }
            // A position that is over before the first move has nothing to play
            g.isImported = true
            g.setResult(nil)
            var end: Outcome?, isEnded = false, depth = 0

            while i < b.count, !isEnded {
                let c = b[i]
                if isSpace(c) { i += 1; continue }
                if c == 37, isLineStart(i) { skipLine(); continue }
                switch c {
                case 91:
                    // Tags of the next game
                    if depth == 0 || isEvent(i) { isEnded = true } else { i += 1 }
                case 123:
                    let a = i + 1
                    i += 1
                    while i < b.count, b[i] != 125 { if isNewGame(i) { return wrong("a comment has no end.") }; i += 1 }
                    if i >= b.count { return wrong("a comment has no end.") }
                    if depth == 0 { note(a..<i, &g) }
                    i += 1
                case 59:
                    let a = i + 1
                    skipLine()
                    if depth == 0 { note(a..<i, &g) }
                case 40: depth += 1; i += 1
                case 41: depth = max(0, depth - 1); i += 1
                default:
                    let a = i
                    while i < b.count, !isSpace(b[i]), !"{}()[;".utf8.contains(b[i]) { i += 1 }
                    if i == a { i += 1; continue }
                    guard depth == 0 else { continue }
                    let word = text(a..<min(i, a + 40))
                    switch word {
                    case "1-0": end = .white; isEnded = true; continue
                    case "0-1": end = .black; isEnded = true; continue
                    case "1/2-1/2", "1/2", "½-½": end = .draw; isEnded = true; continue
                    case "*": isEnded = true; continue
                    default: break
                    }
                    if word.hasPrefix("$") || word.allSatisfy({ "!?+-=±∓⩲⩱∞".contains($0) }) && word != "--" { continue }
                    // `12.e4`, `12...`, but not `0-0`
                    var move = Substring(word)
                    if let dot = word.lastIndex(of: "."), word[..<dot].allSatisfy({ $0.isNumber || $0 == "." }) { move = word[word.index(after: dot)...] }
                    else if word.allSatisfy(\.isNumber), word != "00", word != "000" { continue }
                    if move.isEmpty || move == "e.p." || move == "ep" || move == "+" || move == "#" || move == "…" { continue }
                    let where_ = "move \(g.position.number)"
                    if g.steps.count >= Game.longest { toNextGame(); return wrong("it has more than \(Game.longest / 2) moves.") }
                    switch g.position.read(move) {
                    case .move(let m): if !g.play(m, isAutomatic: false) { toNextGame(); return wrong("\(where_), “\(move)” comes after the end of the game.") }
                    case .unknown: toNextGame(); return wrong("\(where_), “\(move)” is not a move.")
                    case .impossible: toNextGame(); return wrong("\(where_), “\(move)” is not possible.")
                    case .unclear: toNextGame(); return wrong("\(where_), “\(move)” can be more than one move.")
                    }
                }
            }
            if depth > 0 { return wrong("a side line has no end.") }
            var isOpen = false
            if isEnded {
                let (notes, open) = notesAfterEnd()
                for r in notes { note(r, &g) }
                isOpen = open
            }
            if g.steps.isEmpty, g.isUsualStart { return tags.isEmpty && end == nil ? (nil, ": this is not a game.") : wrong("it has no moves.") }
            if end == nil { end = value("Result").flatMap(Outcome.init(rawValue:)) }
            g.setResult(end.map { Result($0, .unknown) })
            g.whiteName = names[0]
            g.blackName = names[1]
            // `?` stands for not known; it is written again by itself
            g.tags = tags.filter { !["White", "Black", "Result", "SetUp", "FEN"].contains($0.name) && !(["Event", "Site", "Round", "Date"].contains($0.name) && $0.value.allSatisfy { "?.".contains($0) }) }
            g.created = value("Date").flatMap(day) ?? now
            g.changed = now
            if isOpen { return (g, "\(who): the comment after its result has no end. The game was read without it.") }
            return (g, isFull ? "\(who): it has more than \(mostTags) tags. The game was read, the other tags were left out." : nil)
        }
        private mutating func note(_ r: Range<Int>, _ g: inout Game) {
            let k = g.steps.count
            if g.comments[k] == nil { fullNote = nil } else if fullNote == k { return }
            // What programs write for themselves, such as clock times, is not for people
            var s = text(r.lowerBound..<min(r.upperBound, r.lowerBound + 8 * longestComment)), n = 0
            while let a = s.range(of: "[%"), let z = s.range(of: "]", range: a.upperBound..<s.endIndex), n < 50 { s.removeSubrange(a.lowerBound..<z.upperBound); n += 1 }
            s = s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard !s.isEmpty else { return }
            if g.comments[k] == nil { g.comments[k] = s } else { g.comments[k]! += " " + s }
            guard g.comments[k]!.utf8.count > longestComment else { return }
            // Counted in letters, but a letter with a thousand marks on it is not one
            let all = g.comments[k]!
            guard all.unicodeScalars.count >= longestComment else { return }
            g.comments[k] = String(String(String.UnicodeScalarView(all.unicodeScalars.prefix(2 * longestComment))).prefix(longestComment))
            fullNote = k
        }
        private func day(_ s: String) -> Date? {
            let p = s.split(separator: ".").map { Int($0) }
            guard let y = p.first ?? nil, (1_000...9_999).contains(y) else { return nil }
            var c = DateComponents()
            c.year = y; c.month = p.count > 1 ? p[1] ?? 1 : 1; c.day = p.count > 2 ? p[2] ?? 1 : 1; c.hour = 12
            guard (1...12).contains(c.month!), (1...31).contains(c.day!) else { return nil }
            return Calendar(identifier: .gregorian).date(from: c)
        }
    }
}
