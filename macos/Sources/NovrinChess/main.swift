import AppKit
import ChessCore
import NovrinKit
import NovrinUI
import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    private(set) var model: AppModel!
    private(set) var window: NSWindow!
    private var lock: Lock?
    private var appearance: NSKeyValueObservation?

    func applicationDidFinishLaunching(_ notification: Notification) {
        var folder = AppFolder(app: "Novrin Chess").url, isReal = true
        #if DEBUG
        if let demo = Demo.folder() { folder = demo; isReal = false }
        if ProcessInfo.processInfo.environment["NOVRIN_DATA"] != nil { isReal = false }
        if let look = ProcessInfo.processInfo.environment["NOVRIN_LOOK"] { NSApp.appearance = NSAppearance(named: look == "dark" ? .darkAqua : .aqua) }
        #endif
        lock = Lock(folder: folder)
        if lock == nil {
            // Already running with these files: that one comes to the front
            let own = NSRunningApplication.current
            NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").first { $0 != own }?.activate()
            exit(0)
        }
        model = AppModel(folder: folder, isReal: isReal)
        window = AppWindow.make(title: "Novrin Chess", minimum: NSSize(width: 960, height: 640), content: RootView(model: model))
        window.isRestorable = false
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.delegate = self
        NSApp.mainMenu = menu()
        appearance = NSApp.observe(\.effectiveAppearance, options: [.initial, .new]) { [weak self] _, _ in MainActor.assumeIsolated { self?.look() } }
        #if DEBUG
        if Snapshot.runIfAsked(self) || Measure.runIfAsked(self) || SelfTest.runIfAsked(self) { return }
        #endif
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        watch()
    }
    private func look() { model.isSystemLight = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .aqua }

    // MARK: Clock and computer rest when nobody can see the board

    func watch() { model.isWatched = window.isVisible && !window.isMiniaturized && window.occlusionState.contains(.visible) }
    func applicationDidBecomeActive(_ notification: Notification) { guard model != nil else { return }; watch() }
    func applicationDidResignActive(_ notification: Notification) { guard model != nil else { return }; watch(); model.leave() }
    func windowDidChangeOcclusionState(_ notification: Notification) { watch() }
    func windowDidMiniaturize(_ notification: Notification) { watch() }
    func windowDidDeminiaturize(_ notification: Notification) { watch() }
    func windowWillClose(_ notification: Notification) { model.isWatched = false; model.leave() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
    /// Only when something could not be saved.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model, model.player.isReal else { return .terminateNow }
        model.leave()
        guard model.isUnsaved else { return .terminateNow }
        let a = NSAlert()
        a.messageText = "Your last moves are not saved."
        a.informativeText = "The game cannot be written to your disk, perhaps because it is full. If you quit now, what is not saved is lost."
        a.addButton(withTitle: "Go Back")
        a.addButton(withTitle: "Quit Anyway")
        if a.runModal() == .alertSecondButtonReturn { return .terminateNow }
        window.makeKeyAndOrderFront(nil)
        return .terminateCancel
    }
    func applicationWillTerminate(_ notification: Notification) { model?.leave() }

    // MARK: Menu

    enum Command: Int, CaseIterable { case new, hint, turn, pause, hurry, back, next, resign, draw, open, copyPosition, copyGame }
    private func menu() -> NSMenu {
        let game = NSMenu(title: "Game")
        func add(_ c: Command, _ title: String, _ key: String, _ flags: NSEvent.ModifierFlags = .command) {
            let i = NSMenuItem(title: title, action: #selector(command(_:)), keyEquivalent: key)
            i.keyEquivalentModifierMask = flags
            i.tag = c.rawValue
            i.target = self
            game.addItem(i)
        }
        add(.new, "New Game …", "n")
        add(.open, "Open PGN …", "o")
        game.addItem(.separator())
        add(.hint, "Hint", "i")
        add(.hurry, "Move Now", ".")
        add(.pause, "Pause", "p")
        add(.turn, "Turn the Board", "r")
        game.addItem(.separator())
        add(.back, "One Move Back", "\u{F702}")
        add(.next, "One Move On", "\u{F703}")
        game.addItem(.separator())
        add(.draw, "Agree on a Draw …", "")
        add(.resign, "Give Up …", "")
        game.addItem(.separator())
        add(.copyPosition, "Copy Position (FEN)", "c", [.command, .shift])
        add(.copyGame, "Copy Game (PGN)", "c", [.command, .option])
        let holder = NSMenuItem()
        holder.submenu = game
        let go = NSMenu(title: "Go")
        for (title, page, key) in [("Play", AppModel.Page.play, "1"), ("Puzzles", .puzzles, "2"), ("Games", .games, "3"), ("Lessons", .lessons, "4"), ("Settings", .settings, ",")] {
            let i = NSMenuItem(title: title, action: #selector(goTo(_:)), keyEquivalent: key)
            i.representedObject = page.rawValue
            i.target = self
            go.addItem(i)
        }
        let goHolder = NSMenuItem()
        goHolder.submenu = go
        let main = MainMenu.make(app: "Novrin Chess", extra: [holder, goHolder])
        let full = NSMenuItem(title: "Enter Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        full.keyEquivalentModifierMask = [.command, .control]
        main.items.first { $0.submenu?.title == "Window" }?.submenu?.addItem(full)
        return main
    }
    @objc func goTo(_ sender: NSMenuItem) { if let p = (sender.representedObject as? String).flatMap(AppModel.Page.init) { model.page = p } }
    @objc func command(_ sender: NSMenuItem) {
        guard let c = Command(rawValue: sender.tag) else { return }
        // A key that is held down does it once, except for looking through a game
        if c != .back, c != .next, let e = NSApp.currentEvent, e.type == .keyDown, e.isARepeat { return }
        switch c {
        case .new: model.choose()
        case .open: FilePanels.open(model)
        case .hint: if model.page == .puzzles { model.puzzles.askHelp() } else { model.askHint() }
        case .turn: if let e = model.editor { e.turnBoard() } else if let r = model.review { r.isTurned.toggle() } else { model.isTurned.toggle() }
        case .pause: model.pause()
        case .hurry: model.hurry()
        case .back: model.step(-1)
        case .next: model.step(1)
        case .resign: model.ask(.resign)
        case .draw: model.ask(.draw)
        case .copyPosition: model.copyPosition()
        case .copyGame: if let g = model.review?.game ?? model.game { model.copy(PGN.text(g)); model.say("The game is copied.") }
        }
    }
    // Text fields take these themselves; here they come when none has the keyboard
    @objc func undo(_ sender: Any?) { if let e = model.editor { e.undo() } else { model.takeBack() } }
    @objc func redo(_ sender: Any?) { model.bringBack() }
    @objc func copy(_ sender: Any?) { model.copyPosition() }
    @objc func paste(_ sender: Any?) { model.paste() }
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        let isHere = model.page == .play && !model.isChoosing && model.editor == nil, g = model.game
        switch item.action {
        case #selector(undo(_:)): return model.editor?.canUndo ?? (isHere && model.canTakeBack)
        case #selector(redo(_:)): return isHere && model.canBringBack
        case #selector(copy(_:)): return model.shownPosition != nil
        case #selector(paste(_:)): return true
        case #selector(command(_:)):
            switch Command(rawValue: item.tag) {
            case .new, .open: return !model.isImporting
            case .hint: return isHere ? model.canPlay : model.page == .puzzles && model.puzzles.now != nil && !model.puzzles.isSolved
            case .turn: return model.review != nil || model.editor != nil || (isHere && g != nil)
            case .pause: item.title = model.isPaused ? "Go On" : "Pause"; return isHere && g?.isOver == false
            case .hurry: return model.isThinking
            case .back, .next: return model.review != nil || (isHere && g?.steps.isEmpty == false && !model.isPaused)
            case .resign: return isHere && model.isFree && g?.isOver == false && g?.steps.isEmpty == false
            case .draw: return isHere && model.isFree && g?.isOver == false && g?.personSide == nil && g?.steps.isEmpty == false
            case .copyPosition: return model.shownPosition != nil
            case .copyGame: return model.review != nil || (isHere && g?.steps.isEmpty == false)
            case nil: return false
            }
        default: return true
        }
    }
}

IconExport.runIfAsked(emblem: .chess, palette: .indigo)
let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApp.setActivationPolicy(.regular)
NSApp.run()
