import AppKit
import ChessCore
import Observation

/// Setting up a position by hand.
@MainActor @Observable final class EditorModel {
    enum Brush: Hashable { case hand, piece(Piece), eraser }
    private(set) var pieces: [Square: Piece]
    var turn: Side { didSet { check() } }
    /// Letters as in FEN. Only those that are possible count.
    var castling: Set<Character> { didSet { check() } }
    var brush = Brush.hand { didSet { picked = nil; refresh() } }
    var isTurned = false { didSet { refresh() } }
    private(set) var picked: Square?
    private(set) var position: Position
    /// Why it cannot be played.
    private(set) var refusal: String?
    var text = ""
    private var before: [[Square: Piece]] = []
    @ObservationIgnored let board = BoardView(frame: .zero)
    @ObservationIgnored private unowned let app: AppModel

    init(_ app: AppModel, _ p: Position) {
        self.app = app
        pieces = p.pieces
        turn = p.turn
        castling = Self.rights(p)
        position = p
        text = p.fen
        board.onPress = { [weak self] in self?.press($0, isDropped: $1) }
        board.onAway = { [weak self] s in self?.change { $0[s] = nil } }
        board.onErase = { [weak self] in if let s = self?.picked ?? self?.board.cursor { self?.change { $0[s] = nil } } }
        board.onEscape = { [weak self] in if self?.picked != nil { self?.picked = nil; self?.refresh() } else { self?.brush = .hand } }
        refresh()
    }
    private static func rights(_ p: Position) -> Set<Character> { Set([("K", Side.white, true), ("Q", .white, false), ("k", .black, true), ("q", .black, false)].filter { p.canCastle($0.1, short: $0.2) }.map { Character($0.0) }) }
    func press(_ s: Square, isDropped: Bool) {
        switch brush {
        case .piece(let p): change { $0[s] = $0[s] == p ? nil : p }
        case .eraser: change { $0[s] = nil }
        case .hand:
            if let from = picked, from != s { picked = nil; change { $0[s] = $0[from]; $0[from] = nil } } else if picked == s { picked = nil } else if pieces[s] != nil { picked = s }
            refresh()
        }
    }
    private func change(_ work: (inout [Square: Piece]) -> Void) {
        var new = pieces
        work(&new)
        picked = nil
        guard new != pieces else { refresh(); return }
        before.append(pieces)
        pieces = new
        check()
        app.sound(.move)
    }
    var canUndo: Bool { !before.isEmpty }
    func undo() { if let b = before.popLast() { pieces = b; picked = nil; check() } }
    func clear() { castling = []; change { $0 = $0.filter { $1.kind == .king } } }
    func usual() { turn = .white; castling = ["K", "Q", "k", "q"]; change { $0 = Position.start.pieces } }
    func turnBoard() { isTurned.toggle() }
    private func check() {
        do {
            position = try Position(pieces, turn: turn, castling: castling)
            text = position.fen
            refusal = position.isMate ? "This is mate already." : position.isStalemate ? "This is stalemate already." : position.hasTooFewPieces ? "Nobody can win with so few pieces." : nil
        } catch { refusal = error.text }
        refresh()
    }
    /// Takes a FEN text.
    func take(_ t: String) {
        do {
            let p = try Position(fen: t.trimmingCharacters(in: .whitespacesAndNewlines))
            before.append(pieces)
            pieces = p.pieces
            turn = p.turn
            castling = Self.rights(p)
            // With its counters and en passant
            position = p
            text = p.fen
        } catch { refusal = error.text }
        refresh()
    }
    func canCastle(_ c: Character) -> Bool {
        let s: Side = c.isUppercase ? .white : .black, r = s == .white ? 0 : 56
        return pieces[r + 4] == Piece(s, .king) && pieces[r + (c.uppercased() == "K" ? 7 : 0)] == Piece(s, .rook)
    }
    func refresh() {
        var s = BoardScene(id: "editor", pieces: pieces, settings: app.settings, isLight: app.isLight, isTurned: isTurned)
        s.picked = picked
        s.movable = brush == .hand ? Set(pieces.keys) : []
        s.name = "Board to set up"
        board.show(s, isDropped: false)
    }
}

/// A saved game that is looked at, and what the engine says about it.
@MainActor @Observable final class ReviewModel: Identifiable {
    private(set) var game: Game
    /// After so many half moves.
    private(set) var at = 0
    private(set) var isWorking = false
    private(set) var mistakes: [Review.Mistake] = []
    var isTurned: Bool { didSet { refresh() } }
    @ObservationIgnored let board = BoardView(frame: .zero)
    @ObservationIgnored private unowned let app: AppModel
    @ObservationIgnored private var job: Thinker.Job?
    @ObservationIgnored private var lastSaved = 0

    init(_ app: AppModel, _ g: Game) {
        self.app = app
        game = g
        at = g.steps.count
        isTurned = g.personSide == .black
        mistakes = g.review?.mistakes(in: g) ?? []
        lastSaved = g.review?.scores.count ?? 0
        board.onPress = { [weak self] _, _ in self?.step(1) }
        refresh()
    }
    var position: Position { game.positions[at] }
    var isDone: Bool { game.review?.isDone(for: game) == true }
    var progress: Double { Double(game.review?.scores.count ?? 0) / Double(game.positions.count) }
    /// Made with the move that comes next here, or with the last one.
    var next: Review.Mistake? { mistakes.first { $0.step == at } }
    var last: Review.Mistake? { mistakes.first { $0.step == at - 1 } }
    func goTo(_ n: Int) { at = min(game.steps.count, max(0, n)); refresh(); if at > 0 { app.announce(game.positions[at - 1].words(game.steps[at - 1].move)) } }
    func step(_ by: Int) { goTo(at + by) }
    func start() {
        guard !isWorking, !isDone else { return }
        isWorking = true
        let g = game
        job = app.thinker.start(.utility) { [weak self] e, stop in
            Review.make(for: g, engine: e, stop: stop) { r in Task { @MainActor in self?.take(r, for: g) } }
        } done: { [weak self] r in
            guard let self else { return }
            take(r, for: g)
            isWorking = false
            job = nil
            save()
            if isDone { app.announce("The review is ready.") }
        }
    }
    private func take(_ r: Review, for g: Game) {
        guard g.id == game.id, r.scores.count > game.review?.scores.count ?? 0 else { return }
        game.review = r
        mistakes = r.mistakes(in: game)
        refresh()
    }
    func save() { if let n = game.review?.scores.count, n != lastSaved { lastSaved = n; app.reviewed(game) } }
    func stop() { job?.cancel(); job = nil; isWorking = false; save() }
    func close() { stop() }
    func refresh() {
        var s = app.scene(game.id, position, last: at > 0 ? game.steps[at - 1].move : nil, isTurned: isTurned)
        if let m = next { s.arrows = [.init(move: game.steps[m.step].move, kind: .played), .init(move: m.better, kind: .better)] }
        s.name = "Board, \(game.name(.white)) against \(game.name(.black)), after \(at) half moves"
        board.show(s)
    }
}

/// The puzzle on the board.
@MainActor @Observable final class PuzzleModel {
    private(set) var now: Puzzle?
    private(set) var position = Position.start
    private(set) var step = 0
    private(set) var picked: Square?
    private(set) var promotion: AppModel.Promotion?
    /// 0: none, 1: the piece is shown, 2: the move.
    private(set) var help = 0
    private(set) var isClean = true
    private(set) var word: String?
    private(set) var isRight = true
    private(set) var typed = ""
    private var last: Move?
    @ObservationIgnored private var isAnswering = false
    @ObservationIgnored let board = BoardView(frame: .zero)
    @ObservationIgnored private unowned let app: AppModel

    init(_ app: AppModel) {
        self.app = app
        board.onPress = { [weak self] in self?.press($0, isDropped: $1) }
        board.onText = { [weak self] t in if let self, canPlay { typed = String((typed + t).prefix(12)) } }
        board.onErase = { [weak self] in if self?.typed.isEmpty == false { self?.typed.removeLast() } }
        board.onReturn = { [weak self] in self?.enter() ?? false }
        board.onEscape = { [weak self] in self?.letGo() }
    }
    var isSolved: Bool { now.map { step >= $0.moves.count } ?? false }
    private var canPlay: Bool { now != nil && !isSolved && !isAnswering && promotion == nil }
    /// The next one that is not solved, after this one or from the start.
    var nextOne: Puzzle? {
        let all = Puzzle.all, from = now.flatMap { n in all.firstIndex { $0.id == n.id } }.map { $0 + 1 } ?? 0
        return (all[from...] + all[..<from]).first { !app.record.solved.contains($0.id) && $0.id != now?.id }
    }
    func open(_ p: Puzzle) {
        now = p
        app.nowPuzzle(p.id)
        isClean = true
        again()
    }
    func again() {
        guard let p = now else { return }
        position = p.start
        step = 0
        last = nil
        picked = nil
        promotion = nil
        help = 0
        word = nil
        typed = ""
        isAnswering = false
        refresh()
    }
    func close() { now = nil; promotion = nil; typed = ""; isAnswering = false }
    func leave() { typed = ""; promotion = nil; picked = nil; refresh() }
    func letGo() { picked = nil; promotion = nil; typed = ""; refresh() }

    func press(_ s: Square, isDropped: Bool = false) {
        guard canPlay else { return }
        if let from = picked, from != s {
            let all = position.legalMoves(from: from).filter { $0.to == s }
            if all.count > 1 { promotion = .init(from: from, to: s); picked = nil; refresh(isDropped: isDropped); return }
            if let m = all.first { attempt(m, isDropped: isDropped); return }
        }
        if position[s]?.side == position.turn, picked != s, !isDropped { picked = s; refresh(); return }
        if let from = picked, from != s { app.sound(.no); board.refuse(from); word = AppModel.whyNot(position, from, s); isRight = false }
        if !isDropped { picked = nil }
        refresh()
    }
    func promote(_ k: Kind?) {
        guard let p = promotion else { return }
        promotion = nil
        if let k { attempt(Move(p.from, p.to, k)) } else { refresh() }
    }
    func enter() -> Bool {
        guard !typed.isEmpty else { return false }
        let t = typed
        typed = ""
        guard canPlay else { return true }
        if case .move(let m) = position.read(t) { attempt(m) } else { app.sound(.no); word = "“\(t)” is not possible here."; isRight = false }
        return true
    }
    private func attempt(_ m: Move, isDropped: Bool = false) {
        guard let p = now else { return }
        picked = nil
        guard m == p.moves[step] else {
            isClean = false
            isRight = false
            word = wrong(m, p)
            app.sound(.no)
            app.announce(word!)
            board.refuse(m.from)
            refresh()
            return
        }
        go(m, isDropped: isDropped)
        help = 0
        isRight = true
        if isSolved {
            word = p.goal == .win ? "Solved. The piece is yours." : "Solved. That is mate."
            app.solved(p, isClean: isClean)
            app.sound(.right)
            app.announce(word!)
            refresh()
            return
        }
        word = "Right. Go on."
        app.sound(position.isCheck ? .check : .move)
        // The answer comes after a moment
        isAnswering = true
        refresh(isDropped: isDropped)
        let at = step
        Task {
            try? await Task.sleep(for: .seconds(app.shortestThought + 0.1))
            guard isAnswering, now?.id == p.id, step == at else { return }
            isAnswering = false
            let a = p.moves[step], words = position.words(a)
            go(a)
            app.sound(position.isCheck ? .check : .move)
            app.announce(words)
            refresh()
        }
    }
    private func go(_ m: Move, isDropped: Bool = false) {
        guard let next = position.after(m) else { return }
        position = next
        last = m
        step += 1
        if isDropped { refresh(isDropped: true) }
    }
    private func wrong(_ m: Move, _ p: Puzzle) -> String {
        let left = (p.moves.count - step + 1) / 2, q = position.after(m)
        if q?.isStalemate == true { return "That would be stalemate, a draw." }
        switch p.goal {
        case .win: return "There is something better."
        default: return left == 1 ? (q?.isCheck == true ? "Check, but not mate." : "That is not mate.") : "This does not force mate in \(left)."
        }
    }
    func askHelp() {
        guard canPlay, help < 2, let p = now else { return }
        help += 1
        isClean = false
        isRight = true
        let m = p.moves[step]
        word = help == 1 ? "Look at the \(position[m.from]!.kind.name) on \(Squares.name(m.from))." : "\(position.notation(m)) is the move."
        app.announce(word!)
        refresh()
    }
    func refresh(isDropped: Bool = false) {
        guard let p = now else { return }
        var s = app.scene("puzzle \(p.id)", position, last: last, isTurned: p.side == .black)
        if canPlay || promotion != nil {
            s.picked = picked ?? promotion?.from ?? (help == 1 ? p.moves[step].from : nil)
            if canPlay { s.movable = Set(position.pieces.filter { $1.side == position.turn }.keys) }
            if let from = picked { s.targets = position.legalMoves(from: from).reduce(into: [:]) { $0[$1.to] = position.isCapture($1) } }
            if help == 2 { s.arrows = [.init(move: p.moves[step], kind: .hint)] }
        }
        s.name = "Puzzle, \(p.title), \(p.side.name) to move"
        board.show(s, isDropped: isDropped)
    }
}

/// The lesson on the board.
@MainActor @Observable final class LessonModel {
    private(set) var now: Lesson?
    private(set) var step = 0
    private(set) var pieces: [Square: Piece] = [:]
    /// Nil on boards where one piece moves alone.
    private(set) var position: Position?
    private(set) var picked: Square?
    private(set) var promotion: AppModel.Promotion?
    private(set) var word: String?
    private(set) var isDone = false
    private var stars: Set<Square> = []
    private var last: Move?
    private var played = 0
    /// For the endings that are played to mate.
    private var past: [UInt64] = []
    @ObservationIgnored private var isAnswering = false
    @ObservationIgnored let board = BoardView(frame: .zero)
    @ObservationIgnored private unowned let app: AppModel

    init(_ app: AppModel) {
        self.app = app
        board.onPress = { [weak self] in self?.press($0, isDropped: $1) }
        board.onEscape = { [weak self] in self?.picked = nil; self?.promotion = nil; self?.refresh() }
    }
    var one: Lesson.Step? { now?.steps[step] }
    var isLast: Bool { now.map { step == $0.steps.count - 1 } ?? true }
    var nextLesson: Lesson? { now.flatMap { n in Lesson.all.firstIndex { $0.id == n.id } }.flatMap { Lesson.all.indices.contains($0 + 1) ? Lesson.all[$0 + 1] : nil } }
    func open(_ l: Lesson, at n: Int = 0) { now = l; go(to: n) }
    func close() { stop(); now = nil }
    /// Another page is opened. The step stays as it is; an answer that was looked for is looked for again afterwards.
    func leave() {
        if isAnswering, one?.goal == .win { app.thinker.cancel() }
        picked = nil
        promotion = nil
        refresh()
    }
    func comeBack() { if isAnswering, one?.goal == .win, let p = position, p.turn == .black { think(p) } }
    private func stop() { if isAnswering { app.thinker.cancel(); isAnswering = false; again() } }
    func go(to n: Int) {
        guard let l = now, l.steps.indices.contains(n) else { return }
        step = n
        again()
    }
    func again() {
        guard let s = one else { return }
        if isAnswering { app.thinker.cancel() }
        isAnswering = false
        pieces = s.pieces
        position = s.position
        stars = if case .reach(let all) = s.goal { Set(all) } else { [] }
        last = nil
        picked = nil
        promotion = nil
        word = nil
        isDone = false
        stuck = false
        played = 0
        past = []
        refresh()
    }
    /// Where the piece that moves alone stands.
    private var alone: Square? { position == nil ? last?.to ?? one?.from : nil }
    private func ways(_ from: Square) -> [Square: Bool] {
        if let p = position { return p.legalMoves(from: from).reduce(into: [:]) { $0[$1.to] = p.isCapture($1) } }
        guard from == alone else { return [:] }
        // The king never goes where a pawn could take him
        let safe = Lesson.ways(from, pieces).filter { to in
            guard pieces[from]?.kind == .king else { return true }
            var next = pieces
            next[to] = next.removeValue(forKey: from)
            return !next.contains { $1.side == .black && $1.kind == .pawn && Squares.rank($0) == Squares.rank(to) + 1 && abs(Squares.file($0) - Squares.file(to)) == 1 }
        }
        return safe.reduce(into: [:]) { $0[$1] = pieces[$1] != nil }
    }
    private var canPlay: Bool { one != nil && !isDone && !stuck && !isAnswering && promotion == nil }

    func press(_ s: Square, isDropped: Bool = false) {
        guard canPlay else { return }
        if let from = picked, from != s, ways(from)[s] != nil {
            if let p = position, p.legalMoves(from: from).filter({ $0.to == s }).count > 1 { promotion = .init(from: from, to: s); picked = nil; refresh(isDropped: isDropped); return }
            play(Move(from, s), isDropped: isDropped)
            return
        }
        let isOwn = position.map { $0[s]?.side == $0.turn } ?? (s == alone)
        if isOwn, picked != s, !isDropped { picked = s; refresh(); return }
        if let from = picked, from != s {
            app.sound(.no)
            board.refuse(from)
            word = position.map { AppModel.whyNot($0, from, s) } ?? "The \(pieces[from]?.kind.name ?? "piece") cannot go there."
        }
        if !isDropped { picked = nil }
        refresh()
    }
    func promote(_ k: Kind?) {
        guard let p = promotion else { return }
        promotion = nil
        if let k { play(Move(p.from, p.to, k)) } else { refresh() }
    }
    private func finish() {
        isDone = true
        word = one?.done
        app.sound(.right)
        app.announce(word ?? "")
        if isLast, let now { app.learned(now) }
        refresh()
    }
    private func play(_ m: Move, isDropped: Bool = false) {
        guard let s = one else { return }
        picked = nil
        word = nil
        guard let p = position else {
            let takes = pieces[m.to] != nil
            pieces[m.to] = pieces.removeValue(forKey: m.from)
            last = m
            stars.remove(m.to)
            app.sound(takes ? .take : .move)
            let isAll = s.goal == .takeAll ? !pieces.contains { $1.side == .black } : stars.isEmpty
            if isAll { finish() } else if Lesson.isStuck(m.to, pieces, stars: stars) { over("The pawn cannot go back, so it cannot do it any more. Try again.") } else { refresh(isDropped: isDropped) }
            return
        }
        guard let q = p.after(m) else { return }
        func show() { position = q; pieces = q.pieces; last = m; app.sound(q.isCheck ? .check : p.isCastling(m) ? .castle : p.isCapture(m) ? .take : .move) }
        switch s.goal {
        case .moves(let all):
            guard m == all[played] else { app.sound(.no); board.refuse(m.from); word = "That is possible, but not what is asked here. Try again."; app.announce(word!); refresh(); return }
            show()
            played += 1
            if played >= all.count { finish(); return }
            refresh(isDropped: isDropped)
            answer { all[self.played] }
        case .mate:
            guard q.isMate else { app.sound(.no); board.refuse(m.from); word = q.isStalemate ? "That would be stalemate, a draw. Try again." : q.isCheck ? "Check, but not mate. Try again." : "That is not mate. Try again."; app.announce(word!); refresh(); return }
            show()
            finish()
        case .win:
            past.append(p.key)
            show()
            if q.isMate { finish(); return }
            refresh(isDropped: isDropped)
            if q.isStalemate || q.hasTooFewPieces { over(q.isStalemate ? "Stalemate: Black has no legal move, so it is a draw. Try again." : "Now nobody can win any more. Try again."); return }
            isAnswering = true
            think(q)
        default: break
        }
    }
    /// The other side looks for its move.
    private func think(_ q: Position) {
        let past = past
        app.thinker.start { e, stop in e.search(q, past: past, limit: Limit(nodes: 20_000), stop: stop).move } done: { [weak self] a in
            guard let self, isAnswering, position?.key == q.key, let a else { return }
            self.past.append(q.key)
            answer(isPlaying: true) { a }
        }
    }
    private func over(_ t: String) { word = t; app.sound(.no); app.announce(t); isDone = false; isAnswering = false; promotion = nil; picked = nil; stuck = true; refresh() }
    /// A draw was reached; only a new try helps.
    private(set) var stuck = false
    private func answer(isPlaying: Bool = false, _ find: @escaping () -> Move) {
        isAnswering = true
        let at = position?.key
        Task {
            try? await Task.sleep(for: .seconds(app.shortestThought))
            guard isAnswering, position?.key == at, let p = position else { return }
            let a = find()
            guard let q = p.after(a) else { isAnswering = false; return }
            app.sound(q.isCheck ? .check : p.isCapture(a) ? .take : .move)
            app.announce(p.words(a))
            position = q
            pieces = q.pieces
            last = a
            played += 1
            isAnswering = false
            if q.hasTooFewPieces { over("Now nobody can win any more. Try again.") } else if isPlaying, past.count > 100 { over("Fifty moves without mate are a draw. Try again.") }
            refresh()
        }
    }
    func refresh(isDropped: Bool = false) {
        guard let l = now, one != nil else { return }
        var s = BoardScene(id: "lesson \(l.id) \(step)", pieces: pieces, settings: app.settings, isLight: app.isLight)
        s.showsTargets = true
        if let p = position { s.show(p, last: last, showsLast: app.settings.showsLast) } else { s.last = app.settings.showsLast ? last : nil }
        s.stars = stars
        if canPlay || promotion != nil {
            s.picked = picked ?? promotion?.from
            if canPlay { s.movable = position.map { p in Set(p.pieces.filter { $1.side == p.turn }.keys) } ?? Set([alone].compactMap { $0 }) }
            if let from = picked { s.targets = ways(from) }
        }
        s.name = "Lesson, \(l.title)"
        board.show(s, isDropped: isDropped)
    }
}
