# Product Requirements Document (PRD): AI Chess Coach

## 1. Executive Summary & System Architecture
Build a local-first desktop **AI Chess Coach** application using **Godot 4 (GDScript)** for the interactive frontend, **Stockfish (UCI subprocess)** for deterministic move evaluation, and a **Local/Cloud LLM Bridge (OpenAI-compatible REST API, e.g., Ollama)** for rating-calibrated pedagogical explanations.

### Core Architectural Principle (Neuro-Symbolic Guardrail)
* **Strict Grounding:** The LLM must **never** generate legal moves, validate board states, or evaluate centipawn advantage independently.
* **Deterministic Truth:** A native GDScript Chess Rules Engine validates all moves and generates FEN/PGN states before passing them to Stockfish. Stockfish computes `MultiPV` lines and centipawn/mate scores. The LLM receives a structured JSON payload containing the verified FEN, legal moves, centipawn delta, and Stockfish's Principal Variations (PV) to produce human explanations and Socratic hints.

---

## 2. Tech Stack & Project Constraints
* **Frontend & Game Engine:** Godot 4.3+ (GDScript, 2D Control/Node2D architecture).
* **Chess Engine:** Stockfish 17+ / 19 universal binary executed as a background child process via `OS.execute_with_pipe()` on a dedicated `Thread` (isolating GPLv3 licensing and preventing main-thread UI freezes).
* **Persistence:** SQLite (via `godot-sqlite` GDExtension or local JSON/SQLite store in `user://`) for user rating profile, mistake-to-puzzle SRS queue, and opening/endgame curriculum progress.
* **LLM Integration:** Godot `HTTPRequest` node communicating with an OpenAI-compatible `/v1/chat/completions` endpoint (configurable base URL, defaulting to `http://localhost:11434/v1` for local Ollama models, with graceful offline fallback to template-based engine annotations if no LLM server is reachable).

---

## 3. Recommended Directory Structure
Scaffold the repository cleanly using the following structure:

```text
res://
├── addons/                  # Optional SQLite plugin
├── assets/
│   ├── pieces/              # SVG/PNG piece sets (cburnett or merida style)
│   ├── audio/               # move.wav, capture.wav, check.wav, notify.wav
│   └── data/
│       ├── openings.json    # Curated ECO opening lines + strategic plans
│       └── endgames.json    # Curated endgame FENs + key principles
├── bin/                     # Platform Stockfish binary (excluded or documented in README)
├── src/
│   ├── core/
│   │   ├── ChessBoardState.gd   # Mailbox/Bitboard state, FEN/PGN parser, legal move generator
│   │   ├── MoveValidator.gd     # Pseudo-legal + king-safety filter, Zobrist repetition hash
│   │   └── PgnExporter.gd       # Annotated PGN serializer
│   ├── engine/
│   │   ├── UciWorker.gd         # Threaded OS.execute_with_pipe() Stockfish manager
│   │   └── GameAnalyzer.gd      # Batch post-game blunder/mistake/inaccuracy classifier
│   ├── ai_coach/
│   │   ├── CoachOrchestrator.gd # Builds grounded JSON prompts & parses structured LLM responses
│   │   └── PromptTemplates.gd   # Rating-calibrated system prompts (Beginner / Intermediate / Advanced)
│   ├── curriculum/
│   │   ├── BoardVisionDrill.gd  # Coordinate flash & threat-detection logic
│   │   ├── OpeningTrainer.gd    # Move-tree guided repertoire trainer
│   │   ├── EndgameTrainer.gd    # Tablebase/engine-verified endgame drills
│   │   └── SrsManager.gd        # Spaced repetition scheduler for missed tactics/lines
│   └── ui/
│       ├── MainMenu.tscn
│       ├── BoardView.tscn       # Interactive 8x8 board, drag-and-drop, arrow/square canvas
│       ├── CoachPanel.tscn      # Chat/explanation feed, Socratic hint button, Eval bar
│       └── PostGameReview.tscn  # Accuracy graph, key moments, mistake-to-puzzle trigger
└── tests/                   # Headless unit tests (Perft, FEN parsing, UCI communication)
```

---

## 4. Functional Requirements

### Module A: Core Chess Rules & Interactive Board (`BoardView.tscn`)
1. **Board Representation & Validation:**
   * Full FIDE rule compliance: castling rights, en passant, pawn promotion UI modal, 50-move rule, threefold repetition, stalemate, and insufficient material.
   * **Perft Verification:** Must pass standard `perft(1)` through `perft(4)` move-generation node counts from the starting position and KiwiPete FEN in automated tests.
2. **Perspective & Visual Overlays:**
   * One-click and automatic board orientation flipping (`White` at bottom vs. `Black` at bottom), dynamically updating rank/file labels (`1–8`, `a–h`).
   * Custom `_draw()` overlay layer supporting:
     * **Colored Arrows:** Green (best move / coach recommendation), Red (threat / blunder refutation), Blue (strategic plan).
     * **Square Highlights:** Last move origin/destination, check warning, and coach-referenced key squares (e.g., outposts, weak pawns).
   * Toggleable board coordinates (`Show Coordinates: On / Off / Hover`) to support blind board-reading practice.

### Module B: Stockfish UCI Engine Worker (`UciWorker.gd`)
1. **Asynchronous Pipe Management:**
   * Spawn Stockfish via `OS.execute_with_pipe()`. Read `stdout` continuously on a dedicated `Thread` using non-blocking/line-buffered reads and emit thread-safe signals (`evaluation_updated`, `best_move_ready`) via `call_deferred()`.
   * **Strict Input Safety:** Never pass an unvalidated FEN or illegal move to Stockfish (which causes Stockfish 19+ to terminate with a critical error). Validate every position in `ChessBoardState` first.
2. **Configurable Strength & MultiPV:**
   * Support `MultiPV 3` during analysis mode to retrieve top 3 candidate lines with centipawn (`cp`) and mate-in-$N$ (`mate`) scores.
   * Support adjustable sparring strength via `UCI_LimitStrength` (`true`) and `UCI_Elo` (`800` to `2600`).

### Module C: Curriculum Modules
1. **Module 1 — Reading Chess Board Positions (White & Black Perspectives):**
   * **Coordinate & Color Flash Drill:** Prompts user to click target squares (e.g., `"Find f6"`, `"Click a dark square on the 5th rank"`) with coordinates hidden, alternating randomly between White and Black perspectives. Tracks reaction time and accuracy heatmap across all 64 squares.
   * **Threat & Hanging-Piece Scanner:** Displays a middlegame FEN for 8 seconds (configurable), optionally dims pieces, and asks the user to click all undefended pieces, active pins, or legal checks for either side.
   * **FEN / Notation Translator:** Gives a position and asks the user to execute a sequence of SAN moves (e.g., `1. Nf3 d5 2. c4 e6`) without visual move hints to build notation fluency.
2. **Module 2 — Opening Trainer (`OpeningTrainer.gd`):**
   * Loads structured opening lines from `openings.json` (ECO code, Name, Perspective, PGN move tree, Key Ideas, Typical Pawn Breaks, Traps).
   * **Guided Mode:** Plays opponent moves automatically, highlights candidate repertoire moves, and triggers an LLM explanation detailing *why* each move is played (e.g., controlling `d5`, preparing kingside castling) rather than rote memorization.
   * **Test Mode:** User plays from memory; deviations trigger an immediate Socratic hint from the Coach before revealing the book move.
3. **Module 3 — Endgame Trainer (`EndgameTrainer.gd`):**
   * Loads categorized endgame scenarios from `endgames.json` (e.g., *King + Pawn vs. King / Opposition*, *Lucena & Philidor Rook Endgames*, *Basic Mates*, *Minor Piece Endgames*).
   * Uses Stockfish at high depth (`depth 20+`) to verify winning/drawing conversion against optimal defense.
   * Coach highlights critical endgame concepts (e.g., *"Cut off the enemy king along the file"*, *"Take the opposition"*).

### Module D: Gameplay, Post-Game Analysis & Mistake-to-Puzzle Loop
1. **Live Sparring with Optional Coach Nudges:**
   * Modes: **Unassisted Sparring** (standard game) and **Coached Sparring** (if a move drops evaluation by `>= 150 cp`, the coach pauses before committing the move and asks: *"Are you sure? Look closely at [opponent's threat/undefended piece]"*).
2. **Post-Game Batch Analysis (`GameAnalyzer.gd`):**
   * Upon game completion, runs Stockfish (`MultiPV 3`, ~300–500ms per ply) across the entire PGN.
   * Classifies every user move by Win% / Centipawn loss:
     * **Best / Excellent:** `<= 20 cp` loss
     * **Inaccuracy (`?!`):** `50–100 cp` loss
     * **Mistake (`?`):** `101–250 cp` loss
     * **Blunder (`??`):** `> 250 cp` loss (or missed forced mate)
3. **Actionable Post-Game Report & SRS Conversion:**
   * Generates a structured summary: Overall Accuracy %, Phase-by-Phase Breakdown (Opening / Middlegame / Endgame), Top 3 Critical Turning Points, and 2–3 recurring habit takeaways.
   * **Mistake-to-Puzzle Pipeline:** Automatically saves the FEN of every `Mistake` and `Blunder` into `SrsManager` so the user can immediately replay and solve their own missed positions.

### Module E: Grounded AI Coach Orchestrator (`CoachOrchestrator.gd`)
1. **Structured Input Payload to LLM:**
   Whenever the user asks a question or requests analysis of a move, send a deterministic JSON context block in the user prompt:
   ```json
   {
     "student_rating_band": "Intermediate (1200-1500)",
     "perspective": "White",
     "game_phase": "Middlegame",
     "fen": "r1bqk2r/pppp1ppp/2n2n2/2b1p3/2B1P3/2N2N2/PPPP1PPP/R1BQK2R w KQkq - 4 5",
     "last_move_san": "Nxe5",
     "eval_before_cp": 25,
     "eval_after_cp": -180,
     "classification": "Mistake",
     "best_move_san": "d3",
     "engine_pv_lines": [
       {"move": "d3", "eval_cp": 30, "pv": "d3 d6 O-O"},
       {"move": "O-O", "eval_cp": 20, "pv": "O-O d6 d3"}
     ],
     "refutation_pv": "Nxe5 d4 Bxd4 Qxd4"
   }
   ```
2. **Structured Output Schema from LLM:**
   Request JSON output from the LLM so the Godot UI can parse both text and visual board annotations:
   ```json
   {
     "coaching_message": "Capturing on e5 falls into the center fork trick. Black can play d5, attacking both your bishop on c4 and knight on e5.",
     "socratic_question": "If Black plays d5 next move, which two pieces are attacked at the same time?",
     "arrows": [
       {"from": "d7", "to": "d5", "color": "red"}
     ],
     "highlight_squares": ["c4", "e5"]
   }
   ```
3. **Offline / No-LLM Graceful Degradation:**
   If the LLM endpoint is unreachable or times out (`> 8s`), fall back seamlessly to deterministic rule-based explanations derived from Stockfish's `classification`, `best_move_san`, and `refutation_pv`, drawing the engine's PV arrows automatically.

---

## 5. Non-Functional Requirements & Acceptance Criteria
* **Zero Main-Thread Blocking:** UI frame rate must remain at 60 FPS while Stockfish analyzes at full CPU threads.
* **Clean Process Lifecycle:** Exiting the Godot application (`NOTIFICATION_WM_CLOSE_REQUEST`) must send `quit\n` to Stockfish's `stdin` and cleanly close the pipe and worker thread with zero zombie processes.
* **Verification Suite (Must Pass Before Completion):**
  1. `tests/test_chess_rules.gd`: Passes `perft(1..4)`, castling/en-passant edge cases, stalemate/checkmate detection, and FEN round-trip serialization.
  2. `tests/test_uci_worker.gd`: Spawns Stockfish, sends `uci`, verifies `uciok`, evaluates a known mate-in-2 FEN, and verifies exact best move output.
  3. `tests/test_coach_schema.gd`: Verifies JSON parsing of LLM responses (including malformed JSON fallback handling) and arrow coordinate validation (`a1`–`h8`).

---

## 6. Phased Implementation Plan for the Coding Agent
Execute and verify one phase at a time before moving to the next:
1. **Phase 1 (Core & Board UI):** Implement `ChessBoardState.gd`, `MoveValidator.gd`, `BoardView.tscn` (with White/Black flip and arrow canvas), and pass all `perft` unit tests.
2. **Phase 2 (Stockfish UCI Pipeline):** Implement `UciWorker.gd` using `OS.execute_with_pipe()` + `Thread`, connect live Evaluation Bar and `MultiPV` arrows, and verify clean shutdown.
3. **Phase 3 (Curriculum Drills):** Implement Board Vision drills (Coordinate Flash & Threat Scanner), Opening Trainer (`openings.json`), and Endgame Trainer (`endgames.json`).
4. **Phase 4 (Post-Game Analyzer & SRS):** Implement `GameAnalyzer.gd` and `SrsManager.gd` to classify moves and populate the Mistake-to-Puzzle review queue.
5. **Phase 5 (AI Coach LLM Bridge):** Implement `CoachOrchestrator.gd` with rating-calibrated system prompts, JSON arrow parsing, and offline fallback.