# Developer Notes — AI Chess Coach

Technical reference for working on this codebase. See `PRD.md` for the full
product spec and `README.md` for user-facing setup/usage.

## Status

**Phases 1–3 complete, plus menu navigation:** core chess rules engine,
interactive board UI, a live Stockfish analysis pipeline, the three
Module-1/2/3 curriculum trainers, and a real main menu wiring all of it
together.

Not yet implemented: post-game analyzer/SRS, LLM coach bridge (Phases 4–5 of
the PRD).

## Architecture

### Core (`src/core/`)

- `ChessBoardState.gd` — mailbox board, FEN parse/export, pseudo-legal move generation.
- `MoveValidator.gd` — king-safety filtering, checkmate/stalemate/insufficient-material, repetition tracking.
- `SanNotation.gd` — shared SAN generator (with disambiguation and +/# suffixes) used by both the board UI and the curriculum trainers, so move matching is consistent everywhere.

### Engine (`src/engine/`)

- `UciWorker.gd` — threaded Stockfish UCI process manager (`OS.execute_with_pipe()` + `Thread`), MultiPV/UCI_Elo support, thread-safe signals via `call_deferred()`, clean shutdown with zero zombie processes. Note: the pipe's `get_line()` does not reliably block until a full line is ready (observed empirically), so the reader loop polls with a short sleep on empty reads rather than assuming a blocking call.
- `StockfishLocator.gd` — finds a usable Stockfish binary (bundled `bin/stockfish`, Homebrew/system paths, or `PATH`), shared by every screen that spawns its own engine.

### Curriculum (`src/curriculum/`)

- `BoardVisionDrill.gd` — coordinate/color flash prompts with a reaction-time/accuracy heatmap, a threat scanner (hanging pieces, pins, available checks — all derived from `MoveValidator`, not reimplemented), and a FEN/notation-sequence checker.
- `OpeningTrainer.gd` — loads `assets/data/openings.json`; Guided Mode auto-plays a book line with per-move key-idea commentary, Test Mode asks the student for their side's moves and hints (without revealing) on a miss.
- `EndgameTrainer.gd` — loads `assets/data/endgames.json`; verifies each student move against Stockfish at depth 20+, using `MoveValidator`'s own checkmate/stalemate detection (not the engine) for terminal positions, since Stockfish reports no score line for those.

### Screens (`src/ui/`)

- `MainMenu.tscn` — the app's entry point. Buttons route to each mode below, or Quit.
- `BoardView.gd` / `BoardView.tscn` — the reusable interactive board: click/drag-and-drop moves, White/Black flip, coordinate modes (On/Off/Hover), promotion modal, arrow/highlight overlay canvas. Used by every screen below. A `moves_enabled` flag and `square_clicked` signal let drill screens reuse it in "click a square" mode instead of full chess-move mode.
- `AnalysisBoard.tscn` — live Stockfish analysis: eval bar + up to 3 MultiPV candidate-move arrows, refreshed after every move.
- `BoardVisionScreen.tscn` — Coordinate Flash and Color/Rank Flash drills, with live accuracy/reaction-time stats.
- `OpeningTrainerScreen.tscn` — pick a book line; Guided Mode steps through it with commentary, Test Mode asks you to supply your side's moves from memory.
- `EndgameTrainerScreen.tscn` — pick an endgame scenario; each move you make is checked against Stockfish depth 20+ for whether it's still winning/drawing.

Every screen has a "< Back to Menu" button that returns to `MainMenu.tscn` via
`get_tree().change_scene_to_file()`.

## Project configuration notes

- **`window/dpi/allow_hidpi=false`** in `project.godot` is deliberate, not an
  oversight. With it enabled (the default), Godot renders the 1280×800
  design canvas natively on Retina displays, but the resulting OS window is
  only ~640×432 *points* — physically tiny, making every font/button look
  cramped. Disabling hidpi makes the window a proper 1280×832-point window at
  the cost of some rendering crispness on Retina screens. If you re-enable
  hidpi, re-check every screen's layout at actual on-screen size before
  assuming proportions are fine.
- `window/stretch/mode="canvas_items"` + `aspect="keep"` so the UI scales
  correctly if the window is resized.
- `gui/theme/custom` points at `assets/theme/AppTheme.tres`, which sets the
  default font size to 20 (Godot's built-in default of 16 reads too small
  once the window-size fix above is in place). Several screens override this
  further per-label (e.g. `EndgameTrainerScreen`'s multi-line info label uses
  18pt to fit 4 lines in its box) — when adding new UI, size label boxes
  generously or the text will silently overflow into neighboring elements.
  This happened once already (`EndgameTrainerScreen`'s info label bled into
  the board) and was caught only by screenshotting, not by any test.
- Global `class_name` scripts (`ChessBoardState`, `MoveValidator`,
  `UciWorker`, every curriculum/UI class, etc.) require Godot's editor to
  have scanned the project at least once to populate `.godot/global_script_class_cache.cfg`.
  This is gitignored and rebuilds automatically, but a fresh checkout run
  headlessly via `--script` will fail to resolve global class names until
  you've run:
  ```sh
  /Applications/Godot.app/Contents/MacOS/Godot --headless --editor --quit-after 6 --path .
  ```
  (give it enough frames — 2 is sometimes not enough for the scan to finish).

## Running tests

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot

# Chess rules: perft(1-4) for start position and KiwiPete, castling,
# en passant, stalemate/checkmate, insufficient material, FEN round-trip.
$GODOT --headless --script res://tests/test_chess_rules.gd

# BoardView smoke test: flip, move application, coach-overlay plumbing.
$GODOT --headless --script res://tests/smoke_boardview.gd

# UciWorker: spawns Stockfish, verifies uciok, solves a verified mate-in-2
# position, checks malformed-FEN rejection, and confirms clean shutdown
# (no zombie process).
$GODOT --headless --script res://tests/test_uci_worker.gd

# AnalysisBoard integration smoke test: boots the live-analysis screen, waits
# for the first MultiPV pass, plays a move, checks the eval bar/arrows refresh.
$GODOT --headless --script res://tests/smoke_analysisboard.gd

# Curriculum: BoardVisionDrill prompt/threat-scanner/notation logic,
# OpeningTrainer guided+test modes against the real openings.json dataset,
# EndgameTrainer's engine-verified win/draw classification (including the
# stalemate-blunder edge case Stockfish reports with no score line for).
$GODOT --headless --script res://tests/test_curriculum.gd

# Smoke test every screen scene (MainMenu, AnalysisBoard, BoardVisionScreen,
# OpeningTrainerScreen, EndgameTrainerScreen) boots without a script error.
$GODOT --headless --script res://tests/smoke_all_screens.gd

# Navigation: drives every menu button and every screen's Back button
# through the real change_scene_to_file() code path and checks the active
# scene actually swaps each time.
$GODOT --headless --script res://tests/test_navigation.gd
```

All exit 0 on success, non-zero on failure. Stockfish must be reachable at
`/opt/homebrew/bin/stockfish`, `/usr/local/bin/stockfish`, `bin/stockfish`,
or on `PATH` (see `StockfishLocator.gd`).

### Why some tests drive a `_process()` loop instead of just running in `_initialize()`

`UciWorker` reports back from its reader thread via `call_deferred()`, and
`BoardView`/scene trees only flush deferred calls between main-loop
iterations. A test script that does everything synchronously in
`_initialize()` (before any frame has run) will see `null`/empty state for
anything that depends on `_ready()` or a threaded signal — this bit us twice
(see `smoke_boardview.gd`'s history and `test_uci_worker.gd`). The fix used
throughout: override `_process(delta) -> bool` as a small state machine,
returning `true` to end the loop once assertions are done.

### Why `test_navigation.gd` doesn't use simulated mouse clicks

Screen-coordinate click automation (via `osascript`/System Events) proved
unreliable in this environment — clicks landed on the wrong element or were
swallowed depending on window focus/Retina-coordinate quirks unrelated to
app correctness. `test_navigation.gd` instead calls `button.pressed.emit()`
directly and asserts `current_scene` swapped as expected, which exercises
the exact same signal-connected code path far more reliably than screen
automation.

## Known verified chess positions

A few test fixtures are worth knowing about if you touch them, since they
were derived empirically against the actual Stockfish binary (not hand-
calculated) to avoid introducing incorrect "known" chess facts:

- Mate-in-2 test position: `8/8/k7/2K5/8/8/2Q5/8 w - - 0 1`, solution `c2h7`
  (`tests/test_uci_worker.gd`).
- Stalemate-blunder position: `7k/8/6K1/8/8/8/8/6Q1 w - - 0 1`, `Kh6??`
  stalemates Black (`tests/test_curriculum.gd`).
- `assets/data/endgames.json` outcomes (`win`/`draw`) were each confirmed via
  `go depth 20+` against Stockfish before being written down.

## Not yet implemented

- Post-game batch analyzer / mistake-to-puzzle SRS queue (Phase 4 of the PRD).
- LLM coach bridge — `CoachOrchestrator.gd`, rating-calibrated prompts,
  structured JSON arrow/highlight output, offline fallback (Phase 5).
- The curriculum modules are logic-layer + screen complete, but
  `PgnExporter.gd` (mentioned in the PRD's directory layout) hasn't been
  needed yet since nothing exports PGN at this stage.
