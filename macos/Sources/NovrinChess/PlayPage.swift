import ChessCore
import NovrinUI
import SwiftUI

struct PlayPage: View {
    @Bindable var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        ZStack {
            if let e = model.editor { EditorPage(model: model, editor: e) }
            else if let g = model.game { table(g) }
            else if !model.isChoosing { start }
            if model.isChoosing, model.editor == nil { Color.black.opacity(0.001); NewGameCard(model: model) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var start: some View {
        IntroPage(.chess, title: "Chess", tagline: "Against the computer, or two of you at one Mac.", features: ["Eight levels, from first steps to very strong", "Look back at every game and learn from it", "\(Puzzle.all.count) puzzles and ten short lessons"]) {
            HStack(spacing: 26) {
                GoButton("Start") { model.choose() }.keyboardShortcut(.defaultAction)
                VStack(alignment: .leading, spacing: 8) {
                    Text("New to chess?").font(.system(size: 15, weight: .semibold))
                    Button("Learn the moves") { model.page = .lessons }.buttonStyle(.chip)
                }
            }
            .padding(.leading, 14)
        }
    }

    private func table(_ g: Game) -> some View {
        VStack(spacing: 10) {
            bar(g)
            HStack(spacing: 14) {
                ZStack {
                    BoardHolder(board: model.board)
                    if model.isPaused, !model.isChoosing { paused }
                    if let p = model.promotion { PromotionCard(side: g.turn, style: model.settings.style) { model.promote($0) }.id(p.from) }
                    if let w = model.warning { WarningCard(model: model, warning: w, position: g.position) }
                    if let q = model.question { QuestionCard(model: model, question: q) }
                }
                panel(g).disabled(model.isChoosing)
            }
            .accessibilityHidden(model.isChoosing)
        }
        .padding(EdgeInsets(top: 2, leading: 6, bottom: 16, trailing: 16))
        .animation(calm ? nil : .easeOut(duration: 0.2), value: model.notice)
        .animation(calm ? nil : .easeOut(duration: 0.2), value: model.isPaused)
    }

    private func bar(_ g: Game) -> some View {
        HStack(spacing: 7) {
            Text(Openings.name(g) ?? (g.isUsualStart ? "" : "Own position")).font(.system(size: 13, weight: .medium)).foregroundStyle(Tone.secondary).lineLimit(1).layoutPriority(-1)
            Spacer(minLength: 6)
            ToolButton(title: "Hint", icon: "lightbulb", help: "Show a good move (⌘I)", isOn: model.isHinting) { model.askHint() }.disabled(!model.canPlay)
            ToolButton(title: "Take back", icon: "arrow.uturn.backward", help: "Back to your last move (⌘Z)") { model.takeBack() }.disabled(!model.canTakeBack)
            ToolButton(title: "Bring back", icon: "arrow.uturn.forward", help: "Play again what was taken back (⇧⌘Z)") { model.bringBack() }.disabled(!model.canBringBack)
            ToolButton(title: "Turn", icon: "arrow.up.arrow.down", help: "Look from the other side (⌘R)") { model.isTurned.toggle() }.disabled(model.settings.turnsBoard && g.personSide == nil && !g.isOver)
            ToolButton(title: model.isPaused ? "Go on" : "Pause", icon: model.isPaused ? "play.fill" : "pause.fill", help: "Rest, and cover the board (⌘P)") { model.pause() }.disabled(g.isOver)
            ToolButton(title: "New", icon: "plus", help: "A new game (⌘N). This one is kept under Games.") { model.choose() }
        }
        .frame(height: 38)
        .padding(.leading, 6)
    }

    // MARK: Beside the board

    private func panel(_ g: Game) -> some View {
        let down: Side = model.isShownTurned ? .black : .white
        return VStack(spacing: 10) {
            PlayerLine(model: model, game: g, side: down.other)
            Divider().overlay(Tone.edge)
            if g.steps.isEmpty {
                Text("\(g.turn.name) begins.").font(.system(size: 13)).foregroundStyle(Tone.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else { MoveList(game: g, at: model.look ?? g.steps.count) { model.goTo($0) }.frame(maxHeight: .infinity) }
            word(g)
            if let r = g.result { over(g, r) } else { typing(g); actions(g) }
            Divider().overlay(Tone.edge)
            PlayerLine(model: model, game: g, side: down)
        }
        .modifier(SidePanel())
    }
    private func typing(_ g: Game) -> some View {
        HStack {
            if model.typed.isEmpty { Text(model.isThinking ? "Thinking …" : "Type a move, or use the board").foregroundStyle(Tone.tertiary) } else { Text(model.typed).fontWeight(.semibold); Text("Return").font(.system(size: 11)).foregroundStyle(Tone.tertiary) }
            Spacer()
            if model.isThinking, case .level(let n) = g[g.turn], n >= 7 { Button("Move now") { model.hurry() }.buttonStyle(.chip).help("Play the best move found so far (⌘.)") }
        }
        .font(.system(size: 13)).frame(height: 32).padding(.horizontal, 8)
        .accessibilityElement(children: .contain)
    }
    private func actions(_ g: Game) -> some View {
        HStack(spacing: 8) {
            Button("Give up") { model.ask(.resign) }.buttonStyle(.chip).disabled(!model.isFree || g.steps.isEmpty)
            if g.personSide == nil { Button("Agree on a draw") { model.ask(.draw) }.buttonStyle(.chip).disabled(!model.isFree || g.steps.isEmpty) }
            Spacer(minLength: 0)
        }
    }
    private func over(_ g: Game, _ r: ChessCore.Result) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(g.personSide.map { s in r.outcome.winner == nil ? "A draw" : r.outcome.winner == s ? "You won!" : "You lost" } ?? r.outcome.winner.map { "\($0.name) won" } ?? "A draw").font(.system(size: 21, weight: .medium)).accessibilityAddTraits(.isHeader)
            Text(r.words).font(.system(size: 13)).foregroundStyle(Tone.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button("Look back") { model.look(at: g) }.buttonStyle(.chip).help("See who was better, and the biggest mistakes")
                Button("Play again") { model.again() }.buttonStyle(.chip)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }

    // MARK: Over the board

    private var paused: some View {
        VStack(spacing: 18) {
            Text("Paused").font(.system(size: 30, weight: .light))
            GoButton("Go on") { model.pause() }.keyboardShortcut(.defaultAction)
        }
        .padding(34)
        .background(Color(hex: 0x0E1622, opacity: 0.94), in: .rect(cornerRadius: 24))
    }
    @ViewBuilder private func word(_ g: Game) -> some View {
        if let n = model.look {
            HStack(spacing: 12) {
                Text(n == 0 ? "The start" : "After \(g.number(n - 1)) \(g.notation(n - 1))").font(.system(size: 13, weight: .medium))
                Spacer(minLength: 0)
                Button("Back to now") { model.goTo(nil) }.buttonStyle(.chip)
            }
            .padding(10).background(.black.opacity(0.3), in: .rect(cornerRadius: 10))
        } else if !model.isChoosing { NoticeBox(model: model) }
    }
}

/// Who plays, what was taken, and the clock.
private struct PlayerLine: View {
    let model: AppModel, game: Game, side: Side
    private var isTurn: Bool { game.turn == side && !game.isOver }
    private var taken: [Kind] {
        // From what stands there now, so promoted pawns do not confuse it
        let p = model.look.map { game.positions[$0] } ?? game.position
        return [Kind.queen, .rook, .bishop, .knight, .pawn].flatMap { k in Array(repeating: k, count: max(0, game.start.count(side.other, k) - p.count(side.other, k))) }
    }
    private var ahead: Int { (model.look.map { game.positions[$0] } ?? game.position).points * (side == .white ? 1 : -1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 9) {
                Circle().fill(side == .white ? Color.white : Color(hex: 0x14161C)).strokeBorder(.white.opacity(0.7), lineWidth: 1).frame(width: 14, height: 14).accessibilityHidden(true)
                Text(game.name(side)).font(.system(size: 15, weight: isTurn ? .bold : .medium)).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 4)
                if let t = model.clocks[side] {
                    Text(t).font(.system(size: 19, weight: .semibold)).monospacedDigit()
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .foregroundStyle(isTurn && model.isShort ? Color(hex: 0x2A0800) : .white)
                        .background(isTurn && model.isShort ? Tone.warning : .white.opacity(isTurn ? 0.26 : 0.08), in: .rect(cornerRadius: 8))
                        .accessibilityLabel("Clock of \(side.name) \(t)")
                } else if isTurn { Image(systemName: "arrowtriangle.left.fill").font(.system(size: 10)).accessibilityLabel("On the move") }
            }
            HStack(spacing: -5) {
                ForEach(Array(taken.enumerated()), id: \.offset) { _, k in Image(decorative: PieceArt.image(Piece(side.other, k), .simple, pixels: 34), scale: 2) }
                if ahead > 0 { Text("+\(ahead)").font(.system(size: 12, weight: .semibold)).foregroundStyle(Tone.secondary).padding(.leading, 11) }
                Spacer(minLength: 0)
            }
            .frame(height: 18)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(taken.isEmpty ? "Took nothing yet" : "Took " + taken.map(\.name).joined(separator: ", ") + (ahead > 0 ? ". \(ahead) points ahead" : ""))
        }
    }
}

struct WarningCard: View {
    let model: AppModel, warning: Warning, position: Position
    var body: some View {
        VStack(spacing: 14) {
            Text("Look again?").font(.system(size: 22, weight: .medium)).accessibilityAddTraits(.isHeader)
            Text(warning.reason ?? "\(position.notation(warning.move)) makes your game much worse.").font(.system(size: 14)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Button("Play it anyway") { model.answerWarning(playsIt: true) }.buttonStyle(.chip)
                Button("Think again") { model.answerWarning(playsIt: false) }.buttonStyle(.chip).keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .modifier(Sheet(width: 380))
    }
}

struct QuestionCard: View {
    let model: AppModel, question: AppModel.Question
    private var words: (String, String, String, String) {
        switch question {
        case .resign: ("Give up this game?", model.game?.personSide == nil ? "\(model.game?.turn.name ?? "") loses." : "The computer wins.", "Keep playing", "Give up")
        case .draw: ("End as a draw?", "Both players should agree.", "Keep playing", "Draw")
        case .delete(let ids): (ids.count == 1 ? "Delete this game?" : "Delete \(ids.count) games?", "It goes to the Trash of your Mac.".replacingOccurrences(of: "It goes", with: ids.count == 1 ? "It goes" : "They go"), "Keep", "Delete")
        }
    }
    var body: some View {
        VStack(spacing: 14) {
            Text(words.0).font(.system(size: 22, weight: .medium)).accessibilityAddTraits(.isHeader)
            Text(words.1).font(.system(size: 14)).foregroundStyle(Tone.secondary).multilineTextAlignment(.center)
            HStack(spacing: 12) {
                Button(words.2) { model.answer(false) }.buttonStyle(.chip).keyboardShortcut(.cancelAction)
                Button(words.3) { model.answer(true) }.buttonStyle(.chip)
            }
            .padding(.top, 6)
        }
        .modifier(Sheet(width: 380))
    }
}
