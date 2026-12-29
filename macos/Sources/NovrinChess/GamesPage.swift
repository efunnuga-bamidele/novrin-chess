import AppKit
import ChessCore
import NovrinUI
import SwiftUI
import UniformTypeIdentifiers

/// The windows of the Mac to open and save files.
@MainActor enum FilePanels {
    static func open(_ model: AppModel) {
        let p = NSOpenPanel()
        p.allowsMultipleSelection = true
        p.allowedContentTypes = [UTType(filenameExtension: "pgn"), .plainText].compactMap { $0 }
        p.message = "Choose PGN files. Their games are added to yours."
        if p.runModal() == .OK { model.read(p.urls) }
    }
    static func save(_ ids: [String], _ model: AppModel) {
        let p = NSSavePanel()
        p.nameFieldStringValue = ids.count == 1 ? "Game.pgn" : "Games.pgn"
        p.isExtensionHidden = false
        if p.runModal() == .OK, let u = p.url { Task { await model.write(ids, to: u) } }
    }
}

struct GamesPage: View {
    let model: AppModel
    var body: some View { if let r = model.review { ReviewPage(model: model, review: r) } else { GameList(model: model) } }
}

private struct GameList: View {
    let model: AppModel
    enum Which: Hashable { case all, running, over, imported }
    @State private var search = ""
    @State private var which = Which.all

    private var shown: [GameLine] {
        let words = search.lowercased().split(separator: " ")
        return model.lines.filter { l in
            switch which {
            case .all: true
            case .running: !l.isOver && !l.isImported
            case .over: l.isOver && !l.isImported
            case .imported: l.isImported
            }
        }
        .filter { l in words.allSatisfy { l.text.contains($0) } }
    }

    var body: some View {
        let shown = shown
        VStack(spacing: 14) {
            PageHead("Games", note: "Every game is kept here. Open a finished one to look back at it.")
            HStack(spacing: 10) {
                TextField("Search", text: $search, prompt: Text("Search names, openings, dates")).textFieldStyle(.roundedBorder).frame(maxWidth: 260)
                Choices(name: "Which games", all: [(Which.all, "All"), (.running, "Running"), (.over, "Finished"), (.imported, "From files")], value: $which).frame(maxWidth: 330)
                Spacer(minLength: 0)
                Button("Open PGN …") { FilePanels.open(model) }.buttonStyle(.chip).disabled(model.isImporting)
                Menu("These \(shown.count)") {
                    Button("Save as PGN …") { FilePanels.save(shown.map(\.id), model) }
                    Button("Delete …") { model.ask(.delete(shown.map(\.id))) }
                }
                .menuStyle(.button).fixedSize().disabled(shown.isEmpty).help("All games in the list below")
            }
            PaperPanel {
                if shown.isEmpty {
                    VStack(spacing: 8) {
                        if model.isLoading || model.isImporting { ProgressView() }
                        Text(model.isImporting ? "Reading the games …" : model.isLoading ? "Looking for your games …" : model.lines.isEmpty ? "No games yet. Play one, or open a PGN file." : "No game fits.").font(.system(size: 15)).foregroundStyle(Tone.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView { LazyVStack(spacing: 0) { ForEach(shown) { GameRow(model: model, line: $0) } }.padding(.vertical, 4) }
                }
            }
        }
        .padding(EdgeInsets(top: 6, leading: 24, bottom: 22, trailing: 24))
        .overlay { if case .delete = model.question { QuestionCard(model: model, question: model.question!) } }
        .overlay(alignment: .bottom) { NoticePill(model: model) }
    }
}

private struct GameRow: View {
    let model: AppModel, line: GameLine
    @State private var isOver = false
    var body: some View {
        HStack(spacing: 0) {
            Button { model.open(line.id) } label: {
                HStack(spacing: 14) {
                    Text(line.result).font(.system(size: 13, weight: .bold)).foregroundStyle(line.isOver || line.isImported ? Tone.ink : Color(hex: 0x1C6B3C)).frame(width: 62)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(line.white)  –  \(line.black)").font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        Text(line.about).font(.system(size: 12)).foregroundStyle(Tone.inkSecondary).lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Text(line.changed.formatted(date: .abbreviated, time: .shortened)).font(.system(size: 12)).foregroundStyle(Tone.inkSecondary)
                    Text(line.isOver || line.isImported ? "Look back" : "Go on").font(.system(size: 12, weight: .semibold)).frame(width: 66)
                }
                .padding(.leading, 10).frame(height: 51).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(line.white) against \(line.black), \(line.result), \(line.about)")
            Menu {
                Button("Copy as PGN") { model.copy(model.text(of: [line.id])); model.say("The game is copied.") }
                Button("Save as PGN …") { FilePanels.save([line.id], model) }
                Button("Delete …") { model.ask(.delete([line.id])) }
            } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).tint(Tone.ink).fixedSize().padding(.horizontal, 14).accessibilityLabel("More for this game")
        }
        .background(isOver ? Tone.rule.opacity(0.7) : .clear)
        .overlay(alignment: .bottom) { Tone.rule.frame(height: 1) }
        .onHover { isOver = $0 }
    }
}

// MARK: - Looking back

struct ReviewPage: View {
    let model: AppModel, review: ReviewModel
    private var g: Game { review.game }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 7) {
                ToolButton(title: "All games", icon: "chevron.left", help: "Back to the list") { model.closeReview() }
                Spacer(minLength: 6)
                ToolButton(title: "Turn", icon: "arrow.up.arrow.down", help: "Look from the other side (⌘R)") { review.isTurned.toggle() }
                ToolButton(title: "Play from here", icon: "play.fill", help: "A new game that begins with this position") { model.choose(from: review.position) }.disabled(!review.position.hasLegalMove)
                ToolButton(title: "Copy PGN", icon: "doc.on.doc", help: "The whole game as text") { model.copy(PGN.text(g)); model.say("The game is copied.") }
                ToolButton(title: "Save PGN", icon: "square.and.arrow.down", help: "The whole game as a file") { FilePanels.save([g.id], model) }
            }
            .frame(height: 38)
            HStack(spacing: 14) {
                VStack(spacing: 10) {
                    BoardHolder(board: review.board).id(ObjectIdentifier(review.board))
                    HStack(spacing: 8) {
                        step("backward.end.fill", "To the start") { review.goTo(0) }.disabled(review.at == 0)
                        step("chevron.left", "One move back") { review.step(-1) }.disabled(review.at == 0)
                        step("chevron.right", "One move on") { review.step(1) }.disabled(review.at == g.steps.count)
                        step("forward.end.fill", "To the end") { review.goTo(g.steps.count) }.disabled(review.at == g.steps.count)
                    }
                }
                panel
            }
        }
        .padding(EdgeInsets(top: 2, leading: 6, bottom: 14, trailing: 16))
    }
    private func step(_ icon: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).frame(width: 34) }.buttonStyle(.chip).help(name).accessibilityLabel(name)
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(g.name(.white)) – \(g.name(.black))").font(.system(size: 15, weight: .semibold)).lineLimit(2)
                Text([Openings.name(g), g.result?.words ?? "Not finished."].compactMap { $0 }.joined(separator: " · ")).font(.system(size: 12)).foregroundStyle(Tone.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if let r = g.review, r.scores.count > 1 { CurveView(curve: r.curve, count: g.positions.count, at: review.at) { review.goTo($0) }.frame(height: 88) }
            if review.isDone { mistakes } else if review.isWorking {
                HStack { ProgressView(value: review.progress).accessibilityLabel("Review"); Button("Stop") { review.stop() }.buttonStyle(.chip) }
            } else if !g.steps.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("See who was better at every move, and the biggest mistakes.").font(.system(size: 12)).foregroundStyle(Tone.secondary).fixedSize(horizontal: false, vertical: true)
                    Button(g.review == nil ? "Review this game" : "Go on with the review") { review.start() }.buttonStyle(.chip)
                }
            }
            words
            NoticeBox(model: model)
            MoveList(game: g, at: review.at, mistakes: Dictionary(uniqueKeysWithValues: review.mistakes.map { ($0.step, $0.weight) })) { review.goTo($0) }.frame(maxHeight: .infinity)
        }
        .modifier(SidePanel())
    }
    /// The biggest ones, as buttons.
    @ViewBuilder private var mistakes: some View {
        let big = review.mistakes.sorted { $0.loss > $1.loss }.prefix(4)
        if big.isEmpty { Text("No big mistakes on either side.").font(.system(size: 13)) } else {
            VStack(alignment: .leading, spacing: 5) {
                Text("Biggest mistakes").font(.system(size: 12, weight: .semibold)).foregroundStyle(Tone.secondary)
                let columns = [GridItem(.flexible(), spacing: 6, alignment: .leading), GridItem(.flexible(), alignment: .leading)]
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(big) { m in Button("\(g.number(m.step)) \(g.notation(m.step))\(m.weight.sign)") { review.goTo(m.step) }.buttonStyle(.chip).accessibilityLabel("\(m.weight.name) of \(m.side.name): \(g.number(m.step)) \(g.notation(m.step))") }
                }
            }
        }
    }
    @ViewBuilder private var words: some View {
        if let m = review.next ?? review.last {
            let p = g.positions[m.step]
            VStack(alignment: .leading, spacing: 4) {
                Text("\(m.weight.name): \(g.number(m.step)) \(g.notation(m.step))").font(.system(size: 13, weight: .bold)).foregroundStyle(Tone.warning)
                if let r = m.reason { Text(r).font(.system(size: 13)) }
                Text("Better: \(p.notation(m.better))").font(.system(size: 13, weight: .semibold))
                if review.next == nil { Button("Show it") { review.goTo(m.step) }.buttonStyle(.chip) } else { Text("Broken red arrow: played. Green arrow: better.").font(.system(size: 11)).foregroundStyle(Tone.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(10)
            .background(.black.opacity(0.25), in: .rect(cornerRadius: 10))
        } else if let r = g.review, r.scores.indices.contains(review.at) {
            Text("Engine: \(Review.words(r.scores[review.at]))").font(.system(size: 13)).foregroundStyle(Tone.secondary)
        }
        if let c = g.comments[review.at] { ScrollView { Text(c).font(.system(size: 12)).italic().frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 64) }
    }
}

/// Who was better: light above the line is Black's part, white below it is White's.
struct CurveView: View {
    let curve: [Double], count: Int, at: Int, choose: (Int) -> Void
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height, u = w / Double(max(1, count - 1))
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Color(hex: 0x23252D))
                Path { p in
                    p.move(to: CGPoint(x: 0, y: h))
                    for (n, c) in curve.enumerated() { p.addLine(to: CGPoint(x: Double(n) * u, y: h * (1 - c))) }
                    p.addLine(to: CGPoint(x: Double(curve.count - 1) * u, y: h))
                }
                .fill(Color(hex: 0xF1ECE2))
                Path { p in p.move(to: CGPoint(x: 0, y: h / 2)); p.addLine(to: CGPoint(x: w, y: h / 2)) }.stroke(Color(hex: 0x8A8A90), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                Rectangle().fill(Color(hex: 0xE2402E)).frame(width: 2).offset(x: min(w - 2, max(0, Double(at) * u - 1)))
            }
            .clipShape(.rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Tone.edge))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { choose(Int(($0.location.x / u).rounded())) })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Who was better")
        .accessibilityValue(curve.indices.contains(at) ? "White \(Int((curve[at] * 100).rounded())) percent" : "Not known yet")
        .accessibilityAdjustableAction { choose($0 == .increment ? at + 1 : at - 1) }
        .help("White’s part is light, Black’s part is dark. Click to go there.")
    }
}
