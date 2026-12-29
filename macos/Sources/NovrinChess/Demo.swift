#if DEBUG
import AppKit
import ChessCore

/// `NOVRIN_DEMO=1`: everything in a temporary folder of its own. Nothing real is shown or touched, and there is no sound.
@MainActor enum Demo {
    private(set) static var root: URL?
    static func folder() -> URL? {
        let e = ProcessInfo.processInfo.environment
        if let test = SelfTest.folder { return test.appendingPathComponent("data") }
        guard e["NOVRIN_DEMO"] != nil || e["NOVRIN_SNAPSHOT"] != nil else { return nil }
        root = FileManager.default.temporaryDirectory.appendingPathComponent("novrin-chess-demo-\(getpid())")
        return root
    }
    /// Only ever the folder made above.
    static func cleanUp() { if let root, root.lastPathComponent.hasPrefix("novrin-chess-demo-") { try? FileManager.default.removeItem(at: root) } }

    /// A real game of two old masters, played long before copyright: Paris, 1858.
    static let opera = """
    [Event "Paris Opera"]
    [Date "1858.11.02"]
    [White "Paul Morphy"]
    [Black "Duke Karl and Count Isouard"]
    [Result "1-0"]

    1. e4 e5 2. Nf3 d6 3. d4 Bg4 4. dxe5 Bxf3 5. Qxf3 dxe5 6. Bc4 Nf6 7. Qb3 Qe7 8. Nc3 c6 9. Bg5 b5 10. Nxb5 cxb5 11. Bxb5+ Nbd7 12. O-O-O Rd8 13. Rxd7 Rxd7 14. Rd1 Qe6 15. Bxd7+ Nxd7 16. Qb8+ Nxb8 17. Rd8# 1-0
    """
}

/// `NOVRIN_SNAPSHOT=<folder>` draws the window into files there and quits, without showing it.
/// `NOVRIN_SCENE` is a list: `start`, `new`, `editor`, `game`, `picked`, `hint`, `check`, `promotion`, `warning`, `paused`, `clock`, `won`, `puzzles`, `puzzle`, `solved`, `games`, `review`, `lessons`, `lesson`, `settings`.
/// After a colon a scene may name style, table and light: `game:classic:slate:light`. `NOVRIN_SIZE` is `1200x740`.
@MainActor enum Snapshot {
    static func runIfAsked(_ app: AppDelegate) -> Bool {
        let e = ProcessInfo.processInfo.environment
        guard let path = e["NOVRIN_SNAPSHOT"] else { return false }
        Task {
            Controls.wake()
            let w = app.window!, m = app.model!
            hide(w, size: e["NOVRIN_SIZE"])
            m.startNumber = { 20 }
            m.shortestThought = 0
            for one in (e["NOVRIN_SCENE"] ?? "game").split(separator: ",").map(String.init) {
                await set(one, m)
                try? await Task.sleep(for: .seconds(0.6))
                w.displayIfNeeded()
                try? await Task.sleep(for: .seconds(0.6))
                write(w, to: path + "/" + one.replacingOccurrences(of: ":", with: "-") + ".png")
            }
            Demo.cleanUp()
            exit(0)
        }
        return true
    }
    static func hide(_ w: NSWindow, size: String?) {
        w.setFrameAutosaveName("")
        let s = (size ?? "1200x740").split(separator: "x").compactMap { Double($0) }
        if s.count == 2 { w.setContentSize(NSSize(width: s[0], height: s[1])) }
        w.alphaValue = 0
        w.ignoresMouseEvents = true
        w.orderFrontRegardless()
    }
    private static func set(_ text: String, _ m: AppModel) async {
        let parts = text.split(separator: ":").map(String.init), scene = parts[0]
        for p in parts.dropFirst() {
            if let s = Settings.Style(rawValue: p) { m.settings.style = s }
            if let t = Settings.Table(rawValue: p) { m.settings.table = t }
            if let l = Settings.Light(rawValue: p) { m.settings.light = l }
        }
        m.isWatched = true
        if m.isPaused { m.pause() }
        m.letGo(); m.letGo(); m.isChoosing = false; m.closeEditor(with: nil); m.closeNotice()
        func start(_ fen: String? = nil, alone: Bool = false, clock: ClockRule? = nil) {
            m.settings.isAlone = alone
            m.settings.side = .white
            m.settings.clock = clock
            m.settings.level = 3
            m.start = fen.flatMap { try? Position(fen: $0) }
            m.page = .play
            m.begin()
        }
        func play(_ text: String) { for t in text.split(separator: " ") { m.type(String(t)); _ = m.enter() } }
        let italian = "e4 e5 Nf3 Nc6 Bc4 Bc5 c3 Nf6 d4 exd4 cxd4 Bb4 Nc3 Nxe4 O-O Bxc3"
        switch scene {
        case "start": break
        case "new": start(); play(italian); m.settings.isAlone = true; m.choose()
        case "editor": m.choose(); m.edit(); m.editor?.brush = .piece(Piece(.white, .knight)); m.editor?.press(36, isDropped: false)
        case "picked": start(); play(italian); m.press(3)
        case "hint": start(); play(italian); m.askHint(); try? await Task.sleep(for: .seconds(1.4))
        case "check": start(); play("e4 e5 Nf3 Nc6 Bb5 d6 Bxc6"); m.press(49)
        case "promotion": start("8/4P1k1/8/8/8/8/8/4K3 w - - 0 1"); m.press(52); m.press(60)
        case "warning": m.settings.warns = true; start(); m.settings.warns = false; play("e4 e5 Nf3 Nc6"); m.settings.warns = true; play("Nxe5"); try? await Task.sleep(for: .seconds(1.5)); m.settings.warns = false
        case "paused": start(); play(italian); m.pause()
        case "clock": start(clock: ClockRule(5, 3)); play("d4 d5 c4 e6 Nc3 Nf6 Bg5 Be7 e3 O-O Nf3"); try? await Task.sleep(for: .seconds(2))
        case "won": start(); play("e4 e5 Bc4 Nc6 Qh5 Nf6 Qxf7#")
        case "puzzles": m.page = .puzzles; m.puzzles.close(); for p in Puzzle.all.prefix(23) { m.solved(p, isClean: p.id % 3 > 0) }
        case "puzzle": m.page = .puzzles; if let p = Puzzle.all.dropFirst(60).first(where: { $0.goal == .mate2 }) { m.puzzles.open(p); m.puzzles.press(p.moves[0].from) }
        case "solved": m.page = .puzzles; if let p = Puzzle.all.first(where: { $0.goal == .mate1 }) { m.puzzles.open(p); m.puzzles.press(p.moves[0].from); m.puzzles.press(p.moves[0].to); if let k = p.moves[0].promotion { m.puzzles.promote(k) } }
        case "games": m.read(text: Demo.opera); try? await Task.sleep(for: .seconds(0.6)); m.closeNotice()
        case "review":
            if let g = PGN.read(Data(Demo.opera.utf8)).games.first { m.look(at: g); m.review?.start(); while m.review?.isWorking == true { try? await Task.sleep(for: .seconds(0.05)) } }
            if let b = m.review?.mistakes.max(by: { $0.loss < $1.loss }) { m.review?.goTo(b.step) }
        case "lessons": m.page = .lessons; m.lessons.close(); m.learned(Lesson.all[0]); m.learned(Lesson.all[1])
        case "lesson": m.page = .lessons; m.lessons.open(Lesson.all[4]); m.lessons.press(1)
        case "settings": m.page = .settings
        default: start(); play(italian)
        }
    }
    static func picture(_ window: NSWindow) -> NSBitmapImageRep? {
        guard let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep
    }
    static func write(_ window: NSWindow, to path: String) { try? picture(window)?.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path)) }
}

/// `NOVRIN_MEASURE=<seconds>` with `NOVRIN_DEMO=1`: how much of one processor core the app needs while the user thinks. `NOVRIN_SCENE` is `start`, `board` or `clock`.
@MainActor enum Measure {
    static func runIfAsked(_ app: AppDelegate) -> Bool {
        let e = ProcessInfo.processInfo.environment
        guard Demo.root != nil, let seconds = e["NOVRIN_MEASURE"].flatMap(Double.init) else { return false }
        Task {
            let w = app.window!, m = app.model!, scene = e["NOVRIN_SCENE"] ?? "board"
            Snapshot.hide(w, size: nil)
            m.isWatched = true
            if scene != "start" {
                m.settings.level = 6
                m.settings.clock = scene == "clock" ? ClockRule(30, 0) : nil
                m.begin()
                for t in ["e4", "Nf3"] { m.type(t); _ = m.enter(); while m.game?.turn == .black { try? await Task.sleep(for: .seconds(0.05)) } }
            }
            try? await Task.sleep(for: .seconds(3))
            func used() -> Double { var u = rusage(); getrusage(RUSAGE_SELF, &u); return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6 }
            let before = used(), began = CACurrentMediaTime(), clock = m.clocks[.white] ?? "none"
            try? await Task.sleep(for: .seconds(seconds))
            print(String(format: "%@: %.3f %% of one core over %.0f s, clock from %@ to %@", scene, (used() - before) / (CACurrentMediaTime() - began) * 100, CACurrentMediaTime() - began, clock, m.clocks[.white] ?? "none"))
            Demo.cleanUp()
            exit(0)
        }
        return true
    }
}
#endif
