import ChessCore
import NovrinUI
import SwiftUI

/// Two or three words side by side, one of them chosen.
struct Choices<T: Hashable>: View {
    let name: String, all: [(T, String)]
    @Binding var value: T
    var body: some View {
        Picker(name, selection: $value) { ForEach(all, id: \.0) { Text($0.1).tag($0.0) } }.pickerStyle(.segmented).labelsHidden().accessibilityLabel(name)
    }
}

/// Everything that is chosen before a game.
struct NewGameCard: View {
    @Bindable var model: AppModel
    private static let clocks: [ClockRule?] = [nil] + ClockRule.common

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("New game").font(.system(size: 24, weight: .light)).frame(maxWidth: .infinity).accessibilityAddTraits(.isHeader)
            Choices(name: "Opponent", all: [(true, "Against the computer"), (false, "Two people")], value: $model.settings.isAlone)
            if model.settings.isAlone {
                levels
                row("You play") { Choices(name: "You play", all: [(Settings.Choice.white, "White"), (.black, "Black"), (.any, "Either")], value: $model.settings.side).frame(width: 250) }
            } else {
                row("Turn the board after each move") { Toggle("Turn the board after each move", isOn: $model.settings.turnsBoard).toggleStyle(.switch).labelsHidden() }
            }
            row("Clock") {
                Picker("Clock", selection: $model.settings.clock) { ForEach(Self.clocks, id: \.self) { Text($0?.name ?? "No clock").tag($0) } }.labelsHidden().frame(width: 170)
            }
            row("Warn me before a big mistake") { Toggle("Warn me before a big mistake", isOn: $model.settings.warns).toggleStyle(.switch).labelsHidden() }
            row(model.start == nil ? "Usual start" : "Own position, \(model.start!.turn.name) begins") {
                HStack(spacing: 8) {
                    if let p = model.start { PositionPicture(model: model, pieces: p.pieces).frame(width: 52, height: 52); Button("Usual start") { model.start = nil }.buttonStyle(.chip) }
                    Button(model.start == nil ? "Set up a position" : "Change") { model.edit() }.buttonStyle(.chip)
                }
            }
            HStack(spacing: 12) {
                Spacer()
                Button("Cancel") { model.isChoosing = false }.buttonStyle(.chip).keyboardShortcut(.cancelAction)
                Button("Start the game") { model.begin() }.buttonStyle(.chip).keyboardShortcut(.defaultAction)
                Spacer()
            }
            .padding(.top, 4)
            if let n = model.notice { Text(n.text).font(.system(size: 12)).foregroundStyle(Tone.warning).frame(maxWidth: .infinity) }
        }
        .modifier(Sheet(width: 600))
    }
    private func row(_ title: String, @ViewBuilder control: () -> some View) -> some View {
        HStack { Text(title).font(.system(size: 14, weight: .medium)).accessibilityHidden(true); Spacer(); control() }.frame(minHeight: 30)
    }
    private var levels: some View {
        let wins = model.wins
        return VStack(alignment: .leading, spacing: 8) {
            ForEach([0, 4], id: \.self) { first in
                HStack(spacing: 8) {
                    ForEach(Level.all[first..<(first + 4)], id: \.number) { l in
                        let isOn = model.settings.level == l.number, won = wins[l.number] ?? 0
                        Button { model.settings.level = l.number } label: {
                            VStack(spacing: 2) {
                                HStack(spacing: 5) {
                                    Text("\(l.number)").font(.system(size: 17, weight: .semibold))
                                    if won > 0 { Image(systemName: "checkmark.seal.fill").font(.system(size: 11)).foregroundStyle(Tone.warning).accessibilityHidden(true) }
                                }
                                Text(l.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(.white.opacity(isOn ? 0.24 : 0.07), in: .rect(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(isOn ? 0.8 : 0.14), lineWidth: isOn ? 2 : 1))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Level \(l.number), \(l.name)" + (won > 0 ? ", won \(won == 1 ? "once" : "\(won) times")" : ""))
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
            }
            let l = Level[model.settings.level], won = wins[l.number] ?? 0
            Text(l.about + (won > 0 ? " You won \(won == 1 ? "once" : "\(won) times")." : "")).font(.system(size: 12)).foregroundStyle(Tone.secondary)
        }
    }
}

/// Setting up a position.
struct EditorPage: View {
    let model: AppModel
    @Bindable var editor: EditorModel

    var body: some View {
        HStack(spacing: 14) {
            BoardHolder(board: editor.board)
            VStack(alignment: .leading, spacing: 11) {
                Text("Set up a position").font(.system(size: 18, weight: .medium)).accessibilityAddTraits(.isHeader)
                Text("Choose a piece and click squares, or move pieces with the hand. Pull a piece off the board to remove it.").font(.system(size: 12)).foregroundStyle(Tone.secondary).fixedSize(horizontal: false, vertical: true)
                ForEach(Side.allCases, id: \.self) { s in
                    HStack(spacing: 2) { ForEach([Kind.king, .queen, .rook, .bishop, .knight, .pawn], id: \.self) { k in brush(.piece(Piece(s, k)), Piece(s, k).name.first!.uppercased() + Piece(s, k).name.dropFirst()) { Image(decorative: PieceArt.image(Piece(s, k), model.settings.style, pixels: 72), scale: 2) } } }
                }
                HStack(spacing: 6) {
                    brush(.hand, "Hand") { Image(systemName: "hand.point.up.left").frame(width: 36, height: 28) }
                    brush(.eraser, "Remove") { Image(systemName: "eraser").frame(width: 36, height: 28) }
                    Spacer()
                    Button("Undo") { editor.undo() }.buttonStyle(.chip).disabled(!editor.canUndo)
                    Button("Clear") { editor.clear() }.buttonStyle(.chip)
                }
                Choices(name: "On the move", all: [(Side.white, "White begins"), (.black, "Black begins")], value: $editor.turn)
                HStack(spacing: 12) {
                    Text("Castling").font(.system(size: 13, weight: .medium))
                    ForEach(["K", "Q", "k", "q"].map(Character.init), id: \.self) { c in
                        Toggle(["K": "White, short", "Q": "White, long", "k": "Black, short", "q": "Black, long"][c]!, isOn: Binding { editor.castling.contains(c) && editor.canCastle(c) } set: { if $0 { editor.castling.insert(c) } else { editor.castling.remove(c) } })
                            .toggleStyle(CastleToggle(letter: c)).disabled(!editor.canCastle(c))
                    }
                }
                TextField("FEN", text: $editor.text).textFieldStyle(.roundedBorder).font(.system(size: 11, design: .monospaced)).onSubmit { editor.take(editor.text) }.accessibilityLabel("Position as FEN text")
                Text(editor.refusal ?? " ").font(.system(size: 13, weight: .medium)).foregroundStyle(Tone.warning).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Button("Usual") { editor.usual() }.buttonStyle(.chip).help("All pieces as at the start of a game")
                    Button("Turn") { editor.turnBoard() }.buttonStyle(.chip)
                }
                HStack(spacing: 8) {
                    Button("Cancel") { model.closeEditor(with: nil) }.buttonStyle(.chip)
                    Button("Use it") { model.closeEditor(with: editor.position) }.buttonStyle(.chip).disabled(editor.refusal != nil)
                }
            }
            .modifier(SidePanel())
        }
        .padding(EdgeInsets(top: 8, leading: 6, bottom: 16, trailing: 16))
    }
    private func brush(_ b: EditorModel.Brush, _ name: String, @ViewBuilder picture: () -> some View) -> some View {
        Button { editor.brush = b } label: {
            picture().padding(2).background(Color(hex: 0xB78A5C, opacity: editor.brush == b ? 0.9 : 0.35), in: .rect(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(editor.brush == b ? 0.95 : 0.1), lineWidth: 2)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name).accessibilityAddTraits(editor.brush == b ? .isSelected : [])
    }
}
private struct CastleToggle: ToggleStyle {
    let letter: Character
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Text(letter.uppercased() == "K" ? "O-O" : "O-O-O").font(.system(size: 10, weight: .bold)).padding(.horizontal, 5).frame(height: 24)
                .foregroundStyle(letter.isUppercase ? Color(hex: 0x222222) : .white)
                .background(letter.isUppercase ? .white : Color(hex: 0x14161C), in: .rect(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(configuration.isOn ? Tone.warning : .gray, lineWidth: configuration.isOn ? 2.5 : 1))
                .opacity(isEnabled ? 1 : 0.35)
        }
        .buttonStyle(.plain).help("Castling allowed: " + (letter.isUppercase ? "White" : "Black") + (letter.uppercased() == "K" ? ", short" : ", long"))
        .accessibilityLabel((letter.isUppercase ? "White" : "Black") + (letter.uppercased() == "K" ? " may castle short" : " may castle long"))
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}
