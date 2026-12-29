# Novrin Chess: design

Chess for one or two people at one Mac: play the computer, solve puzzles, review your games, learn the rules.
Native Swift, Mac first. No account, no internet, no advertising, no purchases.

## Rules

All rules of chess: castling, en passant, promotion to four pieces, check, mate, stalemate.
A game that is played in the app ends by itself:

- **Mate** and **stalemate**. Mate comes before every draw.
- **Repetition**: the same position for the third time. Same means: pieces, side to move, castling rights, and an en passant capture that is really legal.
- **Fifty moves** by each side without a pawn move or a capture.
- **Too few pieces**: king against king, with at most one knight, or only bishops that all stand on squares of one colour.
- **Length**: after 600 moves of each side the game ends as a draw. The app keeps no longer ones.
- **Time**: who runs out of time loses. It is a draw when the other side could not mate with any help (for example a lone king).
- **Giving up**, or a **draw** two people agree on.

Tournament players must claim the draws by repetition and fifty moves; here they come by themselves. Games read from a PGN file may go on after such a point,
since the players did not claim it.

### Positions and FEN

`Position` holds eight 64-bit boards (six kinds of piece, two colours), side to move, castling rights, en passant, both counters and a key.
Making a move copies it, so taking back is only going to an earlier copy.

A position is **accepted** when it has 8 × 8 squares, exactly one king each, at most 16 pieces and 8 pawns each, no pawn on the first or last row, and the side that is
not to move is not in check. Castling rights without king and rook at home are dropped. An en passant square is kept only when a legal capture exists.
Counters are limited (fifty-move counter 0 to 100, move number 1 to 9999). A FEN text longer than 200 characters is refused. Every refusal has a plain reason.

### PGN

Reading takes files up to 32 MB, up to 5,000 games at once, 1,200 half moves for each game, tags up to 250 characters, at most 40 tags. Text is UTF-8, otherwise Latin-1.
It accepts what other programs write: `0-0`, missing `x` or `=`, long moves, check marks that are wrong, `!?`, numbers, `;` and `%` lines.
Comments in the main line are kept (1,000 characters each). Side lines and `$` marks are skipped, without recursion.
A game with a move that is impossible or cannot be read is **named and skipped**; the others are read. A new `[Event` line after an empty line begins a new game even inside a comment
that was never closed. Writing gives the standard seven tags first, then the others, lines up to 80 characters, and can be read again to the same game.

## The engine

Own work, in Swift, one thread. No code, tables or numbers of other engines.

- **Search**: deeper step by step; alpha-beta with a narrow window, a table of known positions (32 MB), captures looked at to the end, order by table move, captures that win, two quiet killers and history.
  It leaves out or shortens hopeless late moves, tries a pass, and looks deeper when in check.
- **Value of a position**: pieces, places (by formulas, blended from opening to ending), moving room, pawns (double, alone, passed), pair of bishops, rooks on open lines, shelter of the king, and driving a lone king to the edge.
- **Draws** by repetition, fifty moves and too few pieces are part of the search; the game so far is given to it.
- **Always ends**: a limit on nodes, on time or on depth, and a stop flag that is looked at every 1,024 nodes. At most 128 half moves deep, with room set aside before, on a thread of its own with a stack of 16 MB.
  It always gives a legal move when there is one, also when it is stopped at once.

**Quiet Mac.** It thinks only when it is its turn, or when a hint, a warning or a review was asked for. It never thinks while the user thinks. One search at a time; a new one stops the last.
Nothing is thought while the game is paused.

### Levels

Eight levels. They are only called levels: nothing was measured against people, so there is no rating.

A weak level is not a strong one with random moves. It looks at few half moves, and it **overlooks** moves as people do: each move of the other side (and at low levels its own) has a chance of not being seen. The chance is higher for
long moves along a diagonal, moves backwards, knight moves and quiet moves, and lower for taking back where something was just taken, and for moves of a piece that moved last. The result is a game in which pieces are left standing or a threat is missed, but moves
have an aim. A little uncertainty in the judgement gives variety. What is overlooked comes from the position and a number of the game, so a level does the same again in tests.
Levels 6 to 8 overlook nothing; they differ in how many positions they look at. All levels choose first moves from a small own list of openings.
With a clock the computer takes a sensible part of its time.

They are measured by matches of each level against the next (`ChessLab match`), from many short openings with both colours. The results are below under *Measured*.

### Hint, warning

- **Hint**: a second of thinking at full strength, shown as an arrow and in words. Counted in the game.
- **Warning** (off, can be switched on): before a move of a person is played, a short search compares it with the best. When it lowers the chance to win by 15 points or more, as a knight for a pawn does, and the game was not
  already decided, the app asks "Look again?" and says what the other side could do, when that can be shown. The person decides. Nothing is asked when only one move is possible.

## Review

Each position of a finished game gets the same number of nodes. The result is a value for each position and the best line. It can be stopped and goes on where it was. It is saved with the game.

- **Curve**: chance to win from the value by one formula, 50 % in the middle. Mate is the edge.
- **Mistakes**: how much this chance fell with a move. 10 points: inaccuracy, 20: mistake, 30: blunder. The biggest ones are listed for both sides.
- **Reason in words** only when it follows from the search and the rules, otherwise only the better move is named:
  mate that can now be forced (the search found it to the end); a mate that was missed; a piece that can be taken and is lost by the count of all exchanges on its square; a piece that could have been won in the same sense; a win that became a stalemate.

## Puzzles

About 200, made by `ChessLab puzzles` from games the app's own levels played against each other. None is taken from a collection.

- **Mate in one, two, three**: at every step of the line exactly one move mates in the number of moves that is left. All legal moves are tried against all defences to the end, without shortcuts.
- **Win a piece**: exactly one move wins at least a knight's worth within the search depth, and every other move at least a pawn and a half less. All moves of the user in the line have this property.
- The other side plays the stored defence, the longest or the one that loses least.
- Similar puzzles (same pattern of kinds, squares and pieces near the king) are taken only once.
- **Difficulty** 1 to 5 from what can be counted: length, number of possible moves, whether the first move is quiet, gives something up, or is a check or capture. The list is sorted by it.
- **Second check**: the tests hold a second, slow implementation of the rules, written separately with a plain board of 64 squares and no code of the engine, with its own searches for mate and for material. It checks every puzzle again: the solution works and it is the only one.

A wrong move is taken back with a word. A hint shows the piece first, then the move. Solved puzzles are marked; there are no streaks and no points.

## Lessons

Short steps on a board: how each piece moves (reach the marked squares), taking, check, mate and stalemate, castling, en passant, promotion; mates with queen and king, two rooks, on the back row.
Each step says what to do and checks it by the rules.

## A game cannot be lost

- Every game has a number of its own and a file of its own, `games/<number>.json`. The running game is one of them. It is saved after every move, take back, pause, and when the app is left.
  A finished game is the same file with a result, so there is no step in which it could disappear.
- Wins against each level are counted from the games that are there, so there is no second count that could differ.
- Starting a new game never deletes the old one: an unfinished game stays under Games and can be continued. Only the user deletes games, after a question, and they go to the Mac's Trash.
- Moves that were taken back can be brought back until another move is played; they are saved too.
- **Pause**: clocks and computer rest when the user pauses, goes to another page, or the window is closed or minimised. No game is lost on time while the board is not on the screen.

## Saved data

`~/Library/Application Support/Novrin Chess/`, JSON, readable by the user only.

| File | Holds |
|---|---|
| `games/<number>.json` | one game: players, start, moves, clocks, result, tags, comments, review |
| `progress.json` | puzzles solved, lessons done, which game is on the board |
| `settings.json` | look, sound, help, last choices |

Each has `version`. Saving writes a new file beside the old one, brings it to the disk, and swaps it. Only games read from a PGN file are not brought to the disk one by one: the file still has them.

- **Damaged** (cannot be read, or its moves are not legal: every game is played through when it is read): renamed to `<name> damaged <n>.json`, never deleted or overwritten, and the app says so. Other games are not touched.
- **Newer version**: not touched and not overwritten; the app says so. For progress and settings this version keeps its own file beside it, `<name> v1.json`. When both can be read later they are put together.
- **Cannot be saved**: the app says so, play goes on, and every later save tries again.
- A second copy of the app on the same data brings the first to the front and ends.

## Look

The family's window: dark glass, sidebar, emblems. The board is a real object on it.

- **Pieces** are drawn in code: *Carved* (ivory and dark wood, turned, with light from the upper left), *Classic* (clear lines as in chess books), *Simple* (plain bold shapes). Easy to tell apart in every size, white and black also without colour.
- **Boards**: *Walnut*, *Meadow*, *Slate*, each light and dark, after the Mac or by choice.
- Last move: tinted squares. Picked: a frame. Possible moves: dots, rings for captures (can be switched off). Check: a red glow and a frame round the king. Hint and better move: arrows. Never by colour alone.
- **Movement**: a piece slides for a fifth of a second. With *Reduce motion* it changes place with a short fade.
- **Sharp**: pieces are drawn anew for the size and screen, on whole pixels. Each is a Core Animation layer, so nothing is drawn while nothing changes.
- **Sounds** are worked out in code: soft wood on wood, quiet, with a volume and an off switch. No sound in tests and demos.

## For everybody

- Mouse: drag, or click a piece and then a square. The board can be turned; two people can let it turn by itself.
- Keys: arrows go over the board, Return picks and puts. Or type a move: `e4`, `Nf3`, `O-O`, `e7e8q`, then Return. Commands are in the menu with ⌘.
- VoiceOver: each square is a button with its name and piece. Every move is spoken in words.

## Files from others

PGN and FEN come in through the Open window, by dropping, or by pasting. The app declares no file types, so it never becomes the standard app for PGN.

## Parts

`ChessCore` (rules, FEN, PGN, engine, review, puzzles, lessons, files, sounds; no window), `NovrinChess` (the app), `ChessLab` (matches and puzzle making, not in the app), `PlainChess` (the rules once more, plain and slow, only for tests and puzzle making), tests.

## Measured

On an M1 Max. Matches of 100 games from short openings, each played with both colours; a draw counts half.

| Match | Points of the higher level |
|---|---|
| 1 against moves by chance | 100 % |
| 2 against 1 | 87 % |
| 3 against 2 | 84 % |
| 4 against 3 | 80 % |
| 5 against 4 | 94 % |
| 6 against 5 | 85 % |
| 7 against 6 | 100 % |
| 8 (with 400,000 positions a move, less than in the app) against 7, 24 games | 100 % |

The engine looks at 2 to 2.7 million positions a second. While the user thinks, the app needs under 0.01 % of one processor core, and 0.2 % with a running clock. A move on the board takes about 10 ms.

## Later

Side lines in PGN, more than one thread, other systems.
