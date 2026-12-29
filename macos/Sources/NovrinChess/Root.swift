import ChessCore
import NovrinUI
import SwiftUI

struct RootView: View {
    @Bindable var model: AppModel
    private static let sections = [
        AppSection("play", "Play", emblem: .chess, palette: .indigo),
        AppSection("puzzles", "Puzzles", emblem: .puzzles, palette: .orange),
        AppSection("games", "Games", emblem: .games, palette: .teal),
        AppSection("lessons", "Lessons", emblem: .learn, palette: .pink),
        AppSection("settings", "Settings", emblem: .settings, palette: .violet, atBottom: true),
    ]
    /// A board needs the room.
    private var isWide: Bool {
        switch model.page {
        case .play: model.game != nil || model.editor != nil
        case .puzzles: model.puzzles.now != nil
        case .games: model.review != nil
        case .lessons: model.lessons.now != nil
        case .settings: false
        }
    }

    var body: some View {
        Shell(Self.sections, current: Binding { model.page.rawValue } set: { model.page = .init(rawValue: $0) ?? .play }, compact: isWide) { id in
            switch id {
            case "puzzles": PuzzlesPage(model: model)
            case "games": GamesPage(model: model)
            case "lessons": LessonsPage(model: model)
            case "settings": SettingsPage(model: model)
            default: PlayPage(model: model)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter { ["pgn", "txt"].contains($0.pathExtension.lowercased()) }
            model.read(files)
            return !files.isEmpty
        }
        .overlay(alignment: .bottom) { if let t = model.troubles.first { TroubleBar(text: t) { model.closeTrouble() } } }
    }
}
