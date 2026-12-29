# Novrin Chess

Chess for the Mac: against the computer, or two of you at one Mac.

- **Eight levels**, from a beginner who overlooks things to one that is very hard to beat. Each one clearly beats the one before.
- **Look back at a game:** a curve shows who was better, and the biggest mistakes come with the better move.
- **203 puzzles**, from mate in one to mate in three and winning a piece. Each has exactly one solution, checked twice.
- **Ten short lessons:** how every piece moves, castling, en passant, and simple mates.
- **Help when you want it:** a hint, take back, the squares a piece can go to, and a question before a big mistake.
- **Clocks** for quick and slow games, or none.
- **Your own positions**, set up by hand or pasted as FEN. Games go in and out as PGN.
- **Three kinds of pieces and three boards**, light and dark, all drawn for this app.
- **For everybody:** drag or click your moves, or type them in games and puzzles. VoiceOver reads every square.

No advertising, no purchases, no account. The chess engine is our own and runs on your Mac.

## Your game is safe

- It is saved after every move and is there again when you come back. A new game never replaces a running one; both are under Games.
- Taking back a move of a finished game starts a new one. The finished game stays.
- A damaged file, or one from a newer version, is never overwritten. The app says so and goes on.
- Deleted games go to the Trash.

All rules are in [docs/design.md](docs/design.md).

## Keys

| Key | Does |
|---|---|
| `e4` ↩, `Nf3` ↩, `O-O` ↩ | plays that move; `e2e4` works too |
| Arrow keys, Space | move over the board, pick and put down |
| Esc | let go |
| ⌘N | new game |
| ⌘Z and ⇧⌘Z | take back, bring back |
| ⌘I | hint |
| ⌘. | the computer moves now |
| ⌘P | pause |
| ⌘R | turn the board |
| ⌘← and ⌘→ | look one move back, one on |
| ⌘C and ⌘V | copy the position (FEN); paste a position or games |
| ⌥⌘C | copy the game (PGN) |
| ⌘O | open a PGN file |
| ⌘1 to ⌘4, and ⌘, | Play, Puzzles, Games, Lessons, Settings |
| ⌃⌘F | full screen |

To reach all buttons with Tab, switch on Keyboard navigation in System Settings, Keyboard.

## Limits

- The levels are measured against each other only. They are not an official rating.
- Variations inside a PGN file are left out; the main game and its comments are kept.
- The reason for a mistake is only given when the engine can really show it.
- It has been tried on one Mac with Apple silicon. It has not been tried on Intel or on other Macs yet, and the download is for Apple silicon only.

## Privacy

It never uses the internet. Games, progress and settings stay in `~/Library/Application Support/Novrin Chess`.

## Install

Needs macOS 14 or later and Apple silicon. The app is not signed with a paid Apple account, so macOS blocks it the first time. Try to open it once, then choose **Open Anyway** in System Settings, Privacy & Security.

## Build

- `macos/Sources/ChessCore`: rules, engine, levels, review, puzzles, lessons, files and sounds, without the window.
- `macos/Sources/PlainChess`: the rules a second time, simple and slow, written apart. Tests compare both.
- `macos/Sources/ChessLab`: a tool that lets levels play each other and looks for puzzles. It is not part of the app.
- `macos/Sources/NovrinChess`: the app. It uses `novrin-kit`, which must be in the folder next to this one.

```bash
cd macos && swift test
```

```bash
macos/package.sh
```

The app and the disk image are then in `macos/dist`.

For trying things out, in a debug build only:

| Setting | Does |
|---|---|
| `NOVRIN_DATA=<folder>` | keeps games, progress and settings there; no sound |
| `NOVRIN_DEMO=1` | keeps everything in a temporary folder of its own; no sound |
| `NOVRIN_SNAPSHOT=<folder>` | draws the window into files there and quits; `NOVRIN_SCENE` is a list such as `game:classic:slate:light,review` (all names are in `Demo.swift`), `NOVRIN_SIZE` is `1200x740` |
| `NOVRIN_SELFTEST=<empty folder>` | plays through the app’s own buttons, keys, menu and squares, without sound, and ends with code 0 when all was right; `NOVRIN_PART` is 1 or 2 for one half of it |
| `NOVRIN_MEASURE=<seconds>` | with `NOVRIN_DEMO=1`: how much processor time the app needs while you think; `NOVRIN_SCENE` is `start`, `board` or `clock` |
