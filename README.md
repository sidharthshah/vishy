# AI Chess Coach

Local-first desktop chess coach: Godot 4 frontend, Stockfish UCI engine,
optional local/cloud LLM for pedagogical explanations. See `PRD.md` for the
full spec.

## Status

**Phases 1–3 complete, plus menu navigation:** core chess rules engine,
interactive board UI, a live Stockfish analysis pipeline, the three
Module-1/2/3 curriculum trainers, and a real main menu wiring all of it
together.

- `src/core/ChessBoardState.gd` — mailbox board, FEN parse/export, pseudo-legal move generation.
- `src/core/MoveValidator.gd` — king-safety filtering, checkmate/stalemate/insufficient-material, repetition tracking.
- `src/core/SanNotation.gd` — shared SAN generator (with disambiguation and +/# suffixes) used by both the board UI and the curriculum trainers, so move matching is consistent everywhere.
- `src/engine/UciWorker.gd` — threaded Stockfish UCI process manager (`OS.execute_with_pipe()` + `Thread`), MultiPV/UCI_Elo support, thread-safe signals via `call_deferred()`, clean shutdown with zero zombie processes.
- `src/engine/StockfishLocator.gd` — finds a usable Stockfish binary (bundled, Homebrew/system paths, or `PATH`), shared by every screen that spawns its own engine.
- `src/curriculum/BoardVisionDrill.gd` — coordinate/color flash prompts with a reaction-time/accuracy heatmap, a threat scanner (hanging pieces, pins, available checks — all derived from `MoveValidator`, not guessed), and a FEN/notation-sequence checker.
- `src/curriculum/OpeningTrainer.gd` — loads `assets/data/openings.json`; Guided Mode auto-plays a book line with per-move key-idea commentary, Test Mode asks the student for their side's moves and hints (without revealing) on a miss.
- `src/curriculum/EndgameTrainer.gd` — loads `assets/data/endgames.json`; verifies each student move against Stockfish at depth 20+, using `MoveValidator`'s own checkmate/stalemate detection (not the engine) for terminal positions, since Stockfish reports no score line for those.

### Screens (`src/ui/`)

- `MainMenu.tscn` — **the app's entry point.** Buttons route to each mode below, or Quit.
- `BoardView.gd` / `BoardView.tscn` — the reusable interactive board: click/drag-and-drop moves, White/Black flip, coordinate modes (On/Off/Hover), promotion modal, arrow/highlight overlay canvas. Used by every screen below. A `moves_enabled` flag and `square_clicked` signal let drill screens reuse it in "click a square" mode instead of full chess-move mode.
- `AnalysisBoard.tscn` — live Stockfish analysis: eval bar + up to 3 MultiPV candidate-move arrows, refreshed after every move.
- `BoardVisionScreen.tscn` — Coordinate Flash and Color/Rank Flash drills, with live accuracy/reaction-time stats.
- `OpeningTrainerScreen.tscn` — pick a book line; Guided Mode steps through it with commentary, Test Mode asks you to supply your side's moves from memory.
- `EndgameTrainerScreen.tscn` — pick an endgame scenario; each move you make is checked against Stockfish depth 20+ for whether it's still winning/drawing.

Every screen has a "< Back to Menu" button that returns to `MainMenu.tscn`.

Not yet implemented: post-game analyzer/SRS, LLM coach bridge (Phases 4–5 of the PRD).

## Requirements

- Godot 4.8 (this repo assumes `/Applications/Godot.app` on macOS; adjust paths below if installed elsewhere).
- Stockfish on `PATH` (`brew install stockfish`).

## Running the app

Open `project.godot` in the Godot editor and press Play, or run it directly:

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path .
```

It boots straight into the main menu. The first time you open the project
(editor, or `--headless --editor --quit-after 6 --path .`), Godot builds a
`.godot/` cache that resolves global `class_name` scripts. This is gitignored
and rebuilds automatically.

## Running tests

```sh
# Chess rules: perft(1-4) for start position and KiwiPete, castling,
# en passant, stalemate/checkmate, insufficient material, FEN round-trip.
/Applications/Godot.app/Contents/MacOS/Godot --headless --script res://tests/test_chess_rules.gd

# BoardView smoke test: flip, move application, coach-overlay plumbing.
/Applications/Godot.app/Contents/MacOS/Godot --headless --script res://tests/smoke_boardview.gd

# UciWorker: spawns Stockfish, verifies uciok, solves a verified mate-in-2
# position, checks malformed-FEN rejection, and confirms clean shutdown
# (no zombie process).
/Applications/Godot.app/Contents/MacOS/Godot --headless --script res://tests/test_uci_worker.gd

# AnalysisBoard integration smoke test: boots the live-analysis screen, waits
# for the first MultiPV pass, plays a move, checks the eval bar/arrows refresh.
/Applications/Godot.app/Contents/MacOS/Godot --headless --script res://tests/smoke_analysisboard.gd

# Curriculum: BoardVisionDrill prompt/threat-scanner/notation logic,
# OpeningTrainer guided+test modes against the real openings.json dataset,
# EndgameTrainer's engine-verified win/draw classification (including the
# stalemate-blunder edge case Stockfish reports with no score line for).
/Applications/Godot.app/Contents/MacOS/Godot --headless --script res://tests/test_curriculum.gd

# Smoke test every screen scene (MainMenu, AnalysisBoard, BoardVisionScreen,
# OpeningTrainerScreen, EndgameTrainerScreen) boots without a script error.
/Applications/Godot.app/Contents/MacOS/Godot --headless --script res://tests/smoke_all_screens.gd

# Navigation: drives every menu button and every screen's Back button
# through the real change_scene_to_file() code path and checks the active
# scene actually swaps each time.
/Applications/Godot.app/Contents/MacOS/Godot --headless --script res://tests/test_navigation.gd
```

All exit 0 on success, non-zero on failure. Stockfish must be reachable at
`/opt/homebrew/bin/stockfish`, `/usr/local/bin/stockfish`, `bin/stockfish`,
or on `PATH` (see `StockfishLocator.gd`).
