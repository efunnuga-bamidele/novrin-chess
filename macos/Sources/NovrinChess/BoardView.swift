import AppKit
import ChessCore

/// What a board shows.
struct BoardScene: Equatable {
    struct Arrow: Equatable { enum Kind { case hint, better, played }; var move: Move, kind: Kind }
    /// Another one is another board: nothing slides between them.
    var id = ""
    var pieces: [Square: Piece] = [:]
    var style = Settings.Style.carved, table = Settings.Table.walnut, isLight = false
    var hasNames = true, isTurned = false
    var last: Move?, check: Square?, picked: Square?
    /// Where the picked piece can go, and whether it takes something there.
    var targets: [Square: Bool] = [:], showsTargets = true
    /// Pieces that can be pulled with the mouse.
    var movable: Set<Square> = []
    var arrows: [Arrow] = []
    var stars: Set<Square> = []
    /// Nothing can be seen while the game rests.
    var isHidden = false
    /// For VoiceOver.
    var name = "Board"

    /// With the look the user chose.
    init(id: String = "", pieces: [Square: Piece] = [:], settings s: Settings = Settings(), isLight: Bool = false, isTurned: Bool = false) {
        self.id = id
        self.pieces = pieces
        style = s.style
        table = s.table
        self.isLight = isLight
        hasNames = s.hasNames
        showsTargets = s.showsMoves
        self.isTurned = isTurned
    }
    /// The king in check there, and the move that led to it.
    mutating func show(_ p: Position, last m: Move?, showsLast: Bool) {
        pieces = p.pieces
        last = showsLast ? m : nil
        if p.isCheck { check = pieces.first { $1 == Piece(p.turn, .king) }?.key }
    }
}

/// Where squares lie, in whole pixels, y going down.
struct BoardPlace: Equatable {
    let side: Int, frame: Int, cell: Int, x: Int, y: Int, isTurned: Bool
    init(width: Double, height: Double, scale: Double, hasNames: Bool, isTurned: Bool) {
        let room = Int(min(width, height) * scale), f = max(Int(5 * scale), Int(Double(room) * (hasNames ? 0.04 : 0.014)))
        frame = max(hasNames ? Int(15 * scale) : 0, f)
        cell = max(1, (room - 2 * frame) / 8)
        side = cell * 8 + frame * 2
        x = (Int(width * scale) - side) / 2
        y = (Int(height * scale) - side) / 2
        self.isTurned = isTurned
    }
    func rect(_ s: Square) -> CGRect {
        let c = isTurned ? 7 - Squares.file(s) : Squares.file(s), r = isTurned ? Squares.rank(s) : 7 - Squares.rank(s)
        return CGRect(x: x + frame + c * cell, y: y + frame + r * cell, width: cell, height: cell)
    }
    func square(x px: Double, y py: Double) -> Square? {
        let c = Int(((px - Double(x + frame)) / Double(cell)).rounded(.down)), r = Int(((py - Double(y + frame)) / Double(cell)).rounded(.down))
        guard (0..<8).contains(c), (0..<8).contains(r) else { return nil }
        return isTurned ? Squares.at(7 - c, r) : Squares.at(c, 7 - r)
    }
}

/// A board with pieces. Every piece is a layer with a finished picture, so nothing is drawn while nothing changes.
final class BoardView: NSView {
    /// A square was chosen, by click, key or VoiceOver. True: a piece was pulled there.
    var onPress: (Square, Bool) -> Void = { _, _ in }
    /// A piece was pulled off the board.
    var onAway: (Square) -> Void = { _ in }
    /// A letter of a typed move.
    var onText: (String) -> Void = { _ in }
    var onErase: () -> Void = {}
    /// Return, when a move was typed. False: it was not used.
    var onReturn: () -> Bool = { false }
    var onEscape: () -> Void = {}

    private(set) var scene: BoardScene?
    private(set) var place: BoardPlace?
    /// The square the keyboard is on.
    private(set) var cursor: Square? { didSet { if cursor != oldValue { drawTop() } } }
    private let ground = CALayer(), marks = CALayer(), pile = CALayer(), top = CALayer()
    private var layers: [Square: CALayer] = [:]
    private var groundKey = ""
    private var elements: [Square: SquareElement] = [:]
    private var drag: (from: Square, start: CGPoint, wasPicked: Bool, isMoving: Bool)?
    /// Tests set it; otherwise the Mac's own setting counts.
    var isCalm: Bool?
    private var calm: Bool { isCalm ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    private var pixel: Double { Double(window?.backingScaleFactor ?? 2) }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        layer?.masksToBounds = false
        ground.cornerCurve = .continuous
        ground.shadowOpacity = 0.45
        ground.shadowRadius = 16
        ground.shadowOffset = CGSize(width: 0, height: 9)
        for l in [ground, marks, pile, top] { layer?.addSublayer(l) }
        focusRingType = .none
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
    }
    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func layout() { super.layout(); arrange() }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); arrange() }
    override func viewDidEndLiveResize() { super.viewDidEndLiveResize(); arrange() }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); if window == nil { drag = nil } }

    // MARK: Showing

    func show(_ new: BoardScene, isDropped: Bool = false) {
        guard new != scene else { return }
        let old = scene
        scene = new
        if let d = drag, !new.movable.contains(d.from) || old?.id != new.id || new.isHidden { drag = nil }
        let isSame = old?.id == new.id
        var slides: [(CALayer, CGPoint)] = []
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if old?.pieces != new.pieces || !isSame {
            var gone = layers.keys.filter { new.pieces[$0] != old?.pieces[$0] || !isSame }.sorted()
            let come = new.pieces.keys.filter { new.pieces[$0] != old?.pieces[$0] || !isSame }.sorted()
            var next = layers.filter { !gone.contains($0.key) }
            for s in come {
                // The same piece comes from the nearest place it left; a new one comes from the pawn that reached the last row
                let from = isSame ? gone.filter { old?.pieces[$0] == new.pieces[s] }.min { Self.far($0, s) < Self.far($1, s) } ?? (new.last?.to == s ? gone.first { $0 == new.last?.from } : nil) : nil
                if let from, let l = layers[from] {
                    gone.removeAll { $0 == from }
                    next[s] = l
                    slides.append((l, l.position))
                } else {
                    let l = CALayer()
                    pile.addSublayer(l)
                    next[s] = l
                    if isSame || old == nil || old?.pieces.isEmpty == true { appear(l) }
                }
            }
            for s in gone { if let l = layers[s] { if isSame { vanish(l) } else { l.removeFromSuperlayer() } } }
            layers = next
        }
        arrange()
        if old?.isTurned == new.isTurned, !isDropped {
            for (l, from) in slides where from != l.position {
                if calm { appear(l) } else {
                    let a = CABasicAnimation(keyPath: "position")
                    a.fromValue = NSValue(point: from)
                    a.duration = 0.2
                    a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    l.add(a, forKey: "slide")
                    // It passes over the others
                    let up = CABasicAnimation(keyPath: "zPosition")
                    up.fromValue = 5
                    up.toValue = 5
                    up.duration = 0.2
                    l.add(up, forKey: "over")
                }
            }
        }
        CATransaction.commit()
        NSAccessibility.post(element: self, notification: .layoutChanged)
    }
    private static func far(_ a: Square, _ b: Square) -> Int { max(abs(Squares.file(a) - Squares.file(b)), abs(Squares.rank(a) - Squares.rank(b))) }

    /// Puts everything in its place, without movement.
    private func arrange() {
        guard let scene, bounds.width > 40, bounds.height > 40 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let k = pixel, p = BoardPlace(width: bounds.width, height: bounds.height, scale: k, hasNames: scene.hasNames, isTurned: scene.isTurned)
        place = p
        for l in [marks, pile, top] { l.frame = bounds }
        ground.frame = points(CGRect(x: p.x, y: p.y, width: p.side, height: p.side))
        ground.shadowPath = CGPath(rect: ground.bounds, transform: nil)
        let key = "\(scene.table) \(scene.isLight) \(p.side) \(scene.hasNames) \(p.isTurned)"
        // While the window is being pulled, the picture there is only stretched
        if key != groundKey, !(inLiveResize && !groundKey.isEmpty) {
            groundKey = key
            ground.contents = BoardArt.make(scene.table, isLight: scene.isLight, side: p.side, frame: p.frame, hasNames: scene.hasNames, isTurned: p.isTurned, scale: k)
            ground.contentsScale = k
        }
        pile.isHidden = scene.isHidden
        for (s, l) in layers {
            guard let piece = scene.pieces[s] else { continue }
            if let d = drag, d.isMoving, d.from == s { continue }
            l.frame = points(p.rect(s))
            l.zPosition = 0
            l.contentsScale = k
            l.contents = PieceArt.image(piece, scene.style, pixels: p.cell)
        }
        drawMarks()
        drawTop()
    }
    private func points(_ r: CGRect) -> CGRect { CGRect(x: r.minX / pixel, y: r.minY / pixel, width: r.width / pixel, height: r.height / pixel) }

    /// Under the pieces: last move, check, picked, stars.
    private func drawMarks() {
        marks.sublayers?.forEach { $0.removeFromSuperlayer() }
        guard let scene, let place, !scene.isHidden else { return }
        func fill(_ s: Square, _ color: CGColor) { let l = CALayer(); l.frame = points(place.rect(s)); l.backgroundColor = color; marks.addSublayer(l) }
        if let m = scene.last { fill(m.from, .hex(0xFFE14D, 0.36)); fill(m.to, .hex(0xFFE14D, 0.5)) }
        if let s = scene.check {
            let l = CAGradientLayer()
            l.type = .radial
            l.frame = points(place.rect(s))
            l.colors = [CGColor.hex(0xFF1B10, 0.95), CGColor.hex(0xE01208, 0.7), CGColor.hex(0xC00000, 0)]
            l.locations = [0, 0.45, 1]
            l.startPoint = CGPoint(x: 0.5, y: 0.5)
            l.endPoint = CGPoint(x: 1, y: 1)
            marks.addSublayer(l)
            marks.addSublayer(frame(s, .hex(0xE81A0C), 0.055))
        }
        if let s = scene.picked { fill(s, .hex(0x39D0FF, 0.35)); marks.addSublayer(frame(s, .hex(0xEAFBFF), 0.06)) }
        for s in scene.stars where scene.pieces[s] == nil || scene.pieces[s]?.side == .black {
            let r = points(place.rect(s)), l = CAShapeLayer(), path = CGMutablePath()
            for i in 0..<10 {
                let a = Double(i) * .pi / 5 - .pi / 2, d = r.width * (i % 2 == 0 ? 0.32 : 0.14), q = CGPoint(x: r.midX + cos(a) * d, y: r.midY + sin(a) * d)
                if i == 0 { path.move(to: q) } else { path.addLine(to: q) }
            }
            path.closeSubpath()
            l.path = path
            l.fillColor = .hex(0xFFD02E)
            l.strokeColor = .hex(0x4A3000)
            l.lineWidth = max(1, r.width * 0.025)
            l.lineJoin = .round
            l.contentsScale = pixel
            marks.addSublayer(l)
        }
    }
    private func frame(_ s: Square, _ color: CGColor, _ width: Double, inset: Double = 0) -> CAShapeLayer {
        let l = CAShapeLayer(), r = points(place!.rect(s)), w = max(1.5, r.width * width)
        l.path = CGPath(rect: r.insetBy(dx: w / 2 + inset, dy: w / 2 + inset), transform: nil)
        l.fillColor = nil
        l.strokeColor = color
        l.lineWidth = w
        l.contentsScale = pixel
        return l
    }
    /// Over the pieces: where it can go, arrows, the keyboard's square.
    private func drawTop() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        top.sublayers?.forEach { $0.removeFromSuperlayer() }
        guard let scene, let place, !scene.isHidden else { return }
        if scene.showsTargets {
            for (s, takes) in scene.targets {
                let r = points(place.rect(s)), l = CAShapeLayer(), d = r.width * (takes ? 0.88 : 0.29)
                l.path = CGPath(ellipseIn: CGRect(x: r.midX - d / 2, y: r.midY - d / 2, width: d, height: d), transform: nil)
                l.fillColor = takes ? nil : .hex(0x0B2A38, 0.62)
                l.strokeColor = takes ? .hex(0x0B2A38, 0.72) : .hex(0xFFFFFF, 0.6)
                l.lineWidth = takes ? r.width * 0.08 : 1.2
                l.contentsScale = pixel
                top.addSublayer(l)
            }
        }
        for a in scene.arrows { top.addSublayer(arrow(a, place)) }
        if let s = cursor, window?.firstResponder === self { top.addSublayer(frame(s, .hex(0x000000, 0.8), 0.075)); top.addSublayer(frame(s, .hex(0xFFFFFF), 0.035, inset: 1)) }
    }
    private func arrow(_ a: BoardScene.Arrow, _ g: BoardPlace) -> CALayer {
        let r = points(g.rect(a.move.from)), q = points(g.rect(a.move.to)), u = r.width
        let p = CGPoint(x: r.midX, y: r.midY), t = CGPoint(x: q.midX, y: q.midY), long = max(1, hypot(t.x - p.x, t.y - p.y)), turn = atan2(t.y - p.y, t.x - p.x)
        let path = CGMutablePath(), w = u * 0.075, head = u * 0.34, start = u * 0.28
        path.addLines(between: [CGPoint(x: start, y: -w), CGPoint(x: long - head, y: -w), CGPoint(x: long - head, y: -u * 0.2), CGPoint(x: long, y: 0), CGPoint(x: long - head, y: u * 0.2), CGPoint(x: long - head, y: w), CGPoint(x: start, y: w)])
        path.closeSubpath()
        var place = CGAffineTransform(translationX: p.x, y: p.y).rotated(by: turn)
        let l = CAShapeLayer()
        l.path = path.copy(using: &place)
        l.fillColor = switch a.kind { case .hint: .hex(0x18B7F2, 0.88); case .better: .hex(0x2FBF5B, 0.88); case .played: .hex(0xE2402E, 0.85) }
        l.strokeColor = .hex(0xFFFFFF, 0.9)
        l.lineWidth = max(1, u * 0.02)
        l.lineJoin = .round
        // Broken lines tell the played move from the better one without colour
        if a.kind == .played { l.lineDashPattern = [NSNumber(value: u * 0.09), NSNumber(value: u * 0.06)] }
        l.contentsScale = pixel
        return l
    }
    override func becomeFirstResponder() -> Bool { DispatchQueue.main.async { [weak self] in self?.drawTop() }; return true }
    override func resignFirstResponder() -> Bool { DispatchQueue.main.async { [weak self] in self?.drawTop() }; return true }

    // MARK: Movement

    private func appear(_ l: CALayer) {
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = 0
        a.duration = 0.18
        l.add(a, forKey: "appear")
    }
    /// A piece that was taken stays until the other one has come.
    private func vanish(_ l: CALayer) {
        l.zPosition = -1
        let a = CAKeyframeAnimation(keyPath: "opacity")
        a.values = [1, 1, 0]
        a.keyTimes = [0, 0.5, 1]
        a.duration = 0.24
        l.opacity = 0
        CATransaction.begin()
        CATransaction.setCompletionBlock { MainActor.assumeIsolated { l.removeFromSuperlayer() } }
        l.add(a, forKey: "vanish")
        CATransaction.commit()
    }
    /// It cannot go there: it shakes a little.
    func refuse(_ s: Square) {
        guard let l = layers[s], !calm else { return }
        let a = CAKeyframeAnimation(keyPath: "transform.translation.x")
        a.values = [0, -4, 4, -2, 0]
        a.duration = 0.25
        l.add(a, forKey: "no")
    }

    // MARK: Mouse

    /// `p` in the view's own points.
    func square(at p: CGPoint) -> Square? { scene?.isHidden == false ? place?.square(x: p.x * pixel, y: p.y * pixel) : nil }
    /// The middle of a square in the view's own points.
    func middle(_ s: Square) -> CGPoint { place.map { let r = points($0.rect(s)); return CGPoint(x: r.midX, y: r.midY) } ?? .zero }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        cursor = nil
        drag = nil
        let p = convert(event.locationInWindow, from: nil)
        guard let s = square(at: p), let scene else { return }
        // A square the picked piece can go to counts first
        if scene.movable.contains(s), scene.targets[s] == nil {
            let was = scene.picked == s
            if !was { onPress(s, false) }
            if self.scene?.movable.contains(s) == true { drag = (s, p, was, false) }
        } else { onPress(s, false) }
    }
    override func mouseDragged(with event: NSEvent) {
        guard var d = drag, let l = layers[d.from], let place else { return }
        let p = convert(event.locationInWindow, from: nil)
        if !d.isMoving, hypot(p.x - d.start.x, p.y - d.start.y) < 4 { return }
        d.isMoving = true
        drag = d
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let u = Double(place.cell) / pixel * 1.12
        l.removeAllAnimations()
        l.zPosition = 10
        l.frame = CGRect(x: p.x - u / 2, y: p.y - u / 2, width: u, height: u)
        CATransaction.commit()
    }
    override func mouseUp(with event: NSEvent) {
        guard let d = drag else { return }
        drag = nil
        let to = square(at: convert(event.locationInWindow, from: nil))
        if to == d.from || !d.isMoving {
            arrange()
            // The second click lets it go
            if d.wasPicked { onPress(d.from, false) }
        } else if let to { onPress(to, true); arrange() } else { arrange(); onAway(d.from) }
    }
    override func cursorUpdate(with event: NSEvent) { NSCursor.arrow.set() }

    // MARK: Keys

    private func move(_ dx: Int, _ dy: Int) {
        guard let scene, !scene.isHidden else { return }
        let back = scene.isTurned ? -1 : 1
        guard let c = cursor else { cursor = scene.picked ?? scene.last?.to ?? (scene.isTurned ? 51 : 12); speak(); return }
        cursor = Squares.at(min(7, max(0, Squares.file(c) + dx * back)), min(7, max(0, Squares.rank(c) + dy * back)))
        speak()
    }
    override func keyDown(with event: NSEvent) {
        guard event.modifierFlags.intersection([.command, .control]).isEmpty else { super.keyDown(with: event); return }
        switch event.keyCode {
        case 123: move(-1, 0)
        case 124: move(1, 0)
        case 125: move(0, -1)
        case 126: move(0, 1)
        case 36, 76: if !onReturn(), let c = cursor, scene?.isHidden == false { onPress(c, false) }
        case 49: if let c = cursor, scene?.isHidden == false { onPress(c, false) }
        case 51, 117: onErase()
        case 53: cursor = nil; onEscape()
        case 48: if event.modifierFlags.contains(.shift) { window?.selectPreviousKeyView(self) } else { window?.selectNextKeyView(self) }
        default:
            if let t = event.characters, !t.isEmpty, t.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "=+-#".contains($0)) }) { onText(t) } else { super.keyDown(with: event) }
        }
    }

    // MARK: VoiceOver

    override func accessibilityChildren() -> [Any]? {
        guard let scene, !scene.isHidden, place != nil else { return [] }
        return (0..<64).map { element(scene.isTurned ? Squares.at(7 - $0 % 8, $0 / 8) : Squares.at($0 % 8, 7 - $0 / 8)) }
    }
    func element(_ s: Square) -> SquareElement {
        if let e = elements[s] { return e }
        let e = SquareElement(board: self, square: s)
        elements[s] = e
        return e
    }
    override func accessibilityLabel() -> String? { scene.map { $0.isHidden ? "Board, paused" : $0.name } ?? "Board" }
    func words(for s: Square) -> String {
        guard let scene else { return Squares.name(s) }
        var t = Squares.name(s) + ", " + (scene.pieces[s]?.name ?? "empty")
        if scene.check == s { t += ", in check" }
        if let takes = scene.targets[s] { t += takes ? ", can be taken" : ", can go here" }
        if scene.stars.contains(s) { t += ", star" }
        if scene.last?.to == s { t += ", last move" }
        return t
    }
    fileprivate func screenFrame(_ s: Square) -> NSRect {
        guard let window, let place else { return .zero }
        return window.convertToScreen(convert(points(place.rect(s)), to: nil))
    }
    private func speak() { if let cursor { NSAccessibility.post(element: element(cursor), notification: .focusedUIElementChanged) } }
    override var accessibilityFocusedUIElement: Any? {
        // AppKit asks on the main thread
        nonisolated(unsafe) var found: Any?
        MainActor.assumeIsolated { found = cursor.map { element($0) } ?? self }
        return found
    }
}

/// One square for VoiceOver.
final class SquareElement: NSAccessibilityElement {
    private weak var board: BoardView?
    let square: Square
    init(board: BoardView, square: Square) {
        self.board = board
        self.square = square
        super.init()
        setAccessibilityRole(.button)
        setAccessibilityParent(board)
        setAccessibilityEnabled(true)
    }
    /// AppKit asks on the main thread.
    private func ask<T: Sendable>(_ work: @MainActor @Sendable (BoardView, Square) -> T) -> T? {
        let b = board, s = square
        return MainActor.assumeIsolated { b.map { work($0, s) } }
    }
    override func accessibilityLabel() -> String? { ask { $0.words(for: $1) } }
    override func accessibilityFrame() -> NSRect { ask { $0.screenFrame($1) } ?? .zero }
    override func isAccessibilitySelected() -> Bool { ask { $0.scene?.picked == $1 } ?? false }
    override func isAccessibilityFocused() -> Bool { ask { $0.cursor == $1 } ?? false }
    override func accessibilityPerformPress() -> Bool { ask { $0.onPress($1, false) }; return true }
}
