# Developer Notes — AI Chess Coach

Technical reference for working on this codebase. See `PRD.md` for the full
product spec and `README.md` for user-facing setup/usage.

## Status

**Phases 1–3 complete, plus menu navigation and a Chess Puzzle mode:** core
chess rules engine, interactive board UI, a live Stockfish analysis
pipeline, the three Module-1/2/3 curriculum trainers, a forced-mate puzzle
trainer (not in the PRD's phase list — added as its own mode, distinct from
the PRD's Phase 4 "mistake-to-puzzle" pipeline, which requires a full
sparring/game-analyzer pipeline that doesn't exist yet), and a real main
menu wiring all of it together.

Not yet implemented: post-game analyzer/SRS, LLM coach bridge (Phases 4–5 of
the PRD).

## Architecture

### UI foundation (`src/ui/`)

- `Palette.gd` — single source of truth for every color token in the style
  guide (board colors, interface surfaces, AI/action accents, arrow colors).
  Every screen/control should read from here rather than hardcoding hex
  literals, so a palette revision is a one-file change.
- `ModeCard.gd` / `ModeCard.tscn` — the main menu's clickable card component
  (icon badge + title + accent-colored pill badge), styled per the guide's
  "glassmorphic card" look. Built once, instanced 4x in `MainMenu.tscn` with
  just exported-property overrides (`icon_glyph`, `title_text`, `badge_text`,
  `accent_color`).
- Piece artwork lives in `assets/pieces/*.svg` (the "cburnett" set — see
  `ATTRIBUTION.md` there) and is rendered via `draw_texture_rect()` in
  `BoardView._draw_pieces()`/`_draw_drag_ghost()`. Not Unicode glyphs — an
  earlier version rendered pieces as Unicode chess characters via the
  fallback font, which looked inconsistent/dated across platforms.
- Each screen owns its **own** Flip Board / Coordinates controls in its top
  bar (wired via `BoardView.flip_board()` / `set_coordinate_mode()` and the
  `BoardView.populate_coordinate_toggle()` helper) — `BoardView` itself does
  not have these controls built in. See the layout gotchas below for why.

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
- `PuzzleTrainer.gd` — loads `assets/data/puzzles.json`; same solve-and-auto-reply pattern as `OpeningTrainer`'s Test Mode (the student's moves are checked against a fixed solution line, forced opponent replies auto-play), but every puzzle's solution is a complete forced-mate sequence rather than book theory, so correctness is just "did you reach checkmate."

### Screens (`src/ui/`)

- `MainMenu.tscn` — the app's entry point. Buttons route to each mode below, or Quit.
- `BoardView.gd` / `BoardView.tscn` — the reusable interactive board: click/drag-and-drop moves, White/Black flip, coordinate modes (On/Off/Hover), promotion modal, arrow/highlight overlay canvas. Used by every screen below. A `moves_enabled` flag and `square_clicked` signal let drill screens reuse it in "click a square" mode instead of full chess-move mode.
- `AnalysisBoard.tscn` — live Stockfish analysis: eval bar + up to 3 MultiPV candidate-move arrows, refreshed after every move.
- `BoardVisionScreen.tscn` — Coordinate Flash and Color/Rank Flash drills, with live accuracy/reaction-time stats.
- `OpeningTrainerScreen.tscn` — pick a book line; Guided Mode steps through it with commentary, Test Mode asks you to supply your side's moves from memory.
- `EndgameTrainerScreen.tscn` — pick an endgame scenario; each move you make is checked against Stockfish depth 20+ for whether it's still winning/drawing.
- `PuzzleTrainerScreen.tscn` — pick a puzzle, find the forced-mate sequence; wrong guesses are rejected without revealing the answer, "Next Puzzle" unlocks once you deliver checkmate.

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
- `gui/theme/custom` points at `assets/theme/AppTheme.tres` — the style
  guide's type system (Plus Jakarta Sans at weights 400/500/600/700 via
  `FontVariation`, Space Mono for future coordinate labels) and card-style
  Button/OptionButton/PanelContainer styleboxes. **Don't hand-edit this
  `.tres` file** — it's generated by `tools/build_theme.gd` (see below).
  Several screens override font size further per-label (e.g.
  `EndgameTrainerScreen`'s multi-line info label uses 18pt to fit 4 lines in
  its box) — when adding new UI, size label boxes generously or text will
  silently overflow into neighboring elements. This happened once already
  (`EndgameTrainerScreen`'s info label bled into the board) and was caught
  only by screenshotting, not by any test.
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

## Style guide / theme pipeline

The UI follows a design system (`Style-Guide.png`, not checked in): dark mode,
forest-and-ivory board, Plus Jakarta Sans / Space Mono type, specific hex
tokens for every surface and accent. Implementation:

- **Fonts** are bundled as project assets (`assets/fonts/*.ttf`), not system
  fonts — installed once via `brew install --cask font-plus-jakarta-sans
  font-space-mono` and copied out of `~/Library/Fonts/` into the repo, then
  imported by letting the Godot editor scan the project (same mechanism as
  the class-name cache: `--headless --editor --quit-after N --path .`).
  Raw `.ttf` files can't be `load()`-ed via `--script` until Godot has
  generated their `.import` sidecar files this way.
- **`tools/build_theme.gd`** builds `assets/theme/AppTheme.tres` (and
  standalone `JakartaRegular.tres`/`JakartaSemiBold.tres`/etc. for one-off
  overrides) programmatically — `FontVariation` resources with embedded
  `base_font` references are fragile to hand-author in `.tres` text format,
  so the theme is code-generated instead. Re-run it after changing any
  color/weight/size token:
  ```sh
  /Applications/Godot.app/Contents/MacOS/Godot --headless --script res://tools/build_theme.gd
  ```
- **Piece artwork** (`assets/pieces/*.svg`) is the open-source "cburnett" set,
  fetched directly via `curl` from `lichess-org/lila`'s public repo (CC
  BY-SA 3.0 — see `assets/pieces/ATTRIBUTION.md`) rather than hand-drawn or
  rendered from a font. Note `WebFetch` is unsuitable for this — it runs
  fetched content through a summarizing model, which would mangle raw SVG
  XML; use `curl`/`Bash` for exact file bytes. Each SVG's `.import` file has
  `svg/scale` bumped from the default `1.0` to `4.0` so the rasterized
  texture stays crisp at typical board sizes (~100–150px squares) rather
  than upscaling a blurry 45×45 source raster.

### Gotcha: `set_anchors_preset()` can bake in stale offsets

`ModeCard.gd` builds its child layout in `_ready()`. The first version called
`margin.set_anchors_preset(Control.PRESET_FULL_RECT)` to make an inner
`MarginContainer` fill the card — this silently broke every card's width
(rendered ~90px instead of 420px, with sibling cards drawing over the
truncated text). Root cause: `set_anchors_preset()`'s default
`keep_offsets` behavior preserves the control's *current* pixel rect by
computing fixed offsets against whatever size the parent happened to report
at that exact moment in `_ready()` — which, for a node whose layout is still
settling, is not its final size. The fix is to set anchors (0,0,1,1) **and**
offsets (0,0,0,0) explicitly, which always tracks the parent's current size
with no baked-in pixel component:
```gdscript
margin.anchor_left = 0.0; margin.anchor_top = 0.0
margin.anchor_right = 1.0; margin.anchor_bottom = 1.0
margin.offset_left = 0.0; margin.offset_top = 0.0
margin.offset_right = 0.0; margin.offset_bottom = 0.0
```
This was only caught by screenshotting the running app, not by any
headless test — container-size bugs like this don't throw errors, they just
silently render wrong. Worth a visual pass after any layout change that
builds children in code.

### Gotcha: `BoardView`'s own controls overlapping the board

The original `BoardView.tscn` had its own "Flip Board" / "Coordinates"
`HBoxContainer` positioned at a fixed top-right offset *inside* `BoardView`'s
own rect. The board itself is drawn centered within that same rect
(`_recompute_layout()`), so on every screen the Flip/Coordinates buttons sat
directly on top of the board's back-rank pieces. Since `BoardView` is shared
by all four screens, this bug repeated identically everywhere. Fixed by
removing these controls from `BoardView` entirely — each screen now builds
its own Flip Board / Coordinates controls in its own top bar (alongside Back
and any mode pickers) and wires them to `board.flip_board()` /
`board.set_coordinate_mode()`. `BoardView.populate_coordinate_toggle()` is a
static helper so each screen doesn't re-type the three dropdown items.

### Gotcha: `OptionButton` sizes to its widest possible item, not `custom_minimum_size`

`EndgameTrainerScreen`'s scenario picker and `OpeningTrainerScreen`'s opening
picker both had a `RestartButton`/Flip-Coordinates group visually overlapping
them. Cause: `OptionButton.get_minimum_size()` accounts for the *widest item
ever added* (so selecting a different item never requires a resize) — it
ignores `custom_minimum_size` as anything but a floor, and **`clip_text =
true` does not change this** (that only affects single-string `Button`
rendering, not `OptionButton`'s item-width bookkeeping). A long scenario name
like "Philidor Position (Third-Rank Defense)" silently made the control (and
therefore its parent `HBoxContainer`, which itself auto-sizes to content and
ignores any `offset_right` you type in the `.tscn`) far wider than planned.
Chasing exact pixel budgets against dataset text is fragile — the robust fix
was to put the picker/mode/restart controls on their own header row,
separate from Flip Board/Coordinates, so the two groups can never compete
for horizontal space regardless of how long future scenario/opening names
get.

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
- `assets/data/puzzles.json`'s 6 forced-mate puzzles were *discovered*, not
  authored: a brute-force script (randomized king placement + a couple of
  attacking pieces) fed thousands of candidate FENs to Stockfish at depth 20,
  keeping only positions it confirmed as a clean mate-in-2/3 with a stable
  PV at depth 24. The winning UCI move lists were then replayed through our
  own `ChessBoardState`/`SanNotation` (`tools/convert_puzzles.gd`) to get
  the SAN stored in the JSON — so the puzzle solutions are verified against
  *our* rules engine, not just copied from Stockfish's own notation. Don't
  hand-author puzzle solutions by eyeballing a position; past mistakes in
  this project (see the git history around mate-in-2 test fixtures) came
  from trusting chess intuition over engine verification.

## Screenshots

`docs/screenshots/*.png` are used by `README.md`. They're captured by
swapping `run/main_scene` in `project.godot` to the target scene, launching
the app, finding its window via `osascript`/System Events, and
`screencapture -R<x>,<y>,1280,832` (the window's logical point size — see
the hidpi note above) against that exact region, then restoring
`run/main_scene` to `MainMenu.tscn` afterward. Re-run this after any visual
change worth re-documenting; stale screenshots are worse than none.

## Not yet implemented

- Post-game batch analyzer / mistake-to-puzzle SRS queue (Phase 4 of the PRD).
- LLM coach bridge — `CoachOrchestrator.gd`, rating-calibrated prompts,
  structured JSON arrow/highlight output, offline fallback (Phase 5).
- The curriculum modules are logic-layer + screen complete, but
  `PgnExporter.gd` (mentioned in the PRD's directory layout) hasn't been
  needed yet since nothing exports PGN at this stage.
