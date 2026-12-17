# Vishy

A local-first desktop chess coach built with Godot and Stockfish. Analyze
positions live, drill your board vision, learn openings, and practice
endgames — all with a real chess engine checking your work.

![Main menu](docs/screenshots/main_menu.png)

## What you can do

<table>
<tr>
<td width="50%">

**Live Analysis Board**
Play out any position and see Stockfish's evaluation and top candidate moves
update in real time.

![Live Analysis Board](docs/screenshots/analysis_board.png)

</td>
<td width="50%">

**Board Vision Drills**
Sharpen how fast you can find squares and read colors/ranks in timed (30–120s)
or unlimited sessions, with **Adaptive Focus (SRS)** targeting your slowest or
missed squares, an **8×8 weakness heatmap**, and performance-over-time tracking.

![Board Vision Drills](docs/screenshots/board_vision.png)

</td>
</tr>
<tr>
<td width="50%">

**Opening Trainer**
Explore **26 openings** across White and Black repertoires (Open, Semi-Open,
Closed, Indian, and Flank systems) with **Random** selection by default. Step
through book lines with explanations (Guided Mode), test your memory with hints
(Test Mode), and advance seamlessly to the next opening with one click.

![Opening Trainer](docs/screenshots/opening_trainer.png)

</td>
<td width="50%">

**Endgame Trainer**
Master **22 essential endgames** (King & Pawn opposition, Lucena, Philidor,
Vancura, basic mates, minor-piece fortresses, queen endings, and pawn
breakthroughs) with **Random** selection by default, guided move-by-move
walkthroughs, and live Stockfish verification on every move you play.

![Endgame Trainer](docs/screenshots/endgame_trainer.png)

</td>
</tr>
<tr>
<td colspan="2">

**Chess Puzzles**
Solve forced-mate puzzles (mate in 1–3) in timed or unlimited sessions with
**Smart Review (SRS)** spaced repetition (automatically scheduling missed
puzzles for review and expanding intervals on clean solves) or **Random Mix** —
complete with animated step-by-step solution playback, missed-puzzle review, and
performance tracking.

![Chess Puzzles](docs/screenshots/puzzle_trainer.png)

</td>
</tr>
<tr>
<td width="50%">

**Smart Review (SRS) Setup**
Choose **Smart Review (SRS)** to prioritize due reviews before new puzzles, or
**Random Mix** for untargeted runs, with live due/mastered counts and separate
Personal Bests.

![Smart Review SRS Setup](docs/screenshots/puzzle_srs_setup.png)

</td>
<td width="50%">

**Performance Over Time & 8×8 Heatmap**
Track your pace and accuracy across sessions alongside a perspective-aware
**8×8 weakness heatmap** highlighting your fastest and slowest squares.

![Performance Over Time and Weakness Heatmap](docs/screenshots/board_vision_heatmap.png)

</td>
</tr>
</table>

## Requirements

- [Godot 4.8](https://godotengine.org/download) (Standard edition — available for macOS, Windows, and Linux).
- [Stockfish](https://stockfishchess.org/download/) installed on your system `PATH` (or placed in `bin/`):
  - **macOS:** `brew install stockfish`
  - **Linux (Debian/Ubuntu):** `sudo apt install stockfish` (or via your distro's package manager)
  - **Windows:** Download from [stockfishchess.org](https://stockfishchess.org/download/) and add the executable's folder to your `PATH` (or place it in `bin/`).

*(Note: Board Vision Drills, Opening Trainer, and Chess Puzzles work fully offline even without Stockfish; Stockfish is used for the Live Analysis Board and Endgame Trainer verification.)*

## Importing & Running in Godot

1. Clone this repository:
   ```sh
   git clone https://github.com/sidharthshah/vishy.git
   cd vishy
   ```
2. Launch the **Godot Project Manager** and click **Import**.
3. Browse to the cloned folder, select `project.godot`, and click **Import & Edit**.
4. Let Godot finish its initial asset import (fonts, SVG icons/pieces, and ambient audio).
5. Press **Play** (`F5`) in the Godot editor to start the app.

### Running from the terminal (optional)

If the `godot` executable is on your `PATH`, you can launch the project directly:

```sh
godot --path .
```

*(If `godot` is not on your `PATH`, replace `godot` with the full path to your Godot 4.8 binary — for example `/Applications/Godot.app/Contents/MacOS/Godot` on macOS or `Godot_v4.8-stable_win64.exe` on Windows.)*

It opens straight into the main menu — pick a mode to get started. Every screen has a **Menu** button in the top-left corner to return.

## Exporting to Different Operating Systems

### 1. Install Godot Export Templates (one-time setup)

1. In the Godot editor, go to **Editor → Manage Export Templates…**.
2. Under **Current Version (`4.8.stable`)**, click **Download and Install** to fetch the official export templates for all desktop platforms.
3. *(Manual / offline alternative)* Download the matching `Godot_v4.8-stable_export_templates.tpz` archive from the [Godot downloads page](https://godotengine.org/download) and click **Install from File…** in the same dialog.

### 2. Configure an Export Preset

1. Open **Project → Export…**.
2. Click **Add…** and select your target platform: **macOS**, **Windows Desktop**, or **Linux**.
3. Choose an **Export Path** (e.g., `build/Vishy.dmg`, `build/Vishy.exe`, or `build/Vishy.x86_64`).
4. Platform-specific tips:
   - **macOS:** Under **Binary Format → Architecture**, choose `arm64` (Apple Silicon), `x86_64` (Intel), or `universal`. (`Rendering → Textures → VRAM Compression → Import ETC2 ASTC` is already enabled in `project.godot` for Apple Silicon / Universal builds.)
   - **Windows:** Enable **Binary Format → Embed PCK** if you want a single standalone `.exe` instead of an `.exe` + `.pck` pair.
   - **Linux:** Choose `x86_64` or `arm64`. On the target machine, ensure the exported binary is executable (`chmod +x <binary>`).

### 3. Build the Export

- In the **Export** dialog, click **Export Project…** (uncheck **Export With Debug** for a smaller release build).
- Or export from the command line using a configured preset name:
  ```sh
  godot --headless --path . --export-release "<Preset Name>" "<output-path>"
  ```
- Remember that exported builds look for **Stockfish** on the target system's `PATH` (or bundled under `bin/`) for Live Analysis and Endgame verification.

## More

This project follows the spec in `PRD.md`. If you're contributing to or
digging into how it's built, see `DEVNOTE.md` for architecture notes, test
instructions, and technical details.
