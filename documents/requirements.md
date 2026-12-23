# Ultimate Tic-Tac-Toe - Project Requirements

This document acts as the definitive source of truth for **Ultimate Tic-Tac-Toe**'s gameplay rules, AI opponent tiers, UI dimensions, persistence schemas, 1930s visual theme, and platform constraints. Every contributor and autonomous agent MUST consult this specification when implementing features, refactoring code, or reviewing Pull Requests.

---

## 1. Project Identity & Heritage

- **REQ-1.1 - Title & Summary:** **Ultimate Tic-Tac-Toe** is an open-source 1930s-styled Godot `4.7.2-stable` mobile and web abstract strategy game played across nine interconnected Tic-Tac-Toe boards.
- **REQ-1.2 - Repository & OGS Alignment:** Hosted at `https://github.com/OpenGameStack-Games/UltimateTicTacToe` and aligned with sibling OpenGameStack (OGS) titles (`OpenGameStack-Games/Sudoku`, `OpenGameStack-Games/LetterLogic`, and `OpenGameStack-Games/FiveLetterDraw`) in 1930s rubber-hose visual aesthetic, 9x9 portrait grid architecture, modal overlays, persistence patterns, and CI/CD automation.
- **REQ-1.3 - Legacy Google Play Package ID Invariant:** Ultimate Tic-Tac-Toe ships as an in-place **v2.0** Godot remake and upgrade to the legacy Unity Android release *Ultimate Tic-Tac-Toe* (`com.AudrainEntertainment.UltimateTicTacToe`, which has 1K+ downloads on Google Play).
  - The Android `package/unique_name` in `game/export_presets.cfg` (and all Google Play deployment workflows) **MUST preserve the exact mixed-case string `com.AudrainEntertainment.UltimateTicTacToe`**.
  - Semantic versioning begins at `2.0.0` (`config/version="2.0.0"` in `game/project.godot` and `version/name="2.0.0"` in `game/export_presets.cfg`), with `version/code=200` configured as an initial placeholder to be verified against the highest published legacy Unity `versionCode` in Google Play Console before cutting the first production release.
  - Signing keys and Google Play service account credentials are never committed to Git and are injected exclusively via GitHub Actions Secrets.

---

## 2. Core Gameplay Mechanics (Classic Ultimate Tic-Tac-Toe)

### 2.1 Macro & Micro Grid Topology
- **REQ-2.1 - Nested `3x3` Board Hierarchy (`81` Cells):**
  - The board consists of one macro `3x3` Tic-Tac-Toe grid (`sub_board_index` `0..8`, mapped row-major as `(macro_row, macro_col)` for `0..2`) containing nine smaller micro `3x3` Tic-Tac-Toe sub-boards (`local_cell_index` `0..8`, mapped row-major as `(local_row, local_col)` for `0..2`), totaling `81` playable cells.
  - Cell occupancy states: `EMPTY` (`0`), `PLAYER_X` (`1`), and `PLAYER_O` (`2`).
  - Sub-board ownership states: `OPEN` (`0`), `WON_X` (`1`), `WON_O` (`2`), and `DRAW` (`3`).

### 2.2 Turn Order, Sub-Board Routing & Match Resolution
- **REQ-2.2 - Opening Turn:**
  - `X` always takes the first turn of every match and starts with a **Free Move**, allowing `X` to play in any cell of any of the nine sub-boards (`active_target_board = -1`).
- **REQ-2.3 - Sub-Board Routing Rule:**
  - Placing a mark in local cell `(local_row, local_col)` (index `0..8`) inside any sub-board routes the next player's turn to macro sub-board `(local_row, local_col)` (index `0..8`) on the big board.
  - When the routed macro sub-board is still `OPEN`, the next player is **forced** to play inside an empty cell of that specific sub-board (`active_target_board = local_cell_index`).
- **REQ-2.4 - Capturing & Closing Sub-Boards:**
  - Forming 3-in-a-row (horizontal, vertical, or diagonal across any of the 8 standard Tic-Tac-Toe winning lines) inside an `OPEN` micro sub-board immediately captures that macro square for that player (`WON_X` or `WON_O`) and permanently **closes** that sub-board to further moves.
  - If all 9 cells of an `OPEN` micro sub-board become occupied without either player forming 3-in-a-row, that sub-board transitions to `DRAW` and is permanently **closed** to further moves (counting for neither `X` nor `O` on the macro board).
- **REQ-2.5 - Free Move Rule:**
  - If a player's move routes the opponent to a macro sub-board that is already closed (`WON_X`, `WON_O`, or `DRAW`) - including when the move itself captures or draws the sub-board at its own target index - the next player receives a **Free Move** (`active_target_board = -1`) and may play in any `EMPTY` cell of any still-`OPEN` sub-board.
- **REQ-2.6 - Match Win & Match Draw Conditions:**
  - **Match Win (Strict Macro 3-in-a-Row Required):** Winning a match strictly requires capturing 3 macro sub-boards in a row (horizontal, vertical, or diagonal on the macro `3x3` grid). The first player to achieve a macro 3-in-a-row immediately wins the match (`MATCH_WON_X` or `MATCH_WON_O`), halting further play and recording the winning macro line (`Array[int]` of 3 sub-board indices) for visual highlighting.
  - **Match Draw (No Sub-Board Count Tie-Breaker):** Drawn sub-boards count for neither `X` nor `O`. If all 9 macro sub-boards become closed (`WON_X`, `WON_O`, or `DRAW`) without either player forming 3-in-a-row on the macro `3x3` grid, the match ends strictly in a **Draw** (`MATCH_DRAW`) regardless of individual sub-board counts (for example, `5` captured sub-boards to `4` with no macro 3-in-a-row is a Draw).
- **REQ-2.7 - Pure-Domain Board Model & Mode-Specific Undo Policy:**
  - Core rules, legal move generation, state cloning, and serialization reside in a pure-GDScript `RefCounted` domain model (`UltimateBoard` in `game/scripts/ultimate_board.gd`) decoupled from UI nodes and autoload globals so headless tests and AI search operate cleanly without SceneTree dependencies.
    - Exposes `enum MatchStatus` (`IN_PROGRESS`, `MATCH_WON_X`, `MATCH_WON_O`, `MATCH_DRAW`), `is_valid_move(sub_board: int, cell: int) -> bool`, `get_legal_moves() -> Array[Vector2i]`, `make_move(sub_board: int, cell: int) -> bool`, `clone() -> UltimateBoard`, `copy_from(other: UltimateBoard) -> void`, `to_dict() -> Dictionary`, and `from_dict(data: Dictionary) -> bool` (with strict `int()` coercion and non-mutating validation).
  - `UndoManager` (`game/scripts/undo_manager.gd`, `extends RefCounted`) stores deep pre-move snapshots (`{"mover_mark": int, "board": Dictionary}`) recorded via `record_snapshot(board: UltimateBoard) -> void` immediately before `board.make_move()`, configured via `configure(new_mode, new_ai_difficulty, new_human_mark)`, and exposing `can_undo(board: UltimateBoard = null) -> bool`, in-place `undo(board: UltimateBoard) -> bool` (restoring via `board.copy_from()`), `clear() -> void`, `get_history_size() -> int`, `to_dict()` / `from_dict()`, plus `export_history() -> Array` and `import_history(history_data: Array) -> bool` helpers for `SaveManager`'s `undo_history` array, governed by strict mode-specific rules:
    1. **Single Player vs. AI (`Easy`, `Medium`, `Hard`):** Undo is enabled and steps back cleanly to the human player's previous decision point (reverting both the AI's reply and the human's prior move when awaiting human input, or cancelling an in-flight AI turn delay and reverting the human's just-played move). If the AI played first (`human_mark == PLAYER_O`) and only the AI's opening move is on the board, Undo is disabled so the human cannot undo before making a decision.
    2. **Single Player vs. AI (`Expert`):** **No take-backs allowed.** Undo is strictly disabled throughout `Expert` matches (`can_undo` is always `false` and the gameplay `Undo` button remains disabled) so `Expert` wins, streaks, and fastest times reflect pure no-takeback play.
    3. **Pass & Play (`2-Player Local`):** **Take-back always enabled.** Whenever at least 1 move has been played in an active Pass & Play match, Undo is enabled and reverts the single most recent half-move (`1` move per press), restoring the previous player's turn, sub-board ownership state, last-move indicator, and active target sub-board.

---

## 3. Game Modes, AI Engine & Time Tracking

- **REQ-3.1 - Single Player vs. AI Mode:**
  - Offers four distinct difficulty tiers implemented in pure GDScript (`UltimateAI` in `game/scripts/ultimate_ai.gd`, `class_name UltimateAI`, `extends RefCounted` with zero UI, `SceneTree`, or autoload dependencies):
    1. **`Easy` (`"easy"`):** Casual, beginner-friendly play taking immediate local sub-board wins (`60%` probability) and immediate local blocks (`50%` probability) via `rng`, and otherwise choosing randomly among legal moves so newcomers can learn sub-board routing.
    2. **`Medium` (`"medium"`):** Balanced 1-ply tactical heuristic evaluating immediate macro wins, fatal immediate opponent macro-win reply avoidance, local sub-board captures, local/macro 2-in-a-row threat creation and blocking, positional weights, and basic routing safety (penalizing unnecessary Free Moves and opponent-threatened target boards) with randomized tie-breaking via `rng`.
    3. **`Hard` (`"hard"`):** Iterative-deepening negamax search with alpha-beta pruning (target depth `3` on wide Free Moves, `4` on forced boards, `5` when `<= 4` legal moves), center/corner/edge positional weights, macro/local 2-in-a-row threats, routing/Free-Move tempo scoring, and depth-adjusted terminal scoring (`WIN_SCORE - ply`), bounded by configurable `max_nodes_hard = 3200` and `max_time_ms_hard = 180`.
    4. **`Expert` (`"expert"`):** Deeper iterative-deepening negamax search with alpha-beta pruning (target depth `4` on wide Free Moves, `6` on forced boards, `7` when `<= 4` legal moves), pre-expansion move ordering (PV promotion, immediate macro wins/blocks, local captures/blocks, 2-slot killer move table per ply, routing safety), macro and local fork detection, dead/blocked macro line awareness, and heavy Free-Move and closed-board routing trap penalties, bounded by configurable `max_nodes_expert = 3800` and `max_time_ms_expert = 240`.
  - **Core Entrypoint & Non-Mutating Search:** Exposes `choose_move(board: UltimateBoard, ai_mark: int, difficulty: String, rng: RandomNumberGenerator = null) -> Dictionary`:
    - Returns `{"sub_board": -1, "cell": -1}` when `board` is `null`, the match is over, `ai_mark` is invalid, or no legal moves exist.
    - Normalizes `difficulty` case-insensitively and falls back to `"medium"` with `push_warning()` for unknown values; emits `push_warning()` if `board.current_player != ai_mark` while still selecting a legal move for `ai_mark`.
    - Copies board state into internal flat `PackedInt32Array` buffers and uses reversible make/unmake transitions so caller `UltimateBoard` instances are never mutated, and replays deterministically when passed a seeded `RandomNumberGenerator`.
  - **Player Side Selection:** Before starting a Single Player match, the player can choose to play as **`X` (First)**, **`O` (Second)**, or **`Random`** (resolved deterministically to `X` or `O` at match start and persisted in the save state).
  - **Off-Jank AI Turn Pace & Safe Partial Fallback:** Periodic node-counter and `Time.get_ticks_msec()` checks (every 64 nodes) enforce tier budgets and preserve the best move from the last completed depth (or root heuristic ordering if aborted at depth 1), paired in gameplay with a brief natural turn delay (`~0.35s` to `0.50s` minimum pace) so players can clearly track the AI's move and resulting sub-board routing without UI freezes.
- **REQ-3.2 - Pass & Play (2-Player Local Mode):**
  - Supports two local human players sharing one device.
  - Displays an unmistakable turn and routing status banner (`"X'S TURN"` / `"O'S TURN"` paired with `"FREE MOVE - PLAY ANY OPEN BOARD"` or `"PLAY IN [TARGET] BOARD"`).
- **REQ-3.3 - Focus-Aware Match Timer & Screen Wake Lock (`TimeManagerAutoLoad` in `game/autoloads/time_manager.gd`):**
  - Registered as `TimeManager` under `[autoload]` in `game/project.godot` (`process_mode = Node.PROCESS_MODE_ALWAYS`, `class_name TimeManagerAutoLoad` for collision-free headless testing).
  - Accumulates active whole elapsed seconds (`int`) using a fractional `float` accumulator only while running, focused, and not manually paused; exposes `start(initial_seconds: int = 0) -> void` (clamped `>= 0`), `pause() -> void`, `resume() -> void`, `stop() -> void` (halts counting while preserving elapsed seconds), `reset() -> void` (clears elapsed seconds back to `0`), `get_elapsed_seconds() -> int`, `get_formatted_time() -> String`, `is_running() -> bool`, `is_manually_paused() -> bool`, `is_focused() -> bool`, and `static func format_time(total_seconds: int) -> String` (`"MM:SS"` below `3600s` clamping negatives to `"00:00"`, `"HH:MM:SS"` at `3600s+`).
  - Emits `signal time_updated(seconds: int, formatted_str: String)` on `start()`, on each whole-second tick during active play, and on `reset()`.
  - Automatically pauses counting on application/window focus loss (`NOTIFICATION_APPLICATION_FOCUS_OUT`, `NOTIFICATION_WM_WINDOW_FOCUS_OUT`, `NOTIFICATION_APPLICATION_PAUSED`) without altering the manual pause flag, and resumes on focus return (`NOTIFICATION_APPLICATION_FOCUS_IN`, `NOTIFICATION_WM_WINDOW_FOCUS_IN`, `NOTIFICATION_APPLICATION_RESUMED`) only when started and not manually paused by a modal (`PauseOverlay`, `StatisticsScreen`, or `VictoryOverlay`).
  - Manages `DisplayServer.screen_set_keep_on(true/false)` dynamically (guarded with `if DisplayServer.get_name() != "headless":`) so the mobile screen stays awake strictly during active focused unpaused gameplay and releases wake lock on manual pause, focus loss, `stop()`, `reset()`, and `NOTIFICATION_EXIT_TREE`.

---

## 4. Visuals, 1930s Rubber-Hose Aesthetic & UI Layout

### 4.1 Theme Palette & Typography
- **REQ-4.1 - 1930s Monochrome Palette & Functional Gameplay Accents (`theme_1930s.tres` & `theme_constants.gd`):**
  - Assigned via `gui/theme/custom="res://resources/theme_1930s.tres"` alongside `gui/theme/custom_font="res://resources/default_font.tres"`, backed by strictly typed constants and font constructors in `ThemeConstants` (`game/scripts/theme_constants.gd`, `extends RefCounted`):
    - **Primary Background (`COLOR_BG_DARK = Color("#121212")`):** OLED-friendly dark charcoal background matching boot splash and clear color.
    - **Panel & Button Surfaces:** Deep ink panel background (`COLOR_PANEL_BG = Color("#0e0e10")`), normal interactive button surface (`COLOR_BUTTON_NORMAL = Color("#1c1c1e")`), hover/focus button surface (`COLOR_BUTTON_HOVER = Color("#2c2c30")`), and pressed/disabled button surface (`COLOR_BUTTON_PRESSED = Color("#141416")`).
    - **Foreground, Typography & Geometry:** Crisp white borders and primary foreground ink (`COLOR_FOREGROUND = Color("#ffffff")`), muted/disabled text ink (`COLOR_TEXT_MUTED = Color("#b3b3b3")`), and shared border/corner constants matching `theme_1930s.tres` (`BORDER_WIDTH_BUTTON = 2`, `CORNER_RADIUS_BUTTON = 8`, `BORDER_WIDTH_PANEL = 3`, `CORNER_RADIUS_PANEL = 12`, `SEPARATOR_THICKNESS = 2`).
    - **Strictly Functional Gameplay Highlights:** Chromatic accent colors are prohibited in general menu chrome and reserved strictly for high-clarity board cues on mobile portrait screens:
      - **Active Target Sub-Board Highlight (`COLOR_ACTIVE_BOARD_HIGHLIGHT = Color("#f57c00")`):** Warm vintage orange frame illumination around the forced target sub-board (or all still-open sub-boards during a Free Move), paired with dimmed inactive/closed sub-board surfaces (`COLOR_INACTIVE_SUBBOARD = Color("#161618")` and `COLOR_INACTIVE_SUBBOARD_TINT = Color("#555558")`) so legal moves are obvious at a glance.
      - **Last-Move Indicator (`COLOR_LAST_MOVE_HIGHLIGHT = Color("#d4a017")`):** Warm vintage gold highlight tint/ring on the most recently played micro cell so players immediately see where the opponent (especially AI) just played and why play routed to the active sub-board.
      - **Macro Win Line / Victory Accent (`COLOR_WIN_LINE_HIGHLIGHT = Color("#f57c00")`):** High-contrast highlight across the winning 3 macro sub-boards on match completion.
    - **Bundled Font Helper API:** Exposes `create_font_variation(embolden: float = 0.0) -> FontVariation`, `create_normal_font() -> FontVariation`, and `create_bold_font() -> FontVariation` (`FAUX_BOLD_EMBOLDEN = 0.45`), binding `res://assets/fonts/DejaVuSans.ttf` as `base_font` and `[res://assets/fonts/NotoSansSymbols-Regular.ttf, res://assets/fonts/DejaVuSans.ttf]` in `fallbacks` (never `SystemFont`).
- **REQ-4.2 - Bundled Font Stack & Web/HTML5 Symbol Fallbacks:**
  - Browser WASM exports cannot access host OS fonts. Both `res://resources/default_font.tres` and `res://resources/theme_1930s.tres` bind `base_font = res://assets/fonts/DejaVuSans.ttf` with `res://assets/fonts/NotoSansSymbols-Regular.ttf` and `res://assets/fonts/DejaVuSans.ttf` in their `FontVariation` `fallbacks` array (never `SystemFont`).
  - Every Unicode symbol rendered in UI controls (`<`, `|`, `☰`, `✕`, `▸`, `▾`, `★`, `↺`, `↻`, `⌫`, `▶`, `→`, `•`) must be verified via `font.has_char(ord(ch))` in unit tests.

### 4.2 9x9 Portrait Board UX & Sub-Board Stamps
- **REQ-4.3 - Responsive Portrait `9x9` Grid Hierarchy & BoardUI API (`BoardUI`, `SubBoardUI`, `CellUI`):**
  - Modeled on `OpenGameStack-Games/Sudoku`'s portrait `AspectRatioContainer` (`1:1` ratio, `STRETCH_FIT`) inside a `720x1280` logical viewport wrapped in `SafeAreaLayout`:
    - **`BoardUI` (`game/scenes/board.tscn`, `game/scripts/board_ui.gd`, `class_name BoardUI`, `extends AspectRatioContainer`):** Encloses an `OuterFrame` `PanelContainer` (`4px` crisp `#ffffff` border/content margin) around a `3x3` `MacroGrid` (`GridContainer`, `h_separation = 6`, `v_separation = 6`) hosting 9 `SubBoardUI` nodes (`sub_board_index` `0..8`).
    - **`SubBoardUI` (`game/scenes/sub_board.tscn`, `game/scripts/sub_board_ui.gd`, `class_name SubBoardUI`, `extends PanelContainer`):** Uses a constant `4px` frame border and content margin across all highlight states for zero layout jitter (`#f57c00` for active target or macro win line, `#161618` for inactive/closed), wrapping a `3x3` `MicroGrid` (`GridContainer`, `h_separation = 2`, `v_separation = 2`) with 9 `CellUI` buttons (`local_cell_index` `0..8`).
    - **`CellUI` (`game/scenes/cell.tscn`, `game/scripts/cell_ui.gd`, `class_name CellUI`, `extends Button`):** Configured with `custom_minimum_size = Vector2(24, 24)` and `SIZE_EXPAND_FILL`, expanding cleanly to thumb-friendly tap targets (`72px` at `707x707`, `74px` at `720x720`, and `68px` inside a `672px` safe-area width) while always keeping all 9 `SubBoardUI` and 81 `CellUI` slots `visible = true` to preserve rigid `3x3` grid coordinates. Renders `X`/`O` marks via `ThemeConstants.create_bold_font()` with pre-allocated `StyleBoxFlat` instances and suppresses hover/press feedback on unplayable cells.
    - **Public `BoardUI` API:** Exposes `signal cell_pressed(sub_board_index: int, cell_index: int)` (emitted strictly when `is_interactive()` is `true`, a board is bound, and `board.is_valid_move(sub_board_index, cell_index)` returns `true`), `bind_board(board: UltimateBoard) -> void`, `refresh_from_board() -> void`, `set_interactive(enabled: bool) -> void`, `is_interactive() -> bool`, `get_sub_board_ui(sub_board_index: int) -> SubBoardUI`, `get_cell_ui(sub_board_index, cell_index) -> CellUI`, `get_bound_board() -> UltimateBoard`, `get_outer_frame() -> PanelContainer`, `get_macro_grid() -> GridContainer`, and pure static `calculate_board_layout(container_size: Vector2) -> Dictionary`.
- **REQ-4.4 - Captured & Drawn Sub-Board Stamp Overlays & Last-Move Visibility:**
  - **Won Sub-Board Stamp (`WON_X` / `WON_O`):** Rendered via `StampOverlay._draw()` using custom vector 1930s rubber-hose geometry (rounded endcaps, drop shadow, `#0e0e10` ink outline, `#ffffff` inner fill, and an optional `#f57c00` halo when part of `winning_macro_line`) centered across the sub-board.
  - **Drawn Sub-Board State (`DRAW`):** Displays a centered double-bordered `#161618` / `#b3b3b3` `"DRAW"` ribbon badge with `StampLabel` styled via `ThemeConstants.create_bold_font()`, clearly distinguishing drawn sub-boards from open or captured sub-boards.
  - **Faint Micro Cell Inspection & Non-Blocking Overlays:** Closed sub-boards (`WON_X`, `WON_O`, `DRAW`) dim `MicroGrid.modulate.a` to `0.28` (`1.0` when `OPEN`) while keeping `StampOverlay` and `StampLabel` at `mouse_filter = MOUSE_FILTER_IGNORE` so players can inspect how each sub-board was won during gameplay and **Admire Board** mode. The `last_move` cell retains its `#d4a017` `4px` border and `#2e2305` warm dark amber fill even inside dimmed or closed sub-boards, clearing when `last_move` is unset.

### 4.3 Mascot, Screens & Modal Overlays
- **REQ-4.5 - 1930s Mascot, Adaptive Icons & Studio Attribution Badge:**
  - Custom 1930s rubber-hose monochrome Ultimate Tic-Tac-Toe emblem depicting two gloved hands placing `X` and `O` pieces onto a 3x3-of-3x3 board (`R == G == B` across all non-transparent pixels, zero chromatic pixels), used across boot splash (`#121212` background + `res://assets/icons/icon.png`), launcher icons, Main Menu centerpiece, Pause Overlay, and Victory/Draw Overlay:
    - `game/assets/icons/icon.png`: `512x512` RGBA PNG with transparent outer corners.
    - `game/assets/icons/icon_foreground.png`: `432x432` RGBA PNG with transparent background and all non-transparent artwork strictly contained inside Android's inner 66% circular safe mask zone (`284x284` diameter, radial distance `r <= 142.0` px from center `(216, 216)`).
    - `game/assets/icons/icon_background.png`: `432x432` solid `#121212` PNG.
  - Official circular monochrome studio badge `game/assets/icons/AudrainEntertainment.png` stored directly in Git alongside the launcher icons.
- **REQ-4.6 - Main Menu Screen & Play-As Popup (`res://scenes/main_menu.tscn`):**
  - Root entry scene (`res://scenes/main.tscn` -> `res://scenes/main_menu.tscn`) featuring the 1930s mascot centerpiece, game title, five direct primary mode buttons matching `Sudoku`'s streamlined layout, an `HSeparator`, and three secondary utility buttons:
    1. **Primary Mode Buttons:** **`Easy`**, **`Medium`**, **`Hard`**, **`Expert`**, and **`Pass & Play`**.
    2. **Dynamic Per-Slot Resume Labels:** On `_ready()`, visibility changes, and `NOTIFICATION_APPLICATION_FOCUS_IN`, each primary button queries `SaveManager.has_save(slot_key)` (`"easy"`, `"medium"`, `"hard"`, `"expert"`, `"pass_and_play"`). When an active in-progress save exists for a slot, that button's label dynamically updates to **`"Resume Easy"`**, **`"Resume Medium"`**, **`"Resume Hard"`**, **`"Resume Expert"`**, or **`"Resume Pass & Play"`**, and tapping it immediately restores the saved match and transitions to `GameplayScreen`.
    3. **Compact `"Play As"` Popup (`PlayAsModal`):** Tapping **`Easy`**, **`Medium`**, **`Hard`**, or **`Expert`** when no active save exists for that tier opens a compact 1930s **`"PLAY AS"`** popup card over the Main Menu offering **`X (First)`**, **`O (Second)`**, and **`Random`** (plus a **`Cancel`** / **`✕`** button and `Escape` / Android Back dismissal). Selecting a side starts the new AI match in `GameManager` and transitions to `GameplayScreen`.
    4. **Direct Pass & Play Launch:** Tapping **`Pass & Play`** when no save exists starts a fresh 2-player local match (`X` moves first with a Free Move) and transitions directly to `GameplayScreen` without opening the `"Play As"` popup.
    5. **Secondary Buttons (below `HSeparator`):** **`Statistics`**, **`How to Play`**, and **`Credits`**.
- **REQ-4.7 - Gameplay Screen & Session Overlays (`res://scenes/gameplay_screen.tscn`):**
  - **Header Row:** `<` Back button (flushes auto-save, pauses `TimeManager`, returns to Main Menu), mode/difficulty label, active match timer (`MM:SS`), Pause button (`||`), and session menu (`Reset Match` / `New Match`).
  - **Turn & Routing Banner:** Displays active mark (`X` or `O`), player identity (`Your Turn`, `AI Thinking...`, or `Player X` / `Player O`), and target board status (`Free Move` vs. forced sub-board).
  - **Action Controls:** `Undo` button dynamically synchronized with `GameManager.can_undo()`: enabled in `Easy`, `Medium`, and `Hard` vs. AI (stepping back to the human's prior decision) and always enabled in `Pass & Play` when at least 1 move is on the board (reverting the single most recent move), while strictly disabled on `Expert` vs. AI (no take-backs).
  - **Pause Overlay (`res://scenes/pause_overlay.tscn`):** Opaque `#121212` overlay concealing the board while paused, halting `TimeManager` and releasing screen wake lock, with `▶ Resume` and `Main Menu` actions.
  - **Victory / Draw Overlay (`res://scenes/victory_overlay.tscn`):** Responsive 1930s modal card displaying the match outcome (`VICTORY!`, `DEFEAT`, `PLAYER X WINS!`, `PLAYER O WINS!`, or `DRAW!`), mascot art, match duration (`MM:SS`), and four actions matching `Sudoku`:
    1. **Play Again:** Starts a fresh match with the current mode, difficulty, and side settings.
    2. **Admire Board:** Hides the modal card and reveals a bottom-centered restore button below the `9x9` grid so players can inspect all 81 cells, the winning macro line, and captured sub-board stamps without obstruction.
    3. **Statistics:** Opens the full-screen opaque Statistics view.
    4. **Main Menu:** Returns cleanly to the Main Menu.
- **REQ-4.8 - Full-Screen Opaque Statistics Screen (`res://scenes/statistics_screen.tscn`, `StatisticsScreen` in `game/scripts/statistics_screen.gd`):**
  - Full-rect `Control` (`anchors_preset = 15`, `mouse_filter = MOUSE_FILTER_STOP`, starting hidden `visible = false`) with a first-child `100%` opaque `#121212` `Backdrop` (`ColorRect`, `alpha = 1.0`, `MOUSE_FILTER_STOP`) that completely conceals and blocks underlying `MainMenu`, `GameplayScreen`, or `VictoryOverlay` views.
  - Wrapped in `SafeAreaLayout` (`24` L/R, `36` T/B base margins) fitting `720x1280` portrait viewports with zero scrollbars or clipping:
    - `HeaderRow` (`64x64` `HeaderSpacer`, centered `48px` faux-bold `"STATISTICS"` `TitleLabel` with `variation_embolden = 0.45`, and vertically centered `64x64` minimum `"✕"` `CloseButton`) followed by a `2px` `#ffffff` `HeaderSeparator`.
    - Proportional 5-tab `ModeTabBar` switching across `"easy"` (`Easy`), `"medium"` (`Medium`), `"hard"` (`Hard`), `"expert"` (`Expert`), and `"pass_and_play"` (`Pass & Play`), distinguishing active (`#2c2c30` / `#ffffff`) from inactive (`#1c1c1e` / `#b3b3b3`) tabs, plus `BucketTitleLabel` (`"VS. AI • <TIER>"` or `"PASS & PLAY • LOCAL"`).
    - `2x4` `AIMetricsGrid` (8 `PanelContainer` cards: **Games Played**, **Wins**, **Losses**, **Draws**, **Win Rate** `%`, **Current Streak**, **Best Streak**, and **Fastest Win** formatted via `StatsManagerAutoLoad.format_best_time()` as `MM:SS`, `HH:MM:SS`, or `--:--` when `wins <= 0`) and `2x2` `PassPlayMetricsGrid` (4 cards: **Games Played**, **X Wins**, **O Wins**, **Draws**) styled with `#0e0e10` fill, `3px` `#ffffff` border, `12px` corners, `#b3b3b3` labels, and `44px` bold `#ffffff` values.
    - Full-width `76px`-tall `"Close"` `BottomCloseButton` and bundled Web-safe `DejaVuSans.ttf` + `NotoSansSymbols-Regular.ttf` fonts across all `FontVariation` resources.
  - Exposes `signal closed`, `set_managers(stats_manager: Node) -> void`, `open_modal(initial_tab: String = "") -> void`, `close_modal() -> void`, `select_tab(tab_key: String) -> void`, `get_active_tab() -> String`, and `refresh_stats() -> void`; resolves `StatsManager` via injection or 3-step ancestor-aware `_lookup_autoload()`, subscribes cleanly to `stats_updated` for live refreshes, coerces all counts via `_coerce_int()` (preventing `.0` float artifacts), and dismisses via `"✕"`, `"Close"`, `ui_cancel` (`Escape`), and `NOTIFICATION_WM_GO_BACK_REQUEST`.
- **REQ-4.9 - How to Play & Credits Modals (`res://scenes/how_to_play_modal.tscn` & `res://scenes/credits_modal.tscn`):**
  - **Shared Modal Chrome:** Both overlays are full-viewport `Control` roots (`mouse_filter = MOUSE_FILTER_STOP`) with a `0.94`-alpha `#121212` `Backdrop`, `SafeAreaLayout` (`24` L/R, `48` T/B base margins), `CardPanel` (`#0e0e10` fill, `3px` `#ffffff` border, `12px` corners, `24px` inset), centered `64px` faux-bold (`0.45` embolden) `TitleLabel` with bundled `DejaVuSans.ttf` / `NotoSansSymbols-Regular.ttf` fallbacks, `2px` `#ffffff` `TitleSeparator`, and an `80px`-tall `36px` `"Got It!"` `CloseButton`, dismissing cleanly via `"Got It!"`, `ui_cancel` (`Escape`), or `NOTIFICATION_WM_GO_BACK_REQUEST` while visible.
  - **How to Play Modal (`HowToPlayModal`, `game/scripts/how_to_play_modal.gd`):** Uses `RulesTextScaler` (`game/scripts/rules_text_scaler.gd`, `extends RichTextLabel` with `scroll_active = false`, `bbcode_enabled = true`, `max_font_size = 30`, `min_font_size = 14`, `ThemeConstants` normal and faux-bold `0.45` fallback fonts, `set_rules_text(bbcode_text: String) -> int`, and `scale_text_to_fit() -> int`) covering all six core concepts: Nested `3x3` Board (`81` Cells), Sub-Board Routing, Capturing & Closing Sub-Boards, Free Move Rule, Match Win & Draw (no sub-board count tie-breaker), and Undo Policy (`Easy`/`Medium`/`Hard`/`Pass & Play` vs. disabled on `Expert`). Exposes `open_modal() -> void`, `close_modal() -> void`, `refresh_layout() -> void`, and `signal closed`.
  - **Credits Modal (`CreditsModal`, `game/scripts/credits_modal.gd`):** Displays three `HBoxContainer` attribution rows, each with a `144x144` aspect-preserved monochrome badge, `24px` `AUTOWRAP_WORD_SMART` attribution copy, and a `48x48` `#ffffff` `res://assets/icons/web_icon.png` link button (zero raw `http://` or `https://` strings in visible labels or tooltips) for **Open Game Stack** (`OpenGameStackMonoChrome.png`, `"Developed by Open Game Stack"`, `https://opengamestack.org/`), **Audrain Entertainment** (`AudrainEntertainment.png`, `"Published by Audrain Entertainment"`, `https://audrain.games/`), and **GitHub** (`github_icon.png`, `"Ultimate Tic-Tac-Toe is an open-source game hosted on GitHub"`, `https://github.com/OpenGameStack-Games/UltimateTicTacToe`). Exposes `open_modal() -> void`, `close_modal() -> void`, `refresh_layout() -> void`, `set_url_opener(opener: Callable) -> void` (defaulting to `OS.shell_open()`), `signal link_opened(url: String)`, and `signal closed`.

---

## 5. Data & Persistence (`user://`)

- **REQ-5.1 - Atomic Mid-Match Auto-Save (`SaveManagerAutoLoad` in `game/autoloads/save_manager.gd`):**
  - Manages five independent save slots under `user://saves/` mapping 1-to-1 with the Main Menu buttons (`save_easy.json`, `save_medium.json`, `save_hard.json`, `save_expert.json`, and `save_pass_and_play.json`) using Windows-safe atomic `<target>.tmp` write-flush-close-verify-rename persistence.
  - Serializes complete match state:
    - `schema_version` (`int`)
    - `slot_key` (`"easy"`, `"medium"`, `"hard"`, `"expert"`, or `"pass_and_play"`)
    - `mode` (`"vs_ai"` or `"pass_and_play"`)
    - `ai_difficulty` (`"easy"`, `"medium"`, `"hard"`, `"expert"`, or `""` for Pass & Play)
    - `human_side_choice` (`"x"`, `"o"`, `"random"`, or `""` for Pass & Play) and resolved `human_mark` (`1` for `X`, `2` for `O`, or `0` for Pass & Play)
    - `cells` (`Array[int]` of all `81` micro cell states)
    - `sub_board_states` (`Array[int]` of all `9` sub-board ownership states)
    - `active_target_board` (`int`, `-1` for Free Move or `0..8` for forced sub-board)
    - `current_player` (`int`, `1` for `X` or `2` for `O`)
    - `last_move` (`Dictionary` or encoded index `{"sub_board": int, "cell": int}`, `-1` on opening turn)
    - `undo_history` (`Array` of serialized move snapshots)
    - `elapsed_seconds` (`int`)
    - `status` (`"IN_PROGRESS"` or `"COMPLETED"`)
  - Automatically flushes on every committed move, undo action, `<` Back navigation, and application focus loss / close notifications (`NOTIFICATION_APPLICATION_FOCUS_OUT`, `NOTIFICATION_APPLICATION_PAUSED`, `NOTIFICATION_WM_WINDOW_FOCUS_OUT`, `NOTIFICATION_WM_CLOSE_REQUEST`). Clears the active slot upon match completion (`Win`, `Loss`, or `Draw`).
  - Gracefully recovers from missing or malformed JSON files via `push_warning(...)` without crashing.
- **REQ-5.2 - Lifetime Player Statistics (`StatsManagerAutoLoad` in `game/autoloads/stats_manager.gd`):**
  - Registered as `StatsManager` under `[autoload]` in `game/project.godot` (`class_name StatsManagerAutoLoad`), persisting lifetime statistics atomically via `<target>.tmp` write-flush-close-verify-rename to `user://stats.json` (overridable via `set_stats_path(path: String) -> void`, `get_stats_path() -> String`, and `load_stats() -> void` for isolated unit tests).
  - Gracefully recovers with `push_warning(...)` from missing, unreadable, empty, malformed, or non-Dictionary JSON files and strictly coerces all loaded numeric values to `int` (preventing JSON parser `float` values from leaking into dictionaries or UI).
  - Maintains segregated AI difficulty buckets (`"easy"`, `"medium"`, `"hard"`, `"expert"`) tracking `games_played`, `wins`, `losses`, `draws`, `win_rate_percent` (integer percentage via `roundi((float(wins) / float(games_played)) * 100.0)`), `current_streak`, `best_streak`, and `fastest_win_seconds` (`0` when `wins == 0`), alongside a dedicated `"pass_and_play"` bucket (`games_played`, `x_wins`, `o_wins`, `draws`).
  - Exposes `record_ai_match(difficulty: String, outcome: String, elapsed_seconds: int) -> void`, `record_pass_and_play_match(outcome: String) -> void`, `get_ai_stats(difficulty: String) -> Dictionary`, `get_pass_and_play_stats() -> Dictionary`, `get_all_stats() -> Dictionary`, `reset_stats() -> void`, and `static func format_best_time(seconds: int) -> String` (`"--:--"` when `<= 0`, otherwise delegating to `TimeManagerAutoLoad.format_time()`).
  - Emits `signal stats_updated(bucket_key: String, bucket_stats: Dictionary)` when recording a match (for the updated bucket) and on `reset_stats()` (once for each of the 5 buckets).

---

## 6. Platform Specifics, Export & CI/CD

- **REQ-6.1 - Portrait Display, Safe-Area Layout, Renderer & Power Efficiency:**
  - Logical viewport locked to `720x1280` portrait (`window/handheld/orientation=1`, `window/stretch/mode="canvas_items"`, `window/stretch/aspect="expand"`), `screen/immersive_mode=false` so Android status and navigation bars remain visible, and `SafeAreaLayout` (`game/scripts/safe_area_layout.gd`, `extends MarginContainer`) inset handling on all top-level screens.
  - `SafeAreaLayout` exposes exportable `base_margin_left`, `base_margin_top`, `base_margin_right`, and `base_margin_bottom` design margins, `static func calculate_safe_insets(safe_area: Rect2i, screen_size: Vector2i, logical_size: Vector2, is_headless: bool = false, window_origin: Vector2i = Vector2i.ZERO) -> Dictionary`, `apply_safe_area_margins()`, and `apply_insets(insets: Dictionary)`, updating margins automatically in `_ready()` and `NOTIFICATION_RESIZED` with a `DisplayServer.get_name() == "headless"` guard.
  - `renderer/rendering_method="gl_compatibility"`, `renderer/rendering_method.mobile="gl_compatibility"`, `window/vsync/vsync_mode=1`, and `window/touchscreen/emulate_touch_from_mouse=true`.
- **REQ-6.2 - Export Packaging & Resource Access:**
  - Both `Android` (`preset.0`) and `Web` (`preset.1`) include `*.ttf, *.txt, *.json` in `include_filter` in `game/export_presets.cfg`.
  - Scene transitions and packaged asset existence checks use `change_scene_to_file()` and `ResourceLoader.exists()` (never `FileAccess.file_exists()` on `res://` scenes/resources, which get remapped in exported `.pck` builds).
- **REQ-6.3 - Android 16 KiB Alignment & Release Workflows:**
  - Exported as `UltimateTicTacToe.aab` (`min_sdk=24`, `target_sdk=36`, `gradle_build/export_debug_symbols=true`) and verified via `scripts/validate_android_16kb.py`, `bundletool`, and `zipalign -c -P 16 -v 4`.
  - GitHub Actions pipelines cover PR/branch testing (`ci.yml`), GitHub Release Android bundle & debug symbol publishing (`android_release.yml`), Google Play track deployment (`play_release.yml`), and Web/Itch.io deployment (`web_release.yml`).
  - `play_release.yml` triggers on `v*` tag pushes and `workflow_dispatch` (with required `track` choices `internal`, `alpha`, `beta`, `production`, defaulting to `production`), enforces least-privilege `permissions: contents: read`, targets `com.AudrainEntertainment.UltimateTicTacToe` with `env:`-bound secret guards, and omits `softprops/action-gh-release` so `android_release.yml` remains the single owner of GitHub Release asset uploads.

---

## 7. Asset Management and Git Storage

- **Template & Core Branding Assets in Git:** Starter fonts in `game/assets/fonts/` (`DejaVuSans.ttf`, `NotoSansSymbols-Regular.ttf`), icons/badges in `game/assets/icons/` (`icon.png`, `icon_foreground.png`, `icon_background.png`, `OpenGameStack.png`, `OpenGameStackMonoChrome.png`, `AudrainEntertainment.png`, `github_icon.png`, `web_icon.png`), and `.gd.uid` metadata files are stored directly in standard Git history (`filter: unset`) to prevent LFS 404 pointer errors across clones and headless CI runs (while generated `*.import` metadata files are gitignored via `.gitignore`).
- **Large Binary Media via Git LFS:** User-added large binary media (audio, high-res source archives, video, 3D models) use Git LFS per `.gitattributes` (`git lfs install`).
