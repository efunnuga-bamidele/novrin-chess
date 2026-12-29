import AppKit
import ChessCore
import Observation

/// Everything the window shows and every step that can be taken in it.
@MainActor @Observable final class AppModel {
    enum Page: String { case play, puzzles, games, lessons, settings }
    /// A short word over the board that goes away by itself, or stays when something must be known.
    struct Notice: Equatable { var text: String; var isLasting = false }
    enum Question: Equatable { case resign, draw, delete([String]) }
    struct Promotion: Equatable { var from: Square, to: Square }

    var page = Page.play { didSet { if page != oldValue { pageChanged() } } }
    /// The game on the board.
    private(set) var game: Game?
    /// An earlier position is shown: after so many half moves. Nil: now.
    private(set) var look: Int?
    private(set) var picked: Square?
    private(set) var hint: Move?
    private(set) var promotion: Promotion?
    /// A move that is being looked at before it is played, and what was found.
    private(set) var checking: Move?
    private(set) var warning: Warning?
    private(set) var question: Question?
    private(set) var isPaused = false
    private(set) var isThinking = false
    private(set) var isHinting = false
    private(set) var notice: Notice?
    private(set) var typed = ""
    var isTurned = false { didSet { refresh() } }
    /// The panel for a new game is open.
    var isChoosing = false { didSet { if isChoosing != oldValue { settled() } } }
    /// Where the next game starts. Nil: as usual.
    var start: Position?
    private(set) var editor: EditorModel?
    /// The clocks, as they are shown.
    private(set) var clocks: [Side: String] = [:]
    private(set) var isShort = false

    var settings = Settings() { didSet { if settings != oldValue { save(Self.settingName) { try settingShelf.save(settings) }; refresh() } } }
    private(set) var record = Record() { didSet { if record != oldValue { save(Self.recordName) { try recordShelf.save(record) } } } }
    /// All saved games, the last changed first.
    private(set) var lines: [GameLine] = []
    private(set) var isLoading = true
    private(set) var isImporting = false
    /// About saved files. Shown until it is closed.
    private(set) var troubles: [String] = []
    var isSystemLight = false { didSet { if isSystemLight != oldValue { refresh() } } }

    /// A saved game that is looked at under Games.
    private(set) var review: ReviewModel?
    @ObservationIgnored private(set) var puzzles: PuzzleModel!
    @ObservationIgnored private(set) var lessons: LessonModel!

    @ObservationIgnored let board = BoardView(frame: .zero)
    @ObservationIgnored let player: SoundPlayer
    @ObservationIgnored let thinker = Thinker()
    @ObservationIgnored let store: GameStore
    @ObservationIgnored private let recordShelf: Shelf<Record>
    @ObservationIgnored private let settingShelf: Shelf<Settings>
    @ObservationIgnored private var timer: Timer?
    /// When the time was last added up. Nil while the clock rests.
    @ObservationIgnored private var since: Double?
    @ObservationIgnored private var spent = 0.0
    @ObservationIgnored private var noticeEnd: Task<Void, Never>?
    @ObservationIgnored private var cannotSave: Set<String> = []
    /// Games that could not be saved. Tried again with every save.
    @ObservationIgnored private var unsaved: [String: Game] = [:]
    @ObservationIgnored private var deleted: Set<String> = []
    /// The window can be seen.
    @ObservationIgnored var isWatched = false { didSet { if isWatched != oldValue { settled() } } }
    @ObservationIgnored var startNumber: () -> UInt64 = { UInt64.random(in: 0 ... UInt64.max >> 12) }
    /// The computer waits at least so long, so its move can be followed.
    @ObservationIgnored var shortestThought = 0.45
    private static let recordName = "progress", settingName = "settings", gameName = "games"

    init(folder: URL, isReal: Bool) {
        player = SoundPlayer(isReal: isReal)
        store = GameStore(folder: folder.appendingPathComponent("games"))
        recordShelf = Shelf(folder: folder, name: Self.recordName)
        settingShelf = Shelf(folder: folder, name: Self.settingName)
        let r = recordShelf.load(join: Record.joined), s = settingShelf.load(join: Settings.joined)
        record = r.value ?? Record()
        settings = s.value ?? Settings()
        for (name, t) in [("puzzles and lessons", r.troubles), ("settings", s.troubles)].flatMap({ n, all in all.map { (n, $0) } }) { troubles.append(Self.words(t, "The file with your \(name)")) }
        if recordShelf.isUnsaved { save(Self.recordName) { try recordShelf.save(record) } }
        if settingShelf.isUnsaved { save(Self.settingName) { try settingShelf.save(settings) } }
        if let id = record.table {
            let (g, t) = store.load(id)
            if let t { troubles.append(Self.words(t, "The game that was on the board")) }
            if let g { put(g) }
        }
        puzzles = PuzzleModel(self)
        lessons = LessonModel(self)
        board.onPress = { [weak self] in self?.press($0, isDropped: $1) }
        board.onText = { [weak self] in self?.type($0) }
        board.onErase = { [weak self] in self?.erase() }
        board.onReturn = { [weak self] in self?.enter() ?? false }
        board.onEscape = { [weak self] in self?.letGo() }
        loadLines()
        refresh()
    }
    private nonisolated static func words(_ t: Trouble, _ what: String) -> String {
        switch t {
        case .damaged(let kept): "\(what) is damaged. It is kept as “\(kept)”, and the app goes on without it."
        case .newer: "\(what) was saved by a newer version of this app. It stays untouched."
        case .unreadable(let why): "\(what) cannot be read, and was not touched. \(why)"
        case .two: "\(what) was there twice. The app put both together. The older one is kept beside it."
        }
    }

    // MARK: Looking

    var isLight: Bool { settings.light == .system ? isSystemLight : settings.light == .light }
    /// The clock runs and the computer may think.
    var isRunning: Bool { game?.isOver == false && page == .play && isWatched && !isPaused && !isChoosing && editor == nil && question == nil && warning == nil && checking == nil }
    /// A person is on the move and may do something.
    var canPlay: Bool { game.map { !$0.isOver && $0[$0.turn].isPerson } == true && !isPaused && !isChoosing && editor == nil && question == nil && warning == nil && checking == nil && promotion == nil && look == nil }
    /// The table can be used, whoever is on the move.
    var isFree: Bool { game != nil && !isPaused && !isChoosing && editor == nil && question == nil && warning == nil && checking == nil && promotion == nil }
    var isShownTurned: Bool { settings.turnsBoard && game.map { $0.white.isPerson && $0.black.isPerson && !$0.isOver } == true ? game!.turn == .black : isTurned }
    var wins: [Int: Int] { lines.reduce(into: [:]) { if let n = $1.beaten { $0[n, default: 0] += 1 } } }

    func scene(_ id: String, _ p: Position, last: Move?, isTurned: Bool) -> BoardScene {
        var s = BoardScene(id: id, settings: settings, isLight: isLight, isTurned: isTurned)
        s.show(p, last: last, showsLast: settings.showsLast)
        return s
    }
    /// Every change of what is seen comes through here.
    func refresh(isDropped: Bool = false) {
        puzzles?.refresh()
        lessons?.refresh()
        review?.refresh()
        editor?.refresh()
        guard let g = game else { return }
        var s: BoardScene
        if let n = look {
            s = scene(g.id, g.positions[n], last: n > 0 ? g.steps[n - 1].move : nil, isTurned: isShownTurned)
        } else if let m = checking ?? warning?.move, let p = g.position.after(m) {
            s = scene(g.id, p, last: m, isTurned: isShownTurned)
        } else {
            let p = g.position
            s = scene(g.id, p, last: g.steps.last?.move, isTurned: isShownTurned)
            if canPlay || promotion != nil {
                s.picked = picked ?? promotion?.from
                if canPlay { s.movable = Set(p.pieces.filter { $1.side == p.turn }.keys) }
                if let from = picked { s.targets = p.legalMoves(from: from).reduce(into: [:]) { $0[$1.to] = p.isCapture($1) } }
            }
            if let hint { s.arrows = [.init(move: hint, kind: .hint)] }
        }
        s.isHidden = isPaused
        s.name = "Board, \(g.name(.white)) against \(g.name(.black)). " + (g.result?.words ?? "\(g.turn.name) to move")
        board.show(s, isDropped: isDropped)
    }

    // MARK: Moves of a person

    func press(_ s: Square, isDropped: Bool = false) {
        if look != nil { goTo(nil); return }
        guard canPlay, let g = game else { return }
        let p = g.position
        if let from = picked, from != s {
            let all = p.legalMoves(from: from).filter { $0.to == s }
            if all.count > 1 { promotion = Promotion(from: from, to: s); picked = nil; refresh(isDropped: isDropped); return }
            if let m = all.first { commit(m, isDropped: isDropped); return }
        }
        if p[s]?.side == p.turn, picked != s, !isDropped { picked = s; notice = nil; refresh(); return }
        if let from = picked, from != s {
            sound(.no)
            board.refuse(from)
            say(Self.whyNot(p, from, s))
        }
        if isDropped { refresh(); return }
        picked = nil
        refresh()
    }
    /// Why a piece cannot go there, for those who learn.
    static func whyNot(_ p: Position, _ from: Square, _ to: Square) -> String {
        guard let piece = p[from] else { return "There is no piece." }
        if p[to]?.side == piece.side { return "Your own piece stands there." }
        if Lesson.ways(from, p.pieces).contains(to) { return p.isCheck ? "Your king is in check. That does not help him." : piece.kind == .king ? "The king would be in check there." : "Then your king would be in check." }
        return "The \(piece.kind.name) cannot go there."
    }
    func promote(_ k: Kind?) {
        guard let p = promotion else { return }
        promotion = nil
        if let k { commit(Move(p.from, p.to, k)) } else { settled() }
    }
    /// A move of a person: first the warning, if it is wanted, then it is played.
    private func commit(_ m: Move, isDropped: Bool = false) {
        keepTime()
        guard let g = game, !g.isOver, g.position.isLegal(m) else { return }
        picked = nil
        typed = ""
        guard settings.warns else { play(m, isDropped: isDropped); return }
        checking = m
        hint = nil
        settled(isDropped: isDropped)
        isHinting = false
        thinker.start { e, stop in Warning.check(g, m, engine: e, stop: stop) } done: { [weak self] w in
            guard let self, checking == m, game?.id == g.id, game?.steps == g.steps else { return }
            checking = nil
            if let w { warning = w; announce("Look again? " + (w.reason ?? "This move makes your game much worse.")); sound(.no); settled() } else { play(m) }
        }
    }
    func answerWarning(playsIt: Bool) {
        guard let w = warning else { return }
        warning = nil
        if playsIt { play(w.move) } else { settled() }
    }
    func type(_ t: String) { if canPlay { typed = String((typed + t).prefix(12)); notice = nil } }
    func erase() { if !typed.isEmpty { typed.removeLast() } }
    func enter() -> Bool {
        guard !typed.isEmpty else { return false }
        guard canPlay, let g = game else { typed = ""; return true }
        let t = typed
        typed = ""
        switch g.position.read(t) {
        case .move(let m): commit(m)
        case .unknown: sound(.no); say("“\(t)” is not a move. Write e4, Nf3, O-O or e2e4.")
        case .impossible: sound(.no); say("\(t) is not possible here.")
        case .unclear: sound(.no); say("More than one piece can do \(t). Say which one, for example Nbd2.")
        }
        return true
    }

    // MARK: The game goes on

    private func play(_ m: Move, isDropped: Bool = false) {
        // First the time: it may end the game
        keepTime()
        guard var g = game, !g.isOver else { return }
        let p = g.position
        g.spent = spent
        guard g.play(m) else { settled(); return }
        spent = 0
        game = g
        let words = p.words(m)
        sound(g.isOver ? .end : g.position.isCheck ? .check : p.isCastling(m) ? .castle : p.isCapture(m) ? .take : .move)
        announce(words + (g.result.map { ". " + $0.words } ?? ""))
        changed(isDropped: isDropped)
    }
    /// The game changed: it is saved, and what belonged to the last position goes away.
    private func changed(isDropped: Bool = false) {
        look = nil
        picked = nil
        hint = nil
        promotion = nil
        warning = nil
        checking = nil
        notice = nil
        typed = ""
        game?.changed = Date()
        saveGame()
        thinker.cancel()
        isThinking = false
        isHinting = false
        settled(isDropped: isDropped)
    }
    /// After every change: clock and computer run when they should, and rest otherwise.
    private func settled(isDropped: Bool = false) {
        runClock()
        if isThinking, !isRunning { thinker.cancel(); isThinking = false }
        if isHinting, !canPlay || page != .play { thinker.cancel(); isHinting = false }
        if checking != nil, page != .play || !isWatched || isPaused || isChoosing || editor != nil { thinker.cancel(); checking = nil }
        think()
        refresh(isDropped: isDropped)
    }
    private func think() {
        guard isRunning, !isThinking, let g = game, case .level(let n) = g[g.turn] else { return }
        isThinking = true
        isHinting = false
        let level = Level[n], began = CACurrentMediaTime()
        let most = g.clock.map { level.seconds(left: max(0, g.left(g.turn)! + g.spent - spent), plus: Double($0.plus)) }
        thinker.start { e, stop in
            // What a hint or a warning found would make a weaker level stronger
            if n < 8 { e.forget() }
            return level.move(in: g, engine: e, seconds: most, stop: stop)
        } done: { [weak self] m in
            Task { @MainActor in
                guard let self else { return }
                let wait = self.shortestThought - (CACurrentMediaTime() - began)
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                guard self.isThinking, self.isRunning, !self.thinker.isBusy, let m, self.game?.id == g.id, self.game?.steps == g.steps else { return }
                self.isThinking = false
                self.play(m)
            }
        }
    }
    /// The computer plays the best it has found so far.
    func hurry() { if isThinking { thinker.job?.hurry() } }

    func askHint() {
        guard canPlay, !isHinting, hint == nil, let g = game else { return }
        isHinting = true
        thinker.start { e, stop in e.search(g.position, past: g.past(), limit: Limit(seconds: 1), stop: stop) } done: { [weak self] f in
            guard let self, isHinting else { return }
            isHinting = false
            guard canPlay, game?.id == g.id, game?.steps == g.steps, let m = f.move else { return }
            hint = m
            picked = nil
            game?.hints += 1
            saveGame()
            say("Hint: \(g.position.words(m, withSide: false))", lasting: true)
            refresh()
        }
    }
    var canTakeBack: Bool {
        guard isFree, let g = game, !g.isImported else { return false }
        return stepsBack(g) > 0
    }
    /// Back to where the person moved last.
    private func stepsBack(_ g: Game) -> Int {
        guard let s = g.personSide else { return min(1, g.steps.count) }
        // Not over the first move when the computer made it
        return (0..<g.steps.count).reversed().first { g.positions[$0].turn == s }.map { g.steps.count - $0 } ?? 0
    }
    func takeBack() {
        keepTime()
        guard canTakeBack, var g = game else { return }
        let n = stepsBack(g), wasOver = g.isOver
        g.takeBack(n)
        // The finished game stays as it is; this is another one
        if wasOver { g.branch(); g.created = Date() }
        spent = 0
        game = g
        changed()
        if wasOver { say("The finished game stays under Games. This is a new one from here.") }
    }
    var canBringBack: Bool { isFree && game.map { !$0.undone.isEmpty && !$0.isOver } == true }
    func bringBack() {
        keepTime()
        guard canBringBack, var g = game else { return }
        g.bringBack()
        while let s = g.personSide, g.turn != s, !g.undone.isEmpty, !g.isOver { g.bringBack() }
        spent = 0
        game = g
        changed()
    }
    func pause() {
        keepTime()
        guard let g = game, !g.isOver, question == nil, warning == nil, !isChoosing, editor == nil else { return }
        isPaused.toggle()
        promotion = nil
        look = nil
        picked = nil
        typed = ""
        if isPaused { saveGame() }
        settled()
    }
    /// What Esc does: the nearest thing goes away.
    func letGo() {
        if question != nil { question = nil; settled() } else if warning != nil { answerWarning(playsIt: false) } else if promotion != nil { promote(nil) } else if look != nil { goTo(nil) }
        else { picked = nil; hint = nil; typed = ""; notice = nil; refresh() }
    }
    func ask(_ q: Question) {
        switch q {
        case .resign: guard isFree, game?.isOver == false, game?.steps.isEmpty == false else { return }
        case .draw: guard isFree, let g = game, !g.isOver, g.personSide == nil, !g.steps.isEmpty else { return }
        case .delete(let ids): guard !ids.isEmpty else { return }
        }
        question = q
        settled()
    }
    func answer(_ isYes: Bool) {
        guard let q = question else { return }
        question = nil
        guard isYes else { settled(); return }
        switch q {
        case .resign, .draw:
            keepTime()
            game?.spent = spent
            if q == .draw { game?.agreeDraw() } else if let g = game { game?.resign(g.personSide ?? g.turn) }
            sound(.end)
            announce(game?.result?.words ?? "")
            changed()
        case .delete(let ids): delete(ids); settled()
        }
    }
    /// Shows an earlier position, or the present one.
    func goTo(_ n: Int?) {
        guard let g = game, !isPaused, promotion == nil, warning == nil, checking == nil else { return }
        look = n.flatMap { $0 >= g.steps.count || $0 < 0 ? nil : $0 }
        picked = nil
        settled()
    }
    func step(_ by: Int) {
        if page == .games { review?.step(by) } else if page == .play, let g = game { goTo(max(0, (look ?? g.steps.count) + by)) }
    }

    // MARK: Starting

    /// Opens the panel for a new game, perhaps with a position.
    func choose(from p: Position? = nil) {
        start = p == .start ? nil : p
        editor = nil
        question = nil
        page = .play
        isChoosing = true
        settled()
    }
    func begin() {
        keepTime()
        saveGame()
        var g = Game(start: start ?? .start, clock: settings.clock), dice = Dice(startNumber())
        g.seed = dice.next() >> 12
        if settings.isAlone {
            let me: Side = settings.side == .any ? (dice.below(2) == 0 ? .white : .black) : settings.side == .white ? .white : .black
            g[me.other] = .level(settings.level)
        }
        g.created = Date()
        g.changed = g.created
        // Nothing to play there
        guard !g.isOver else { say("This position is already decided: \(g.result!.words)"); return }
        start = nil
        isChoosing = false
        put(g)
        changed()
    }
    /// Puts a game on the board. The one before is saved.
    private func put(_ g: Game) {
        look = nil; picked = nil; hint = nil; promotion = nil; warning = nil; checking = nil; notice = nil; typed = ""
        isPaused = false
        thinker.cancel()
        isThinking = false
        isHinting = false
        since = nil
        spent = g.spent
        game = g
        isTurned = g.personSide == .black
        showClocks()
    }
    /// Goes on with a saved game that is not over.
    func goOn(_ g: Game) {
        guard !g.isOver, !g.isImported else { return }
        if game?.id != g.id { keepTime(); saveGame(); put(g); record.table = g.id }
        question = nil
        isChoosing = false
        editor = nil
        page = .play
        settled()
    }
    /// Another game with the same players.
    func again() {
        if let g = game {
            settings.isAlone = g.personSide != nil
            settings.clock = g.clock
            if let s = g.personSide, case .level(let n) = g[s.other] { settings.level = n; if settings.side != .any { settings.side = s.other == .white ? .white : .black } }
        }
        start = nil
        begin()
    }
    func edit() {
        editor = EditorModel(self, start ?? .start)
        settled()
    }
    func closeEditor(with p: Position?) {
        if let p { start = p == .start ? nil : p }
        editor = nil
        settled()
    }

    private func pageChanged() {
        keepTime()
        saveGame()
        question = nil
        notice = nil
        if page != .games { review?.close(); review = nil }
        if page != .play { typed = ""; picked = nil; hint = nil; promotion = nil }
        if page != .lessons { lessons.leave() } else { lessons.comeBack() }
        if page != .puzzles { puzzles.leave() }
        settled()
    }

    // MARK: Time

    /// The clock of a side starts after its first move.
    private var isClockRunning: Bool { isRunning && game?.clock != nil && (game?.steps.count ?? 0) >= 2 }
    var isTicking: Bool { since != nil }
    private func runClock() {
        if isClockRunning {
            if since == nil { since = CACurrentMediaTime() }
            keepTime()
            setTimer()
        } else {
            keepTime()
            since = nil
            timer?.invalidate()
            timer = nil
        }
        showClocks()
    }
    private func setTimer() {
        guard let g = game, let left = g.left(g.turn) else { return }
        // Tenths near the end
        let pace = left + g.spent - spent < 21 ? 0.1 : 1.0
        if let t = timer, t.isValid, t.timeInterval == pace { return }
        timer?.invalidate()
        let t = Timer(timeInterval: pace, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = pace / 10
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
    private func tick() {
        keepTime()
        guard since != nil else { return }
        setTimer()
        showClocks()
    }
    private func keepTime() {
        guard let s = since else { return }
        let t = CACurrentMediaTime()
        since = t
        spent += max(0, t - s)
        if let g = game, !g.isOver, let left = g.left(g.turn), left + g.spent - spent <= 0 {
            since = nil
            game?.spent = spent
            game?.runOut()
            sound(.end)
            announce(game?.result?.words ?? "")
            changed()
        }
    }
    #if DEBUG
    /// For tests: as if so many seconds had gone by.
    func passTime(_ s: Double) { since = since.map { $0 - s }; tick() }
    #endif
    private func showClocks() {
        guard let g = game, g.clock != nil else { if !clocks.isEmpty { clocks = [:] }; return }
        var new: [Side: String] = [:]
        for s in Side.allCases {
            let left = max(0, g.left(s)! + (s == g.turn ? g.spent - spent : 0))
            new[s] = Self.time(left)
            if s == g.turn, isShort != (left < 21) { isShort = left < 21 }
        }
        if new != clocks { clocks = new }
    }
    static func time(_ s: Double) -> String {
        if s < 20 { return String(format: "0:%04.1f", (s * 10).rounded(.down) / 10) }
        let n = Int(min(s, 1e7).rounded(.up))
        return n < 3600 ? String(format: "%d:%02d", n / 60, n % 60) : String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60)
    }

    // MARK: Saved games

    /// Saves the game on the board. A game without a move is not one yet.
    private func saveGame() {
        guard var g = game else { return }
        g.spent = spent
        game?.spent = g.spent
        guard !g.steps.isEmpty || !g.undone.isEmpty else { retry(); return }
        keep(g)
        if record.table != g.id { record.table = g.id }
    }
    /// Writes a game and shows it in the list. Tries again what could not be saved before.
    func keep(_ g: Game) {
        unsaved[g.id] = g
        retry()
        add([GameLine(g)])
    }
    private func retry() {
        for (id, g) in unsaved { save(Self.gameName) { try store.save(g); unsaved[id] = nil } }
        if cannotSave.contains(Self.recordName) { save(Self.recordName) { try recordShelf.save(record) } }
        if cannotSave.contains(Self.settingName) { save(Self.settingName) { try settingShelf.save(settings) } }
    }
    private func add(_ new: [GameLine]) {
        let ids = Set(new.map(\.id))
        // One game that is already in front, as after nearly every move
        if new.count == 1, lines.first?.id == new[0].id { if lines[0] != new[0] { lines[0] = new[0] }; return }
        lines = (new + lines.filter { !ids.contains($0.id) }).sorted { ($0.changed, $0.id) > ($1.changed, $1.id) }
    }
    private func loadLines() {
        let store = store
        Task {
            let found = await Task.detached(priority: .utility) { () -> ([GameLine], [String], String?) in
                var out: [GameLine] = [], bad: [String] = []
                do {
                    for id in try store.list() {
                        let (g, t) = store.load(id)
                        if let g { out.append(GameLine(g)) }
                        if let t { bad.append(Self.words(t, "A saved game")) }
                    }
                } catch { return ([], [], error.localizedDescription) }
                return (out, bad, nil)
            }.value
            // What was changed or deleted meanwhile counts more
            let known = Set(lines.map(\.id)).union(deleted)
            add(found.0.filter { !known.contains($0.id) })
            isLoading = false
            troubles += found.1.prefix(3)
            if found.1.count > 3 { troubles.append("\(found.1.count - 3) more saved games could not be read. None was changed or deleted.") }
            if let why = found.2 { troubles.append("Your saved games cannot be read, and were not touched. \(why)") }
        }
    }
    /// The game with everything that is known of it, from memory or its file.
    func saved(_ id: String) -> Game? {
        if let g = game, g.id == id { return g }
        if let g = unsaved[id] { return g }
        let (g, t) = store.load(id)
        if let t { troubles.append(Self.words(t, "This game")); lines.removeAll { $0.id == id } } else if g == nil { troubles.append("The file of this game is not there any more."); lines.removeAll { $0.id == id } }
        return g
    }
    /// From the list: a running game goes on, another one is looked at.
    func open(_ id: String) {
        guard let g = saved(id) else { return }
        if !g.isOver, !g.isImported { goOn(g) } else { look(at: g) }
    }
    func look(at g: Game) {
        keepTime()
        saveGame()
        page = .games
        review?.close()
        review = ReviewModel(self, g)
        settled()
    }
    func closeReview() { review?.close(); review = nil }
    /// What a review found is saved with the game, also when it lies on the board.
    func reviewed(_ g: Game) {
        guard !deleted.contains(g.id) else { return }
        if game?.id == g.id { guard game?.steps == g.steps else { return }; game?.review = g.review }
        unsaved[g.id] = g
        retry()
    }
    private func delete(_ ids: [String]) {
        if let r = review, ids.contains(r.game.id) { closeReview() }
        var gone: Set<String> = [], why: String?
        for id in ids {
            let url = store.file(id)
            do {
                if FileManager.default.fileExists(atPath: url.path) { if player.isReal { try FileManager.default.trashItem(at: url, resultingItemURL: nil) } else { try FileManager.default.removeItem(at: url) } }
                gone.insert(id)
                unsaved[id] = nil
            } catch { why = error.localizedDescription }
        }
        deleted.formUnion(gone)
        lines.removeAll { gone.contains($0.id) }
        if let g = game, gone.contains(g.id) { thinker.cancel(); isThinking = false; since = nil; game = nil; clocks = [:]; record.table = nil }
        if let why { troubles.append("Not all games could be deleted. \(why)") }
    }
    /// Before the app ends or goes behind others.
    func leave() { keepTime(); saveGame(); review?.save() }
    /// Something could still not be written.
    var isUnsaved: Bool { retry(); return !unsaved.isEmpty }
    private func save(_ what: String, _ work: () throws -> Void) {
        do { try work(); cannotSave.remove(what) } catch {
            // Said once, until it works again
            if cannotSave.insert(what).inserted { troubles.append("Your \(what) cannot be saved. You can go on playing. \(error.localizedDescription)") }
        }
    }
    func closeTrouble() { if !troubles.isEmpty { troubles.removeFirst() } }
    func solved(_ p: Puzzle, isClean: Bool) { record.solved.insert(p.id); if isClean { record.clean.insert(p.id) } }
    func learned(_ l: Lesson) { record.lessons.insert(l.id) }
    func nowPuzzle(_ id: Int) { record.puzzle = id }

    // MARK: Files of others

    func read(_ files: [URL]) {
        guard !files.isEmpty, !isImporting else { return }
        read { files.map { u in
            // A look at the size first: it may be anything
            guard let size = try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return .failure(Refusal("“\(u.lastPathComponent)” cannot be read.")) }
            guard size <= PGN.mostBytes else { return .failure(Refusal("“\(u.lastPathComponent)” is larger than 32 MB.")) }
            guard let d = try? Data(contentsOf: u) else { return .failure(Refusal("“\(u.lastPathComponent)” cannot be read.")) }
            return .success(d)
        } }
    }
    func read(text: String) { read { [.success(Data(text.utf8))] } }
    private func read(_ source: @escaping @Sendable () -> [Swift.Result<Data, Refusal>]) {
        isImporting = true
        page = .games
        closeReview()
        let store = store
        Task {
            let (lines, problems) = await Task.detached(priority: .userInitiated) { () -> ([GameLine], [String]) in
                var out: [GameLine] = [], bad: [String] = []
                for one in source() {
                    switch one {
                    case .failure(let r): bad.append(r.text)
                    case .success(let d):
                        // Each is saved as soon as it is read: thousands of long games would need much memory
                        var why: String?
                        let r = PGN.read(d) { g in
                            guard why == nil else { return }
                            do { try store.save(g, isFlushed: false); out.append(GameLine(g)) } catch { why = error.localizedDescription }
                        }
                        bad += r.problems
                        if let why { bad.append("Not all games could be saved. \(why)") }
                    }
                }
                return (out, bad)
            }.value
            isImporting = false
            add(lines)
            let n = lines.count
            var t = n == 0 ? "No game was added." : n == 1 ? "1 game was added." : "\(n) games were added."
            if !problems.isEmpty { t += " " + problems.prefix(3).joined(separator: " ") + (problems.count > 3 ? " And \(problems.count - 3) more." : "") }
            say(t, lasting: true)
        }
    }
    func text(of ids: [String]) -> String { PGN.text(ids.compactMap(saved)) }
    func write(_ ids: [String], to url: URL) async {
        // Thousands take a while, so they are read beside the window
        let store = store, here = Dictionary((Array(unsaved.values) + [game].compactMap { $0 }).map { ($0.id, $0) }) { $1 }
        let (n, why) = await Task.detached(priority: .userInitiated) { () -> (Int, String?) in
            var n = 0, parts: [String] = []
            for id in ids { if let g = here[id] ?? store.load(id).game { n += 1; parts.append(PGN.text(g)) } }
            do { if n > 0 { try SafeFile.write(Data(parts.joined(separator: "\n").utf8), to: url) }; return (n, nil) } catch { return (n, error.localizedDescription) }
        }.value
        if let why { troubles.append("The file cannot be written. \(why)"); return }
        if n < ids.count { troubles.append("\(ids.count - n) of \(ids.count) games could not be read and are not in the file.") }
        if n > 0 { say(n == 1 ? "The game is in “\(url.lastPathComponent)”." : "\(n) games are in “\(url.lastPathComponent)”.") }
    }
    /// The position on the board as FEN.
    var shownPosition: Position? {
        switch page {
        case .play: editor.map(\.position) ?? game.map { g in g.positions[look ?? g.steps.count] }
        case .games: review?.position
        case .puzzles: puzzles.position
        default: nil
        }
    }
    func copyPosition() {
        guard let p = shownPosition else { return }
        copy(p.fen)
        say("The position is copied as FEN.")
    }
    func copy(_ text: String) {
        clipboard.clearContents()
        clipboard.setString(text, forType: .string)
    }
    @ObservationIgnored var clipboard = NSPasteboard.general
    /// FEN opens a new game from there, PGN is added to the games.
    func paste() {
        guard let t = clipboard.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { say("There is no text to paste."); return }
        guard t.utf8.count <= PGN.mostBytes else { say("This text is too long."); return }
        if t.utf8.count <= 200, !t.contains("\n"), t.contains("/") {
            do { choose(from: try Position(fen: t)) } catch { say("This is not a position: \(error.text)", lasting: true) }
        } else { read(text: t) }
    }

    // MARK: Words and sounds

    func sound(_ s: Sound) { player.play(s, settings) }
    func say(_ text: String, lasting: Bool = false) {
        notice = Notice(text: text, isLasting: lasting)
        announce(text)
        noticeEnd?.cancel()
        guard !lasting else { return }
        noticeEnd = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { self?.notice = nil }
        }
    }
    func closeNotice() { notice = nil }
    func announce(_ text: String) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}
