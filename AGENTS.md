# AGENTS.md — Project Decisions & Working Guidelines

This file captures the architectural, UX, and workflow decisions for **AI Chess Coach** (Godot 4.8 + Stockfish) so future sessions stay consistent.

## 1. Project Layout & Architecture

- **Engine / Core (`src/core/`)**: Pure GDScript chess state, move validation, and SAN notation (`ChessBoardState`, `MoveValidator`, `SanNotation`). UI-agnostic so all logic can be tested headlessly.
- **UCI Engine (`src/engine/`)**: `StockfishLocator` (finds `stockfish` on PATH / Homebrew / `bin/`) and `UciWorker` (async Stockfish process wrapper).
- **Curriculum & Persistence (`src/curriculum/`)**:
  - `BoardVisionDrill` + `BoardVisionMetricsStore` (`user://board_vision_history.json`) + `BoardVisionMasteryStore` (`user://board_vision_mastery.json`)
  - `PuzzleTrainer` + `PuzzleMetricsStore` (`user://puzzle_history.json`) + `PuzzleSrsStore` (`user://puzzle_srs.json`)
  - `OpeningTrainer` (`assets/data/openings.json`)
  - `EndgameTrainer` (`assets/data/endgames.json`)
- **UI (`src/ui/`)**: `MainMenu`, `AnalysisBoard`, `BoardVisionScreen`, `OpeningTrainerScreen`, `EndgameTrainerScreen`, `PuzzleTrainerScreen`, plus reusable components (`BoardView`, `EvalBar`, `ModeCard`, `BoardVisionHistoryChart`, `BoardVisionHeatmap`, `Palette`, `ScreenChrome`).

## 2. UI & Design System Rules

- **Palette single source of truth**: Always pull colors from `src/ui/Palette.gd` (warm forest-charcoal & ivory matched to the board). Do not hardcode hex colors in screens.
- **Unified Board Screen Layout (`1280×800`)**:
  - **Slim 56px Top Bar**: `< Menu` button (`BackButton`) + Screen Title on the left; `Flip Board` + `Coordinates` toggle on the right. Never stack a second row of floating buttons above the board.
  - **Two-Column Workspace**: Large chessboard on the left (`offset_left = 24`, `offset_right = -420`, `offset_top = 74`, `offset_bottom = -20`; `AnalysisBoard` places `EvalBar` at `x = 24..56` and `BoardView` at `x = 72..860`), paired with a **380px right-hand sidebar card** (`Palette.SURFACE_CARD`) containing mode controls, prompts, notes, live stats, and action buttons.
  - Use `ScreenChrome` (`src/ui/ScreenChrome.gd`) for consistent top bar styling, sidebar cards, inset cards, section labels, primary buttons, and 2×2 stat tiles.
- **Sidebar `OptionButton` safety**: Always set `clip_text = true` and `fit_to_longest_item = false` on `OptionButton`s inside the sidebar so long item names never expand the sidebar over the board.
- **Navigation test contract**: Keep `BackButton` as a direct child of every screen's root `Control` (`current_scene.get_node("BackButton")` is asserted by `tests/test_navigation.gd`).
- **Button Icons**: Crisp `16×16` monochrome white stroke SVGs live in `assets/icons/*.svg` and are applied + Palette-tinted via `ScreenChrome.set_button_icon()` / `ScreenChrome.style_board_controls()`.

## 3. Feature & UX Decisions

### Board Vision Drills (`BoardVisionScreen`)
- **Coordinates & Perspective**: Defaults to `Coordinates: Off` (user can switch `On` / `Off` / `Hover`). Uses `board.set_show_side_bars(true)` (top/bottom White ivory & Black charcoal edge bars) + `WHITE'S VIEW` / `BLACK'S VIEW` pill so board orientation is unmistakable without coordinates.
- **3-Phase Workflow & Adaptive SRS**:
  1. **Setup Card** (centered over the board column): 1-click segmented pills for **Drill Mode** (`Coordinate Flash`, `Color / Rank Flash`), **Practice Focus** (`Adaptive Focus (SRS)` vs `Random`), and **Time Limit** (`30s`, `60s`, `90s`, `120s`, `No Limit`) + explicit **`Start Drill`** (`Space` / `Enter`). Board clicks never start the clock during setup.
  2. **Active Drill**: Live countdown/elapsed timer, prominent target prompt card, 2×2 live stats (`Score`, `Accuracy`, `Avg Reaction`, `Best` separated by focus mode), within-session micro-SRS retrying missed squares 3–5 prompts later, and `End Session` / `Settings` / `Performance History`.
  3. **End-of-Session Summary & History**: KPI cards, `NEW PERSONAL BEST` badge, custom-drawn `BoardVisionHistoryChart` (Pace `/min` + Accuracy `%`) paired with an **8×8 `BoardVisionHeatmap`** (tracked independently for White's and Black's views in `user://board_vision_mastery.json`), and recent sessions list persisted to `user://board_vision_history.json`.

### Chess Puzzles (`PuzzleTrainerScreen`)
- **Puzzle Dataset (`assets/data/puzzles.json`)**: 48 Stockfish-verified forced-mate puzzles across **Mate in 1–3**, including both **White-to-move** and **Black-to-move** positions. Keep `puzzles[0]` (`mate2-queen-bishop-1`) at index 0 for `tests/test_curriculum.gd`.
- **Spaced Repetition (`PuzzleSrsStore`) & Random Sampling**: Setup Card offers **Review Order** pills (`Smart Review (SRS)` vs `Random Mix`). `Smart Review (SRS)` serves due reviews first (Leitner boxes `0/1/3/7/14/30d`, graded automatically from clean solves, mistake solves, and misses in `user://puzzle_srs.json`), then shuffles unseen puzzles; `Random Mix` calls `trainer.sample_random_queue(mate_in_filter)`. Both auto-flip the board to match the puzzle's side to move and track Personal Bests separately.
- **3-Phase Workflow**: Mirrors Board Vision (`Setup Card` with Difficulty `All Mates` / `Mate in 1` / `Mate in 2` / `Mate in 3` + Time Limit `60s` / `3 min` / `5 min` / `10 min` / `No Limit` → `Active Session` → `Summary & Performance Over Time` persisted to `user://puzzle_history.json`).
- **Animated Solution Review (Both Mid-Session & End-of-Session)**:
  - Mid-session **`Show Solution`**: marks puzzle missed (resets streak), animates the full forced-mate line ply-by-ply using `BoardView.animate_piece_move()` with green (player) / blue (opponent) arrows, highlights the active SAN move, and exposes **`Replay`** + **`Next Puzzle`**.
  - End-of-session **`Missed / Skipped Solutions`**: lists skipped, revealed, and timed-out puzzles with **`View Board`** to replay the animated solution and **`Back to Summary`** to return.

### Analysis, Openings & Endgames
- **Analysis Board**: Live Stockfish MultiPV 3 arrows + `EvalBar` + right sidebar showing numeric eval, depth, top 3 candidate lines, and `Reset Position`.
- **Opening Trainer**: Opening selector, Guided/Test mode toggle, Coach Notes card, `Play Next Move`, and `Restart Line` in the right sidebar.
- **Endgame Trainer**: Scenario selector, Objective & Key Principles card, live Stockfish Engine Verification card, and `Restart Scenario` in the right sidebar.

## 4. Development, Testing & Screenshot Checklist

1. **After adding any new `class_name` script or `.svg` icon**, refresh Godot's cache before running headless tests:
   ```sh
   /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import
   ```
2. **Run headless test suites** after changes:
   ```sh
   /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_chess_rules.gd
   /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_curriculum.gd
   /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/smoke_all_screens.gd
   /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_navigation.gd
   ```
3. **Updating `README.md` screenshots**:
   - Capture all 6 scenes (`main_menu.png`, `analysis_board.png`, `board_vision.png`, `opening_trainer.png`, `endgame_trainer.png`, `puzzle_trainer.png`) at `1280×800` via a Godot `SceneTree` script calling `root.get_viewport().get_texture().get_image().save_png(...)` (run without `--headless` so Metal renders the viewport).
   - Visually inspect every captured screenshot to catch layout overflow or text overlap (like `OptionButton` width expansion) before finishing.
