#if DEBUG
import AppKit
import ChessCore
import OSLog

/// The app's own buttons, found and pressed the way VoiceOver does it. Only this app is touched.
@MainActor enum Controls {
    static func wake() { _ = NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true, with: "AXEnhancedUserInterface") }
    private static func all(_ e: AnyObject, _ depth: Int = 0) -> [AnyObject] { depth > 60 ? [] : [e] + (e.accessibilityChildren?() ?? []).flatMap { all($0 as AnyObject, depth + 1) } }
    static func find(_ name: String, isStart: Bool = false) -> AnyObject? {
        for w in NSApp.windows { if let v = w.contentView, let f = all(v).first(where: { e in
            guard let l = e.accessibilityLabel?() ?? nil, isStart ? l.hasPrefix(name) : l == name else { return false }
            return (e.accessibilityRole?() ?? nil) == .button && e.isAccessibilityEnabled?() != false
        }) { return f } }
        return nil
    }
    @discardableResult static func press(_ name: String, isStart: Bool = false) async -> Bool {
        for _ in 0..<100 {
            if let e = find(name, isStart: isStart) { let ok = e.accessibilityPerformPress?() ?? false; try? await Task.sleep(for: .milliseconds(60)); return ok }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return false
    }
    /// A square, as VoiceOver presses it.
    static func press(_ s: Square, on b: BoardView) -> Bool { (b.accessibilityChildren() ?? []).compactMap { $0 as? SquareElement }.first { $0.square == s }?.accessibilityPerformPress() ?? false }
}

/// `NOVRIN_SELFTEST=<empty folder>` plays through the app's own buttons, keys, menu and squares, with its data in that folder. The window
/// stays invisible, and there is no sound. Exit code 0 when everything was right. `NOVRIN_PART` is 1 for playing, 2 for all other pages;
/// both can run at the same time with folders of their own.
@MainActor enum SelfTest {
    static let folder = ProcessInfo.processInfo.environment["NOVRIN_SELFTEST"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    private static var bad = 0, checks = 0, last = CACurrentMediaTime()

    static func runIfAsked(_ app: AppDelegate) -> Bool {
        guard let folder else { return false }
        Task { try? await Task.sleep(for: .seconds(80)); say("done in time", false); exit(1) }
        Task {
            await run(app, folder, part: ProcessInfo.processInfo.environment["NOVRIN_PART"].flatMap(Int.init))
            print(bad == 0 ? "ok   all \(checks) checks" : "BAD  \(bad) of \(checks) wrong")
            exit(bad == 0 ? 0 : 1)
        }
        return true
    }
    private static func say(_ what: String, _ ok: Bool) { checks += 1; if !ok { bad += 1 }; let t = CACurrentMediaTime(); print(ok ? "ok  " : "BAD ", what + (t - last > 1.5 ? String(format: "  (%.1f s)", t - last) : "")); last = t; fflush(stdout); if bad == 3 { print("BAD  stopped after three"); exit(1) } }
    private static func expect(_ what: String, within seconds: Double = 5, _ check: () -> Bool) async {
        let end = Date().addingTimeInterval(seconds)
        while !check(), Date() < end { try? await Task.sleep(for: .milliseconds(15)) }
        say(what, check())
    }
    private static func rest(_ s: Double = 0.05) async { try? await Task.sleep(for: .seconds(s)) }
    /// As the keyboard: the menu first, then the window.
    private static func key(_ code: UInt16, _ text: String, _ flags: NSEvent.ModifierFlags = [], in w: NSWindow) {
        var e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
                                 characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!
        // The menu wants an event with everything a keyboard gives. It is only handed to this app's menu, never sent to the system
        if flags.contains(.command), let c = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true) {
            c.flags = flags.contains(.shift) ? [.maskCommand, .maskShift] : .maskCommand
            e = NSEvent(cgEvent: c) ?? e
        }
        // Without ⌘ to the window, the way the app hands on every real key
        if !flags.contains(.command) { w.sendEvent(e) } else if NSApp.mainMenu?.performKeyEquivalent(with: e) != true { w.firstResponder?.keyDown(with: e) }
    }
    private static func write(_ text: String, in w: NSWindow) { for c in text { key(0, String(c), in: w) }; key(36, "\r", in: w) }
    private static func mouse(_ b: BoardView, _ from: Square, _ to: Square? = nil, in w: NSWindow) {
        func event(_ t: NSEvent.EventType, _ s: Square) -> NSEvent { NSEvent.mouseEvent(with: t, location: b.convert(b.middle(s), to: nil), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)! }
        b.mouseDown(with: event(.leftMouseDown, from))
        if let to { b.mouseDragged(with: event(.leftMouseDragged, to)) }
        b.mouseUp(with: event(.leftMouseUp, to ?? from))
    }

    private static func run(_ app: AppDelegate, _ root: URL, part: Int?) async {
        let w = app.window!, m = app.model!, data = root.appendingPathComponent("data")
        let began = ProcessInfo.processInfo.systemUptime
        Controls.wake()
        Snapshot.hide(w, size: "1200x740")
        say("nothing real is touched and nothing is heard", !m.player.isReal && root.path.count > 1)
        say("the window cannot get too small", w.contentMinSize.width >= 900 && w.contentMinSize.height >= 600)
        m.startNumber = { 5 }
        m.shortestThought = 0.1
        if part != 2 { await playing(app, data) }
        if part != 1 { await pages(app, data, began) }
    }
    private static func at(_ name: String) -> Square { Squares.named(name)! }
    private static func file(_ g: Game?, _ data: URL) -> Game? { g.flatMap { GameStore(folder: data.appendingPathComponent("games")).load($0.id).game } }

    private static func playing(_ app: AppDelegate, _ data: URL) async {
        let w = app.window!, m = app.model!, b = m.board
        func file(_ g: Game?) -> Game? { Self.file(g, data) }
        // Against the computer, with the mouse
        say("Start asks what to play", await Controls.press("Start") && m.isChoosing)
        say("a level is chosen", await Controls.press("Level 1, ", isStart: true) && m.settings.level == 1)
        m.settings.side = .white
        say("the game starts", await Controls.press("Start the game") && !m.isChoosing && m.game?.personSide == .white)
        await expect("the board lies on the page") { b.window === w && b.place != nil }
        m.isWatched = true
        await rest(0.3)
        mouse(b, at("e2"), in: w)
        say("a click picks a pawn and shows two squares", m.picked == at("e2") && b.scene?.targets.count == 2)
        mouse(b, at("e5"), in: w)
        say("a wrong square is refused, with a word", m.game!.steps.isEmpty && m.notice != nil && m.player.asked.last == .no)
        mouse(b, at("e2"), in: w); mouse(b, at("e4"), in: w)
        say("two clicks move it, and the computer thinks", m.game!.steps.first?.move.text == "e2e4" && m.isThinking)
        await expect("the computer answers") { m.game!.steps.count == 2 && !m.isThinking }
        mouse(b, at("g1"), at("f3"), in: w)
        say("a piece can be dragged", m.game!.steps.count == 3 && m.game!.position[at("f3")]?.kind == .knight)
        await expect("the computer answers again") { m.game!.steps.count == 4 }
        say("the game is in its file at once", file(m.game)?.steps == m.game!.steps)
        mouse(b, at("a1"), at("a5"), in: w)
        say("a wrong drag changes nothing", m.game!.steps.count == 4)
        w.makeFirstResponder(b)
        key(34, "i", .command, in: w)
        await expect("⌘I shows a move that is possible") { m.hint.map { m.game!.position.isLegal($0) } == true && b.scene?.arrows.count == 1 }
        key(53, "\u{1b}", in: w)
        say("Esc takes it away", m.hint == nil)
        key(6, "z", .command, in: w)
        say("⌘Z goes back to the own last move", m.game!.steps.count == 2 && !m.isThinking)
        key(6, "Z", [.command, .shift], in: w)
        say("⇧⌘Z brings both moves back", m.game!.steps.count == 4)
        key(35, "p", .command, in: w)
        await rest()
        let still = m.game!.steps
        m.press(at("d2")); m.type("d4"); _ = m.enter(); m.takeBack()
        say("⌘P covers the board, and nothing can be played", m.isPaused && b.accessibilityChildren()?.isEmpty == true && m.game!.steps == still)
        say("Go on shows it again", await Controls.press("Go on") && !m.isPaused)
        // The computer never moves while nobody looks
        write("d4", in: w)
        m.isWatched = false
        await rest(0.5)
        say("the computer rests when nobody can see it", m.game!.steps.count == 5 && !m.isThinking)
        m.isWatched = true
        await expect("and goes on afterwards") { m.game!.steps.count == 6 }
        say("giving up asks first", await Controls.press("Give up") && m.question == .resign && m.game?.isOver == false)
        say("Keep playing keeps the game", await Controls.press("Keep playing") && m.question == nil && m.game?.isOver == false)
        let first = m.game!

        // Two people, with keys only
        key(45, "n", .command, in: w)
        await rest(0.1)
        say("⌘N asks, and the running game is not lost", m.isChoosing && m.game?.id == first.id)
        m.settings.isAlone = false
        m.settings.clock = ClockRule(5, 3)
        await rest(0.1)
        await Controls.press("Start the game")
        say("the other game is kept", file(first)?.steps == first.steps && m.game?.id != first.id && m.game?.personSide == nil)
        w.makeFirstResponder(b)
        write("e4", in: w)
        say("a typed move is played", m.game!.steps.count == 1)
        write("Ke3", in: w)
        say("a wrong one is refused, with a word", m.game!.steps.count == 1 && m.notice != nil)
        say("the clock waits for both first moves", !m.isTicking)
        while b.cursor != at("e7"), checks < 1_000 { let c = b.cursor ?? 0; if Squares.rank(c) < 6 { key(126, "\u{F700}", in: w) } else { key(Squares.file(c) < 4 ? 124 : 123, Squares.file(c) < 4 ? "\u{F703}" : "\u{F702}", in: w) }; if b.cursor == nil { break } }
        key(49, " ", in: w); key(125, "\u{F701}", in: w); key(125, "\u{F701}", in: w); key(49, " ", in: w)
        say("arrows and space move a piece", m.game!.steps.count == 2 && m.game!.steps.last?.move.text == "e7e5")
        say("then the clock runs", m.isTicking && m.clocks[.white]?.hasPrefix("5:0") == true)
        m.isWatched = false
        say("and rests when nobody can see it", !m.isTicking)
        m.isWatched = true
        m.settings.warns = true
        for t in ["Nf3", "Nc6"] { write(t, in: w); await expect("\(t) is no mistake") { m.checking == nil && m.warning == nil && m.game!.steps.last.map { _ in m.game!.notation(m.game!.steps.count - 1) } == t } }
        write("Nxe5", in: w)
        await expect("a knight for a pawn is asked about") { m.warning != nil && m.game!.steps.count == 4 }
        say("Think again takes it back", await Controls.press("Think again") && m.warning == nil && m.game!.steps.count == 4)
        m.settings.warns = false
        for t in ["Bc4", "Nd4", "Bxf7+"] { write(t, in: w) }
        say("check is shown", b.scene?.check == at("e8"))
        write("a6", in: w)
        say("a move that leaves the king in check is refused", m.game!.steps.count == 7)
        for t in ["Ke7", "Nxe5", "d6", "Nc3", "dxe5"] { write(t, in: w) }
        write("Nd5#", in: w)
        await rest()
        let isDone = m.game!.isOver
        if !isDone { m.ask(.draw); say("a draw is agreed on", await Controls.press("Draw") && m.game?.result?.outcome.winner == nil && m.game!.isOver) } else { say("mate ends the game", m.game?.result != nil) }
        let over = m.game!
        say("the end is in the file", file(over)?.result == over.result)
        key(6, "z", .command, in: w)
        say("taking back keeps the finished game", m.game?.id != over.id && file(over)?.result == over.result)

        // A pawn becomes a knight, and the board is set up by hand
        m.start = try? Position(fen: "8/4P1k1/8/8/8/8/8/4K3 w - - 0 1")
        m.settings.clock = nil
        m.begin()
        await rest(0.3)
        mouse(b, at("e7"), in: w); mouse(b, at("e8"), in: w)
        say("a pawn at the end asks", m.promotion != nil && m.game!.steps.isEmpty)
        say("and becomes a knight", await Controls.press("Knight") && m.game!.position[at("e8")]?.kind == .knight && m.game!.isOver)
        m.choose()
        say("a position can be set up", await Controls.press("Set up a position") && m.editor != nil)
        await expect("on a board of its own") { m.editor?.board.window === w && m.editor?.board.place != nil }
        if let e = m.editor {
            await Controls.press("Clear")
            await Controls.press("White queen")
            _ = Controls.press(at("d1"), on: e.board)
            say("a queen is put down", e.pieces[at("d1")] == Piece(.white, .queen) && e.refusal == nil)
            mouse(e.board, at("d1"), in: w)
            say("and taken away again", e.pieces[at("d1")] == nil && e.refusal != nil)
            e.take("k7/8/8/8/8/8/8/K5Q1 w - - 0 1")
            say("a FEN text is taken", await Controls.press("Use it") && m.start?.fen == "k7/8/8/8/8/8/8/K5Q1 w - - 0 1" && m.editor == nil)
        }
        await Controls.press("Cancel")

        // The next start
        m.goOn(file(first)!)
        await expect("a running game goes on from the list") { m.game?.id == first.id && m.page == .play }
        m.isWatched = false
        app.model.leave()
        let next = AppModel(folder: data, isReal: false)
        say("it is on the board at the next start", next.game?.steps == m.game?.steps && next.troubles.isEmpty && next.record == m.record && next.settings == m.settings)
        let url = data.appendingPathComponent("games/\(first.id).json")
        try? Data("nonsense".utf8).write(to: url)
        let after = AppModel(folder: data, isReal: false)
        await expect("a damaged game is told, and the others are there") { !after.isLoading && after.troubles.count == 1 && after.game == nil && after.lines.count == m.lines.count - 1 }
        say("and its file is kept", (try? FileManager.default.contentsOfDirectory(atPath: data.appendingPathComponent("games").path))?.contains { $0.contains("damaged") } == true)
    }

    private static func pages(_ app: AppDelegate, _ data: URL, _ began: Double) async {
        let w = app.window!, m = app.model!, root = data.deletingLastPathComponent()
        func file(_ g: Game?) -> Game? { Self.file(g, data) }
        m.isWatched = true
        m.settings.isAlone = false
        var made: [Game] = []
        for text in ["e4 e5 Nf3", "f3 e5 g4 Qh4#"] { m.begin(); for t in text.split(separator: " ") { m.type(String(t)); _ = m.enter() }; made.append(m.game!) }
        let first = made[0], over = made[1]
        // Games: the list, looking back, files
        key(20, "3", .command, in: w)
        await expect("⌘3 leads to the games") { m.page == .games && m.lines.count >= 2 }
        let pgn = root.appendingPathComponent("game.pgn")
        await m.write([over.id, first.id], to: pgn)
        let before = m.lines.count
        m.read([pgn])
        await expect("a PGN file comes back in") { !m.isImporting && m.lines.count == before + 2 }
        say("with the same moves", m.lines.filter(\.isImported).compactMap { m.saved($0.id)?.steps.map(\.move) }.contains(over.steps.map(\.move)))
        try? Data([0xff, 0x00, 0x13]).write(to: root.appendingPathComponent("bad.pgn"))
        m.read([root.appendingPathComponent("bad.pgn")])
        await expect("a file that is none is named, and nothing else happens") { !m.isImporting && m.lines.count == before + 2 && m.notice?.text.hasPrefix("No game") == true }
        m.read(text: Demo.opera)
        await expect("a pasted game is added") { !m.isImporting && m.lines.count == before + 3 }
        await expect("and stands in the list") { Controls.find("Paul Morphy against", isStart: true) != nil }
        say("it opens", await Controls.press("Paul Morphy against", isStart: true) && m.review?.game.steps.count == 33)
        say("the review starts", await Controls.press("Review this game") && m.review?.isWorking == true)
        await expect("and ends with a curve and mistakes", within: 25) { m.review?.isDone == true && m.review?.mistakes.isEmpty == false }
        await expect("it is saved") { file(m.review?.game)?.review == m.review?.game.review }
        key(123, "\u{F702}", .command, in: w)
        say("⌘← goes one move back", m.review?.at == 32)
        say("the beginning is one button away", await Controls.press("To the start") && m.review?.at == 0)
        await Controls.press("All games")

        // Puzzles and a lesson, by their squares
        key(19, "2", .command, in: w)
        await rest(0.1)
        let z = m.puzzles!
        for p in [Puzzle.Goal.mate1, .mate2, .win].compactMap({ g in Puzzle.all.first { $0.goal == g } }) {
            z.open(p)
            await expect("puzzle \(p.id) lies on its board") { z.board.window === w && z.board.place != nil }
            let own = p.moves[0], other = p.start.legalMoves.first { $0 != own && $0.promotion == nil && !(p.start.after($0)?.isMate ?? true) }!
            _ = Controls.press(other.from, on: z.board); _ = Controls.press(other.to, on: z.board)
            say("another move is not taken", z.step == 0 && z.word != nil && !z.isClean)
            for n in stride(from: 0, to: p.moves.count, by: 2) {
                await expect("its move \(n / 2 + 1) can be played") { z.step == n && z.board.scene?.movable.isEmpty == false }
                _ = Controls.press(p.moves[n].from, on: z.board); _ = Controls.press(p.moves[n].to, on: z.board)
                if let k = p.moves[n].promotion { z.promote(k) }
            }
            say("puzzle \(p.id) is solved and remembered", z.isSolved && m.record.solved.contains(p.id) && !m.record.clean.contains(p.id))
        }
        key(21, "4", .command, in: w)
        say("a lesson opens from its card", await Controls.press("The Rook", isStart: true) && m.lessons.now != nil)
        let l = m.lessons!
        for n in l.now!.steps.indices {
            await expect("step \(n + 1) lies on its board") { l.step == n && l.board.window === w && l.board.place != nil }
            var here = l.one!.from
            while !l.isDone, let from = here, let way = way(from, l) { for s in way { _ = Controls.press(here!, on: l.board); _ = Controls.press(s, on: l.board); here = s } }
            await expect("it can be done") { l.isDone }
            if n < l.now!.steps.count - 1 { await Controls.press("Next") }
        }
        say("the lesson is remembered", m.record.lessons.contains(l.now!.id))
        l.close()

        // Every page in many window sizes. A page that never comes to rest makes macOS throw in its own drawing code, where nobody sees it,
        // and the app may crash much later
        for page in [AppModel.Page.puzzles, .games, .lessons, .settings, .play] {
            m.page = page
            if page == .puzzles { z.close() }
            for step in 0..<60 { w.setContentSize(NSSize(width: 960 + step * 37 % 800, height: 640 + step * 53 % 700)); await rest(0.012) }
        }
        m.choose()
        for step in 0..<20 { w.setContentSize(NSSize(width: 960 + step * 37 % 400, height: 640 + step * 53 % 300)); await rest(0.012) }
        m.isChoosing = false
        let start = Date().addingTimeInterval(-ProcessInfo.processInfo.systemUptime + began)
        let thrown = (try? OSLogStore(scope: .currentProcessIdentifier)).flatMap { store in try? store.getEntries(at: store.position(date: start)).filter { $0.composedMessage.contains("passes than there are views") }.count }
        say("every page comes to rest in every size (\(thrown.map(String.init) ?? "?") did not)", thrown == 0)
        w.setContentSize(NSSize(width: 1200, height: 740))

        // Quick enough on a large window
        m.settings.isAlone = false
        m.begin()
        w.setContentSize(NSSize(width: 2200, height: 1300))
        await rest(0.5)
        // How much this thread really worked, beside the time that went by: other programs may keep the Mac busy
        var worked = 0.0
        func time(_ work: () -> Void) -> Double { let c = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID); defer { worked = Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - c) / 1e6 }; let t = CACurrentMediaTime(); work(); w.contentView?.layoutSubtreeIfNeeded(); CATransaction.flush(); return (CACurrentMediaTime() - t) * 1_000 }
        var steps: [Double] = [], own: [Double] = []
        for t in "e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6 O-O Be7 Re1 b5 Bb3 d6 c3 O-O h3 Na5 Bc2 c5 d4 Qc7".split(separator: " ") { m.type(String(t)); steps.append(time { _ = m.enter() }); own.append(worked); await rest(0.01) }
        steps.sort()
        print("     a move takes \(String(format: "%.1f ms, the slowest %.1f ms", steps[steps.count / 2], steps.last!))\(String(format: "; computing %.1f ms", own.sorted()[own.count / 2]))")
        say("a move is quick", steps.count == 22 && m.game!.steps.count == 22 && steps[steps.count / 2] < 16)
        let fresh = time { m.settings.table = .slate; m.settings.style = .classic }
        print("     board and pieces drawn anew: \(String(format: "%.0f ms", fresh))")
        say("a new style is there at once", fresh < 500)
    }
    /// The shortest way of a piece that moves alone to its next star or piece to take.
    private static func way(_ from: Square, _ l: LessonModel) -> [Square]? {
        let goals = l.board.scene!.stars.union(l.pieces.filter { $1.side == .black }.keys)
        var seen = [from: [Square]()], line = [from]
        while let s = line.first {
            line.removeFirst()
            if s != from, goals.contains(s) { return seen[s] }
            var p = l.pieces
            p[s] = p.removeValue(forKey: from) ?? p[s]
            for t in Lesson.ways(s, p) where seen[t] == nil { seen[t] = seen[s]! + [t]; line.append(t) }
        }
        return nil
    }
}
#endif
