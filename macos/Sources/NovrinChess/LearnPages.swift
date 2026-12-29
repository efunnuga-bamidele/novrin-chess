import ChessCore
import NovrinUI
import SwiftUI

struct PuzzlesPage: View {
    let model: AppModel
    private var puzzles: PuzzleModel { model.puzzles }
    var body: some View { if let p = puzzles.now { board(p) } else { list } }

    private var list: some View {
        let done = model.record.solved, all = Puzzle.all, solved = all.count { done.contains($0.id) }
        return VStack(spacing: 16) {
            PageHead("Puzzles", note: "\(solved) of \(all.count) solved. Each has exactly one solution.")
            if let p = all.first(where: { $0.id == model.record.puzzle && !done.contains($0.id) }) ?? puzzles.nextOne {
                Button(solved == 0 ? "Start" : "Go on with number \(p.id)") { puzzles.open(p) }.buttonStyle(.chip).keyboardShortcut(.defaultAction)
            }
            SteadyScroll { width in
                VStack(spacing: 16) {
                    ForEach(1...5, id: \.self) { d in
                        let part = all.filter { $0.difficulty == d }, columns = max(4, Int(width - 36) / 58)
                        if !part.isEmpty {
                            Card(["Very easy", "Easy", "Medium", "Hard", "Very hard"][d - 1] + " · \(part.count { done.contains($0.id) }) of \(part.count)") {
                                VStack(alignment: .leading, spacing: 8) {
                                    ForEach(Array(stride(from: 0, to: part.count, by: columns)), id: \.self) { first in
                                        HStack(spacing: 8) { ForEach(part[first..<min(part.count, first + columns)]) { number($0) } }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(.top, 6)
    }
    private func number(_ p: Puzzle) -> some View {
        let isDone = model.record.solved.contains(p.id), isClean = model.record.clean.contains(p.id)
        return Button { puzzles.open(p) } label: {
            HStack(spacing: 3) {
                Text("\(p.id)").font(.system(size: 13, weight: .semibold)).monospacedDigit()
                if isDone { Image(systemName: isClean ? "star.fill" : "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Tone.warning) }
            }
            .frame(width: 50, height: 34)
            .background(.white.opacity(isDone ? 0.24 : 0.09), in: .rect(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Tone.edge))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(p.title + (isClean ? ", solved without help" : isDone ? ", solved" : ""))
        .accessibilityLabel("Puzzle \(p.id), \(p.title)" + (isClean ? ", solved without help" : isDone ? ", solved" : ""))
    }

    private func board(_ p: Puzzle) -> some View {
        HStack(spacing: 14) {
            ZStack {
                BoardHolder(board: puzzles.board)
                if let q = puzzles.promotion { PromotionCard(side: p.side, style: model.settings.style) { puzzles.promote($0) }.id(q.from) }
            }
            VStack(alignment: .leading, spacing: 14) {
                Button("All puzzles") { puzzles.close() }.buttonStyle(.chip)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Puzzle \(p.id)").font(.system(size: 13)).foregroundStyle(Tone.secondary)
                    Text(p.title).font(.system(size: 26, weight: .light)).accessibilityAddTraits(.isHeader)
                    HStack(spacing: 8) {
                        Circle().fill(p.side == .white ? Color.white : Color(hex: 0x14161C)).strokeBorder(.white.opacity(0.7), lineWidth: 1).frame(width: 14, height: 14).accessibilityHidden(true)
                        Text("\(p.side.name) to move").font(.system(size: 15, weight: .medium))
                    }
                    HStack(spacing: 3) { ForEach(0..<5, id: \.self) { Image(systemName: $0 < p.difficulty ? "circle.fill" : "circle").font(.system(size: 7)) } }.foregroundStyle(Tone.secondary).padding(.top, 4)
                        .accessibilityElement(children: .ignore).accessibilityLabel("Difficulty \(p.difficulty) of 5")
                }
                if p.goal == .win { Text("Win at least a knight’s worth, whatever the other side does.").font(.system(size: 12)).foregroundStyle(Tone.secondary).fixedSize(horizontal: false, vertical: true) }
                if let w = puzzles.word {
                    Label(w, systemImage: puzzles.isSolved ? "checkmark.circle.fill" : puzzles.isRight ? "arrow.right.circle" : "arrow.uturn.backward.circle").font(.system(size: 14, weight: .medium)).foregroundStyle(puzzles.isSolved ? Color(hex: 0xB6FF9A) : .white)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(11).background(.black.opacity(0.25), in: .rect(cornerRadius: 11))
                }
                Spacer(minLength: 0)
                NoticeBox(model: model)
                if !puzzles.typed.isEmpty { Text(puzzles.typed).font(.system(size: 14, weight: .semibold)) }
                if puzzles.isSolved, let n = puzzles.nextOne { GoButton("Next") { puzzles.open(n) }.keyboardShortcut(.defaultAction).frame(maxWidth: .infinity) }
                HStack(spacing: 8) {
                    if !puzzles.isSolved { Button(puzzles.help == 0 ? "Hint" : "Show the move") { puzzles.askHelp() }.buttonStyle(.chip).disabled(puzzles.help >= 2) }
                    Button("Again") { puzzles.again() }.buttonStyle(.chip).disabled(puzzles.step == 0)
                    if !puzzles.isSolved, let n = puzzles.nextOne { Button("Skip") { puzzles.open(n) }.buttonStyle(.chip) }
                }
            }
            .modifier(SidePanel())
        }
        .padding(EdgeInsets(top: 8, leading: 6, bottom: 16, trailing: 16))
    }
}

struct LessonsPage: View {
    let model: AppModel
    private var lessons: LessonModel { model.lessons }
    var body: some View { if let l = lessons.now { board(l) } else { list } }

    private var list: some View {
        VStack(spacing: 18) {
            PageHead("Lessons", note: "Chess from the beginning, one small step at a time.")
            SteadyScroll { width in
                let columns = min(4, max(2, Int((width + 14) / 220))), all = Lesson.all
                VStack(spacing: 14) {
                    ForEach(Array(stride(from: 0, to: all.count, by: columns)), id: \.self) { first in
                        HStack(spacing: 14) {
                            ForEach(first..<(first + columns), id: \.self) { n in
                                if n < all.count { card(all[n]) } else { Color.clear.frame(maxWidth: .infinity, maxHeight: 1).accessibilityHidden(true) }
                            }
                        }
                    }
                }
            }
        }
        .padding(.top, 6)
    }
    private func card(_ l: Lesson) -> some View {
        let isDone = model.record.lessons.contains(l.id)
        return Button { lessons.open(l) } label: {
            VStack(spacing: 6) {
                Image(decorative: PieceArt.image(Piece(.white, l.piece), model.settings.style, pixels: 160), scale: 2)
                Text(l.title).font(.system(size: 16, weight: .semibold))
                Text(l.about).font(.system(size: 12)).foregroundStyle(Tone.secondary).lineLimit(1)
            }
            .padding(14).frame(maxWidth: .infinity)
            .background(.white.opacity(isDone ? 0.2 : 0.1), in: .rect(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Tone.edge))
            .overlay(alignment: .topTrailing) { if isDone { Image(systemName: "checkmark.circle.fill").font(.system(size: 18)).foregroundStyle(Tone.warning).padding(12) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(l.title), \(l.about)" + (isDone ? ", done" : ""))
    }

    private func board(_ l: Lesson) -> some View {
        HStack(spacing: 14) {
            ZStack {
                BoardHolder(board: lessons.board)
                if let q = lessons.promotion { PromotionCard(side: .white, style: model.settings.style) { lessons.promote($0) }.id(q.from) }
            }
            VStack(alignment: .leading, spacing: 14) {
                Button("All lessons") { lessons.close() }.buttonStyle(.chip)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Step \(lessons.step + 1) of \(l.steps.count)").font(.system(size: 13)).foregroundStyle(Tone.secondary)
                    Text(l.title).font(.system(size: 26, weight: .light)).accessibilityAddTraits(.isHeader)
                }
                Text(lessons.one?.text ?? "").font(.system(size: 15)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                if let w = lessons.word {
                    Label(w, systemImage: lessons.isDone ? "checkmark.circle.fill" : "arrow.uturn.backward.circle").font(.system(size: 14, weight: .medium)).foregroundStyle(lessons.isDone ? Color(hex: 0xB6FF9A) : .white)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(11).background(.black.opacity(0.25), in: .rect(cornerRadius: 11))
                }
                Spacer(minLength: 0)
                NoticeBox(model: model)
                if lessons.isDone {
                    Group {
                        if !lessons.isLast { GoButton("Next") { lessons.go(to: lessons.step + 1) } }
                        else if let n = lessons.nextLesson { GoButton("Next lesson") { lessons.open(n) } }
                        else { GoButton("Play a game") { model.choose() } }
                    }
                    .keyboardShortcut(.defaultAction).frame(maxWidth: .infinity)
                }
                HStack(spacing: 8) {
                    Button("Back") { lessons.go(to: lessons.step - 1) }.buttonStyle(.chip).disabled(lessons.step == 0)
                    Button("Again") { lessons.again() }.buttonStyle(.chip)
                    if !lessons.isDone, !lessons.isLast { Button("Skip") { lessons.go(to: lessons.step + 1) }.buttonStyle(.chip) }
                }
            }
            .modifier(SidePanel())
        }
        .padding(EdgeInsets(top: 8, leading: 6, bottom: 16, trailing: 16))
    }
}

struct SettingsPage: View {
    @Bindable var model: AppModel
    private static let sample: [Piece] = [Kind.king, .queen, .knight, .pawn].flatMap { [Piece(.white, $0), Piece(.black, $0)] }

    var body: some View {
        VStack(spacing: 18) {
            PageHead("Settings")
            SteadyScroll { width in
                VStack(spacing: 16) {
                    Card("Pieces") {
                        HStack(spacing: 12) {
                            ForEach(Settings.Style.allCases, id: \.self) { s in
                                choice(s.rawValue.capitalized, isOn: model.settings.style == s) {
                                    HStack(spacing: 0) { ForEach(Array(Self.sample.enumerated()), id: \.offset) { n, p in Image(decorative: PieceArt.image(p, s, pixels: 96), scale: 2).resizable().scaledToFit().background(Self.color(model, isDark: n % 2 == 1)) } }.clipShape(.rect(cornerRadius: 6))
                                } action: { model.settings.style = s }
                            }
                        }
                    }
                    Card("Board") {
                        HStack(spacing: 12) {
                            ForEach(Settings.Table.allCases, id: \.self) { t in
                                choice(t.rawValue.capitalized, isOn: model.settings.table == t) {
                                    Image(decorative: PositionPicture.board(t, model.isLight, 480), scale: 2).resizable().scaledToFill().frame(height: 64, alignment: .top).clipShape(.rect(cornerRadius: 6))
                                } action: { model.settings.table = t }
                            }
                        }
                        SettingRow("Light") { Choices(name: "Light", all: [(Settings.Light.system, "As the Mac"), (.light, "Light"), (.dark, "Dark")], value: $model.settings.light).frame(width: 260) }
                        SettingRow("Letters and numbers at the edge") { toggle($model.settings.hasNames, "Letters and numbers at the edge") }
                    }
                    HStack(alignment: .top, spacing: 16) {
                        Card("Help") {
                            SettingRow("Show possible moves") { toggle($model.settings.showsMoves, "Show possible moves") }
                            SettingRow("Show the last move") { toggle($model.settings.showsLast, "Show the last move") }
                            SettingRow("Warn me before a big mistake", note: "Asks once more before the move is played.") { toggle($model.settings.warns, "Warn me before a big mistake") }
                            SettingRow("Turn the board after each move", note: "Only for two people.") { toggle($model.settings.turnsBoard, "Turn the board after each move") }
                        }
                        Card("Sound") {
                            SettingRow("Sounds") { toggle($model.settings.hasSound, "Sounds") }
                            SettingRow("Volume") {
                                Slider(value: $model.settings.volume, in: 0...1) { if !$0 { model.sound(.move) } }.frame(width: 150).disabled(!model.settings.hasSound).accessibilityLabel("Volume")
                            }
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: min(820, width))
            }
        }
        .padding(.top, 6)
    }
    private static func color(_ m: AppModel, isDark: Bool) -> Color { let l = BoardArt.look(m.settings.table, isLight: m.isLight); return Color(hex: isDark ? l.dark : l.light) }
    private func toggle(_ b: Binding<Bool>, _ name: String) -> some View { Toggle(name, isOn: b).toggleStyle(.switch).labelsHidden() }
    private func choice(_ name: String, isOn: Bool, @ViewBuilder picture: () -> some View, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                picture()
                HStack(spacing: 6) {
                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle").font(.system(size: 13)).accessibilityHidden(true)
                    Text(name).font(.system(size: 13, weight: .medium))
                }
            }
            .padding(10).frame(maxWidth: .infinity)
            .background(.white.opacity(isOn ? 0.18 : 0.06), in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(isOn ? 0.75 : 0.14), lineWidth: isOn ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityLabel(name)
    }
}
