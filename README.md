# AI Chess Coach

A local-first desktop chess coach built with Godot and Stockfish. Analyze
positions live, drill your board vision, learn openings, and practice
endgames — all with a real chess engine checking your work.

## What you can do

- **Live Analysis Board** — play out any position and see Stockfish's
  evaluation and top candidate moves update in real time.
- **Board Vision Drills** — sharpen how fast you can find squares and read
  colors/ranks, with live accuracy and reaction-time stats.
- **Opening Trainer** — step through book lines with explanations (Guided
  Mode), or test your memory and get hints when you go off-script (Test
  Mode).
- **Endgame Trainer** — practice classic endgames (king-and-pawn opposition,
  Lucena, Philidor, basic mates, and more) with every move checked against
  the engine.

## Requirements

- [Godot 4.8](https://godotengine.org/download) (this guide assumes
  `/Applications/Godot.app` on macOS — adjust the path below if installed
  elsewhere).
- [Stockfish](https://stockfishchess.org/) on your system (macOS:
  `brew install stockfish`).

## Running it

Open `project.godot` in the Godot editor and press Play, or run it directly
from a terminal:

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path .
```

It opens straight into the main menu — pick a mode to get started. Every
screen has a "< Back to Menu" button to return and try something else.

## More

This project follows the spec in `PRD.md`. If you're contributing to or
digging into how it's built, see `DEVNOTE.md` for architecture notes, test
instructions, and technical details.
