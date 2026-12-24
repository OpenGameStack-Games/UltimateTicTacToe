# Manual Testing Guide

This document outlines the strict manual testing procedures required before any release candidate can be deployed.

## Test 0.1: OpenGameStack Tool Manifest Verification
- **Step 1:** Verify `ogs_stack.json` exists in the repository root.
- **Step 2:** Validate that `ogs_stack.json` contains valid JSON declaring Godot engine version `4.7.2`.
- **Expected:** Manifest is present, valid JSON, and compatible with the OGS Launcher.

## Test 0.2: Starter Assets and Git LFS Verification
- **Step 1:** In the repository root, run `git lfs ls-files`.
- **Expected:** Verify that zero starter assets in `game/assets/fonts/` or `game/assets/icons/` appear in the output. Starter fonts and icons must be tracked directly in Git rather than via Git LFS pointers.
- **Step 2:** Inspect the size and headers of starter assets (for example, `game/assets/icons/icon.png` and `game/assets/fonts/DejaVuSans.ttf`).
- **Expected:** Files are full binaries (icon has PNG magic header `\x89PNG\r\n\x1a\n` and size > 1 KB; font has TrueType binary structure and size > 1 KB), not 130-byte LFS pointer stubs starting with `version https://git-lfs.github.com/spec/v1`.
- **Step 3:** (Template Instantiation Verification) Instantiate a fresh test repository from this template on GitHub using "Use this template" or clone without LFS endpoints.
- **Expected:** Godot headless editor import (`godot --headless --editor --quit --path game`) succeeds without 404 asset download failures or missing font/icon resource errors.

## Test 0.3: Google Play Release Workflow & Hardened Platform Config Verification
- **Step 1:** On GitHub Actions, open **Google Play Build & Release** (`play_release.yml`) and click **Run workflow** (`workflow_dispatch`). Inspect the `track` dropdown options.
- **Expected:** The `track` selector is required, defaults to `production`, and offers `internal`, `alpha`, `beta`, and `production`.
- **Step 2:** Trigger `play_release.yml` in an environment (such as a fork or staging repository) where `KEYSTORE_BASE64` and/or `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` secrets are unset.
- **Expected:** The workflow completes without syntax or permission failures: `Verify 16 KB Native Library Support` and `Upload Artifact` (`UltimateTicTacToe-Android`) execute normally, while `Sign App Bundle` and `Deploy to Google Play` skip cleanly via their `env:` secret guards.
- **Step 3:** Locally run both hardened validation suites:
  ```powershell
  python -m unittest discover -s scripts -p "test_*.py" -v
  godot --headless --editor --quit --path game
  godot --headless --path game -s res://tests/test_runner.gd
  ```
- **Expected:** All Python workflow and 16 KiB validator tests pass (`0` failures), and Godot headless tests pass (`0 Failed`), validating `com.AudrainEntertainment.UltimateTicTacToe`, `UltimateTicTacToe.aab`, dummy keystore placeholders, `720x1280` portrait viewport, VSync (`1`), and `#121212` splash/clear colors.


## Test 1.0: Launch & Boot
- **Step 1:** Open the app.
- **Expected:** The app boots to the main menu without crashing.

## Test 1.1: 1930s Monochrome Theme, Adaptive Mascot Icons, Studio Badge & Layout Helpers
- **Automated Verification:** Covered by `game/tests/test_theme_and_helpers.gd`.
- **Step 1 (Adaptive Mascot Icons & Studio Badge):** Inspect `game/assets/icons/icon.png` (`512x512`), `icon_foreground.png` (`432x432`), `icon_background.png` (`432x432`), and `AudrainEntertainment.png` visually and via Android adaptive icon preview/device launcher.
- **Expected:** `icon.png` and `icon_foreground.png` display the 1930s rubber-hose gloved-hands `X`/`O` Ultimate Tic-Tac-Toe emblem in pure monochrome (`R == G == B`) with transparent outer corners; `icon_foreground.png` fits cleanly inside circular/squircle adaptive masks without edge clipping over the solid `#121212` `icon_background.png`; and `AudrainEntertainment.png` renders as a crisp circular monochrome studio badge.
- **Step 2 (Global 1930s Theme & Web/HTML5 Symbol Coverage):** Launch the game on desktop and/or Web/HTML5 (and inspect themed UI screens as they are added).
- **Expected:** Background renders in `#121212`, panels/cards render in `#0e0e10` with `3px` white borders and `12px` corners, buttons use `#1c1c1e` / `#2c2c30` / `#141416` states with `2px` white borders and `8px` corners (`#b3b3b3` disabled text), and symbols (`<`, `|`, `☰`, `✕`, `▸`, `▾`, `★`, `↺`, `↻`, `⌫`, `▶`, `→`, `•`) render crisply with zero missing-glyph tofu boxes.
- **Step 3 (Safe-Area Insets & Rules Auto-Scaling):** Run on a notched/gesture-bar mobile portrait device (or simulate insets via `SafeAreaLayout.apply_insets()`) and verify `RulesTextScaler` with long BBCode rules copy.
- **Expected:** `SafeAreaLayout` offsets content cleanly clear of top display cutouts and bottom navigation gesture bars while returning zero extra offset in headless mode; `RulesTextScaler` disables scrollbars (`scroll_active == false`) and scales text smoothly between `30px` and `14px` to fit without clipping.

## Test 2.1: Classic Sub-Board Routing & Illegal Move Rejection (Domain / Headless)
- **Automated Verification:** Covered by `test_opening_state` and `test_forced_sub_board_routing_and_illegal_move_rejection` in `game/tests/test_ultimate_board.gd`.
- **Step 1:** Start a fresh `UltimateBoard` (and once `BoardUI` / `GameplayScreen` are available, start a Pass & Play match) and play `(4, 2)` as `X`.
- **Expected:** Opening turn allows any of the 81 cells (`active_target_board == -1`, `PLAYER_X`). After `(4, 2)`, turn advances to `PLAYER_O` and the next move is forced into sub-board `2` (`9` legal moves). Attempts to play outside sub-board `2`, out-of-bounds indices, or on an already occupied cell return `false` / are rejected without mutating `move_count` or `current_player`.

## Test 2.2: Micro Sub-Board Capture, Draw Closure & Free Move Fallback (Domain / Headless)
- **Automated Verification:** Covered by `test_micro_sub_board_capture_horizontal_vertical_diagonal_and_closed_rejection`, `test_micro_sub_board_draw_closure_and_free_move`, and `test_free_move_fallback_closed_targets_and_self_routing` in `game/tests/test_ultimate_board.gd`.
- **Step 1:** Complete any of the 8 standard 3x3 lines in an `OPEN` sub-board, then fill another `OPEN` sub-board without a 3-in-a-row. Route a subsequent move into each closed sub-board (`WON_X`, `WON_O`, `DRAW`), and also play a move whose `local_cell_index` self-routes to the very sub-board captured or drawn by that move.
- **Expected:** Captured sub-boards transition to `WON_X` or `WON_O`, filled non-winning sub-boards transition to `DRAW`, all closed sub-boards reject future moves, and routing to any closed sub-board (including self-routing on the capturing/drawing move) grants a Free Move (`active_target_board == -1`) across all remaining `OPEN` sub-boards.

## Test 2.3: Strict Macro Win & Macro Draw Without Tie-Breaking (Domain / Headless)
- **Automated Verification:** Covered by `test_strict_macro_win_x_and_o_halt_play` and `test_strict_macro_draw_five_to_four_no_tie_breaker` in `game/tests/test_ultimate_board.gd`.
- **Step 1:** Complete a macro 3-in-a-row line (e.g., `[0, 4, 8]` for `X` or `[1, 4, 7]` for `O`).
- **Step 2:** On a separate board, close all 9 sub-boards with a `5` (`WON_X`) to `4` (`WON_O`) split and zero macro 3-in-a-row lines.
- **Expected:** Step 1 transitions immediately to `MATCH_WON_X` / `MATCH_WON_O`, records the 3 winning indices in `winning_macro_line`, and rejects further moves. Step 2 resolves strictly to `MATCH_DRAW` with `get_winner() == EMPTY` and an empty `winning_macro_line` (no sub-board count tie-breaker).

## Test 2.4: Mode-Specific Undo Policy (Domain / Headless)
- **Automated Verification:** Covered by `game/tests/test_undo_manager.gd`.
- **Step 1 (Pass & Play):** Record moves via `record_snapshot(board)` before `make_move()`, including a sub-board capture and macro win, then call `undo(board)`.
- **Expected:** `can_undo()` is `false` at `move_count == 0`, `true` after 1+ moves, and each `undo()` reverts strictly 1 half-move while restoring `sub_board_states`, `active_target_board`, `match_status`, `winning_macro_line`, `move_count`, and `last_move`.
- **Step 2 (vs. AI Easy / Medium / Hard):** Test with `human_mark == PLAYER_X` (undo before AI reply and undo after AI reply) and with `human_mark == PLAYER_O` (after AI's opening `X` move and after subsequent human/AI turns).
- **Expected:** Undo reverts 1 half-move if invoked before the AI replies and 2 half-moves if invoked after the AI replies. When `human_mark == PLAYER_O` and only the AI's opening `X` move is on the board, `can_undo()` strictly returns `false` and `undo()` refuses to mutate state.
- **Step 3 (vs. AI Expert):** Record multiple moves in `vs_ai` (`"expert"`) and inspect `can_undo()` / `undo(board)`.
- **Expected:** `can_undo()` always returns `false` and `undo()` returns `false` without mutating board state or history.

## Test 3.0: UltimateAI Difficulty Tiers, Tactical Play & Performance Budgets (Domain / Headless)
- **Automated Verification:** Covered by `game/tests/test_ultimate_ai.gd`.
- **Step 1 (Legality, Non-Mutation & Deterministic Replay):** Run `choose_move()` across `"easy"`, `"medium"`, `"hard"`, and `"expert"` on opening Free Moves, forced sub-board routing, Free Move fallback after closed-board routing, and terminal boards (`MATCH_WON_X`, `MATCH_WON_O`, `MATCH_DRAW`), as well as with two identically seeded `RandomNumberGenerator` instances (`seed = 12345`).
- **Expected:** Every active-board call returns a valid `{"sub_board": int, "cell": int}` present in `board.get_legal_moves()` without mutating the caller `UltimateBoard`, terminal/null/invalid calls return `{"sub_board": -1, "cell": -1}`, and identical seeds produce identical multi-turn move sequences.
- **Step 2 (Difficulty Progression & Tactical Avoidance):** Evaluate boards with immediate macro wins, opponent macro win threats, fatal routing moves, and Free-Move traps (including closed-board routing and self-routing local captures), plus multi-game alternating-side head-to-head matches against `"easy"`.
- **Expected:** `"easy"` plays forgivingly while occasionally taking local wins/blocks; `"medium"` captures macro wins, avoids fatal replies, and penalizes unsafe routing; `"hard"` and `"expert"` immediately take macro wins, block direct macro threats, avoid routing into fatal macro losses, and strongly outperform `"easy"`; `"expert"` reliably avoids Free-Move traps.
- **Step 3 (Responsive Latency & Budget Fallback):** Execute `"expert"` on an open 81-move Free Move board, forced-board positions, and tight `max_nodes_expert` / `max_time_ms_expert` limits (`1`).
- **Expected:** Moves complete within interactive frame budgets without freezing or throwing errors, and mid-search budget termination safely returns a legal move from the last completed depth or root ordering fallback.

## Test 3.1: Focus-Aware Match Timer & Wake Lock
- **Automated Verification:** Covered by `game/tests/test_time_manager.gd`.
- **Step 1 (Timer Formatting & Accumulation):** Start a timed match (or verify `TimeManagerAutoLoad` via `GameplayScreen` once integrated) and let it run across whole-second intervals, including crossing `60` seconds (`01:00`) and `3600` seconds (`01:00:00`).
- **Expected:** Timer formats as `MM:SS` below `3600` seconds and `HH:MM:SS` at `3600` seconds and above, advancing strictly on whole-second ticks only while running, focused, and unpaused.
- **Step 2 (Focus Loss & Manual Pause Preservation):** Switch to another app/window or background the Android app during active play, then return focus. Next, manually pause the match (`pause()` / `PauseOverlay`), switch away and return focus, and finally resume.
- **Expected:** Backgrounding or focus loss automatically pauses counting without setting manual pause, and focus return resumes counting automatically only when not manually paused. Manual pause remains active across focus round-trips until explicitly resumed.
- **Step 3 (Mobile Wake Lock):** On a physical Android device during active focused unpaused gameplay, wait past the OS idle screen-dim timeout; then pause or background the app.
- **Expected:** `DisplayServer.screen_set_keep_on(true)` keeps the screen awake only during active focused unpaused gameplay and releases immediately (`false`) on manual pause, focus loss, `stop()`, `reset()`, or exit.

## Test 3.2: GameManager Match Lifecycle, Side Selection, AI Turn Pacing & Undo Policy
- **Automated Verification:** Covered by `game/tests/test_game_manager.gd`.
- **Step 1 (Side Selection & Restart Semantics):** Start Single Player matches with `"x"`, `"o"`, and `"random"` side choices. Trigger `Reset Match` (`restart_current_match(true)`) and `Play Again` / `New Match` (`restart_current_match(false)`).
- **Expected:** `"x"` assigns `PLAYER_X` to human and opens on human's turn; `"o"` assigns `PLAYER_O` to human and lets AI open as `X`; `"random"` resolves deterministically with a seeded RNG and persists `human_side_choice = "random"` alongside resolved `human_mark`. `Reset Match` preserves the active `human_mark`, while `Play Again` / `New Match` re-rolls `"random"`.
- **Step 2 (0.40s AI Turn Pacing, Input Lock & Timer Cancellation):** With default `ai_turn_delay_seconds = 0.40`, trigger an AI turn (opening as `X` or replying to human), attempt `submit_human_move()` while `is_ai_thinking()` is `true`, manually pause `TimeManager` mid-delay, resume, and in a separate turn invoke `undo_move()` or `clear_active_match()` while AI delay is pending.
- **Expected:** `ai_thinking_changed(true)` fires immediately and human moves are rejected without mutating board state until the delay completes. Manual pause halts the AI countdown until resumed. Calling `undo_move()` or `clear_active_match()` cancels the pending AI timer immediately, emits `ai_thinking_changed(false)`, and prevents any delayed AI move from firing afterward.
- **Step 3 (Mode-Specific Undo Policy):** Verify `can_undo()` and `undo_move()` across `"expert"`, `"easy"`/`"medium"`/`"hard"` (both when human opens as `X` and when AI opens as `X`), and `"pass_and_play"`.
- **Expected:** `"expert"` keeps `can_undo() == false` and `undo_move() == false` at all times. `"easy"`, `"medium"`, and `"hard"` disable undo before the human's first move when AI opens as `X`, and otherwise revert cleanly to the human's prior decision point. `"pass_and_play"` is enabled whenever `move_count >= 1` and reverts strictly 1 half-move per press.
- **Step 4 (Completion Summary, Stats Recording & Duplicate Guard):** Complete matches for AI win, AI loss, AI draw, Pass & Play X win, Pass & Play O win, and Pass & Play draw.
- **Expected:** `TimeManager` pauses immediately, `StatsManager` records the outcome and `elapsed_seconds`, `SaveManager` clears the slot, `match_completed(summary)` emits once with all 9 summary fields (`mode`, `slot_key`, `ai_difficulty`, `human_mark`, `match_status`, `winner_mark`, `outcome`, `elapsed_seconds`, `winning_macro_line`), and duplicate completion handling is ignored.

## Test 4.3: Responsive 9x9 BoardUI, Active Highlights, Last-Move Indicator & Sub-Board Stamps
- **Automated Verification:** Covered by `game/tests/test_board_ui.gd`.
- **Step 1 (Portrait `9x9` Proportions & Divider Hierarchy):** Open `game/scenes/board.tscn` (or `GameplayScreen` once integrated) at `720x1280` logical resolution and inside a `672px` safe-area container.
- **Expected:** `BoardUI` maintains a strict `1:1` square fit (`720x720` / `74px` cells at `720x1280`, `672x672` / `68px` cells at `672px` safe width) with zero clipping, crisp `4px` `#ffffff` outer frame, `6px` macro dividers, and `2px` micro dividers, with all 9 `SubBoardUI` and 81 `CellUI` slots remaining visible.
- **Step 2 (Active Target Illumination vs. Free Move & Inactive Dimming):** Inspect the opening Free Move (`active_target_board == -1`), a forced routing turn (`active_target_board == k`), and a Free Move turn with closed sub-boards present.
- **Expected:** Opening Free Move highlights all 9 `OPEN` sub-board frames in `#f57c00`; forced routing highlights only sub-board `k` in `#f57c00` while dimming non-target `OPEN` and closed sub-boards (`#161618`) with zero layout jitter; mixed Free Move highlights only remaining `OPEN` sub-boards.
- **Step 3 (Last-Move Indicator & Unplayable Feedback Suppression):** Observe the `last_move` cell across active, dimmed, and newly closed sub-boards, and hover/click occupied cells, out-of-target cells, or cells while `set_interactive(false)` is active.
- **Expected:** `last_move` displays an unmistakable `#d4a017` `4px` border and `#2e2305` fill even inside dimmed or closed sub-boards (clearing when unset on opening turn/reset). Unplayable cells show zero hover/press feedback and never emit `cell_pressed`, and `set_interactive(false)` locks all input cleanly without altering board visuals.
- **Step 4 (Sub-Board Stamps, Underlying Micro Inspection & Macro Win Highlight):** Trigger `WON_X`, `WON_O`, and `DRAW` sub-boards, then complete a 3-in-a-row macro win (`MATCH_WON_X` / `MATCH_WON_O`) and a `MATCH_DRAW`.
- **Expected:** `WON_X` and `WON_O` render chunky 1930s rubber-hose stamps with ink outlines and drop shadows, and `DRAW` renders a centered `"DRAW"` badge, all with `MOUSE_FILTER_IGNORE` while underlying micro marks remain faintly readable (`modulate.a = 0.28`). Macro win clears active-turn highlights, highlights all 3 `winning_macro_line` sub-boards (frame + stamp halo) in `#f57c00`, and draws a bold 1930s strike line connecting the 3 winning sub-boards; `MATCH_DRAW` clears active, win-line, and win highlights cleanly.
- **Step 5 (Static Cell and Sub-Board Dimensions When Placing X and O Marks):** Place single and multiple `X` and `O` marks asymmetrically across isolated rows, columns, and sub-boards while leaving other rows, columns, and sub-boards completely empty, including a `4px` golden `last_move` cell and closed `WON_X`, `WON_O`, and `DRAW` sub-boards.
- **Expected:** Every micro cell (`81` cells) and every sub-board (`9` sub-boards) remains a uniform static square (`<= 1px` integer pixel rounding across tracks) with straight, unshifted micro and macro divider lines regardless of whether cells are empty, occupied by `X` or `O`, highlighted as `last_move`, hovered/pressed, animating, or stamped as closed.
- **Step 6 (1930s Live Move Pop, Staggered Capture/Draw Stamp & Win-Line Animations):** Play live moves in Gameplay, trigger a sub-board capture (`WON_X`/`WON_O`) and a sub-board `DRAW`, complete a 3-in-a-row macro win across rows, columns, and diagonals, then test **Admire Board**, `Undo`, `Reset Match`, `New Match`, and `Resume <Mode>`.
- **Expected:** Single live moves pop `X`/`O` marks in (`0.20s` scale `0.30 -> 1.15 -> 1.0`, `0.0 -> 1.0` alpha) without replaying existing marks; capturing or drawing a sub-board plays the staggered (`0.09s` delay) `0.31s` stamp thump (`1.38 -> 0.93 -> 1.0`) while smoothly dimming micro cells (`1.0 -> 0.28` over `0.24s`); macro win pulses the 3 winning sub-boards sequentially (`0.11s` stagger) and sweeps the 1930s strike line (`0.45s` after `0.25s` settle) with `#0e0e10` outline, `#f57c00` band, and `#ffffff` core. The strike line remains visible in **Admire Board** mode and clears cleanly on `Undo`, `Reset Match`, `New Match`, or `MATCH_DRAW`; resuming an in-progress save snaps populated marks/stamps cleanly without bulk animation replay, and zero grid shifting occurs during or after any animation.

## Test 4.6A: 1930s Portrait Main Menu Layout, Dynamic Resume Slots & Modal Coordination
- **Automated Verification:** Covered by `game/tests/test_main_menu.gd`.
- **Step 1 (Portrait Layout & Typography):** Launch the app (`game/scenes/main.tscn` -> `game/scenes/main_menu.tscn`) at `720x1280` portrait resolution.
- **Expected:** `MainMenu` renders on `#121212` with `SafeAreaLayout` margins (`32` L/R, `48` T/B), static `216x216` monochrome mascot (`icon.png`), faux-bold `"ULTIMATE TIC-TAC-TOE"` title and `"Nine Boards. One Crown."` subtitle, five `74px` primary buttons (`Easy`, `Medium`, `Hard`, `Expert`, `Pass & Play`), `HSeparator` (`MenuSeparator`), and three `64px` secondary buttons (`Statistics`, `How to Play`, `Credits`), with zero scrollbars, zero overlap, and zero clipping.
- **Step 2 (Dynamic Per-Slot Resume Labels):** Create active `IN_PROGRESS` saves across individual slots (`easy`, `medium`, `hard`, `expert`, `pass_and_play`), return focus to the app or reopen the Main Menu, and inspect button labels; then tap any `"Resume ..."` button.
- **Expected:** Only slots with active `IN_PROGRESS` saves display `"Resume Easy"`, `"Resume Medium"`, `"Resume Hard"`, `"Resume Expert"`, or `"Resume Pass & Play"` (slots with no save or `COMPLETED` saves keep their base label). Tapping a `"Resume ..."` button immediately restores the saved slot in `GameManager` and transitions to `GameplayScreen` without opening `PlayAsModal`.
- **Step 3 (Secondary Modal Coordination):** Open `Statistics`, then open `How to Play`, then open `Credits`, and then tap a fresh AI difficulty button (`Easy`).
- **Expected:** Each newly opened modal automatically closes any previously open sibling modal so only one overlay is visible at a time.

## Test 4.6B: Compact "Play As" Side-Selection Popup & Direct Pass & Play Launch
- **Automated Verification:** Covered by `test_fresh_ai_flow_opens_play_as_and_launches_each_side`, `test_play_as_modal_dismissal_paths`, and `test_fresh_pass_and_play_skips_play_as_modal` in `game/tests/test_main_menu.gd`.
- **Step 1 (Play As Popup & Side Selection):** On a fresh slot (no save), tap `Easy`, `Medium`, `Hard`, or `Expert`, then select `X (First)`, `O (Second)`, or `Random`.
- **Expected:** `PlayAsModal` opens over a `0.94`-alpha `#121212` backdrop with a `560px` `#0e0e10` card (`3px` white border, `12px` corners), faux-bold `"PLAY AS"` title, crisp `"✕"` close glyph, matching difficulty subtitle, `2px` separator, `X (First)`, `O (Second)`, `Random`, and `Cancel`. Selecting a side hides the popup, starts the AI match in `GameManager` with `TimeManager.start(0)`, and transitions to `GameplayScreen`.
- **Step 2 (Dismissal Paths):** Open `PlayAsModal` and dismiss it separately via `Cancel`, top-right `"✕"`, `Escape` (`ui_cancel`), and Android hardware Back (`NOTIFICATION_WM_GO_BACK_REQUEST`).
- **Expected:** Each dismissal path hides `PlayAsModal` cleanly without starting a match or transitioning scenes.
- **Step 3 (Direct Pass & Play Launch):** With no `"pass_and_play"` save present, tap `Pass & Play`.
- **Expected:** `PlayAsModal` does not open; `GameManager.start_pass_and_play_match()` and `TimeManager.start(0)` start immediately and transition directly to `GameplayScreen`.

## Test 4.7A: Board-Concealing Pause Overlay
- **Automated Verification:** Covered by `test_pause_overlay_layout_concealment_and_fonts`, `test_pause_overlay_interactions_and_escape_back`, and `test_pause_overlay_three_step_autoload_lookup` in `game/tests/test_gameplay_overlays.gd`.
- **Step 1 (100% Opaque Concealment & Typography):** Open `game/scenes/pause_overlay.tscn` over an active `9x9` board at `720x1280` portrait (or tap Pause during gameplay once `GameplayScreen` is wired).
- **Expected:** `PauseOverlay` covers the viewport with a `100%` opaque `#121212` `Backdrop` (`alpha = 1.0`, `MOUSE_FILTER_STOP`) so zero board cells or routing cues remain visible and board taps are blocked. The `580px`-wide `#0e0e10` card (`3px` white border, `12px` corners) displays the `180x180` mascot, `"PAUSED"`, the active mode/difficulty subtitle, the inverted `"▶ Resume"` button (`▶` glyph renders cleanly with zero missing-glyph boxes), and `"Main Menu"`, while `TimeManager` is paused.
- **Step 2 (Resume via Button, Escape, and Android Back):** Tap `"▶ Resume"`, then re-open Pause and dismiss separately with `Escape` (`ui_cancel`) and Android Back (`NOTIFICATION_WM_GO_BACK_REQUEST`).
- **Expected:** Each path calls `TimeManager.resume()`, hides `PauseOverlay`, and emits `resumed`.
- **Step 3 (Main Menu Flush While Keeping Timer Paused):** Open Pause during an active match and tap `"Main Menu"`.
- **Expected:** `SaveManager.flush_save()` persists the in-progress match, `TimeManager` remains paused (not resumed or double-paused), `main_menu_requested` emits, and the app returns cleanly to `MainMenu` when present.

## Test 4.7B: Victory / Draw Overlay & Admire Board Mode
- **Automated Verification:** Covered by `test_victory_overlay_layout_outcomes_and_fonts`, `test_victory_overlay_actions_statistics_and_no_save_resurrection`, `test_victory_overlay_lazy_statistics_screen_real_scene`, and `test_victory_overlay_admire_mode_round_trip_and_board_clearance` in `game/tests/test_gameplay_overlays.gd`.
- **Step 1 (Outcome Headers, Time Formatting & Card Framing):** Trigger `open_victory()` across `"VICTORY!"`, `"DEFEAT"`, `"PLAYER X WINS!"`, `"PLAYER O WINS!"`, and `"DRAW!"` with durations below and above `3600` seconds (e.g., `125s` and `3661s`) at `720x1280` portrait.
- **Expected:** `VictoryOverlay` renders with a `0.92`-alpha `#121212` backdrop and `600px`-wide `#0e0e10` card showing the outcome header on one line without clipping, `160x160` mascot, mode subtitle, `"MATCH TIME"` (`02:05` / `01:01:01`), inverted `"Play Again"`, `"Admire Board"`, `"Statistics"`, and `"Main Menu"`.
- **Step 2 (Admire Board Mode & Clearance):** Tap `"Admire Board"`, inspect the `9x9` board, and restore via `"Match Summary"`, `Escape` (`ui_cancel`), and Android Back.
- **Expected:** Entering Admire Mode hides `Backdrop` and `CardPanel`, sets root `mouse_filter` to `MOUSE_FILTER_IGNORE`, and reveals the bottom-centered `440x84` `"Match Summary"` button strictly below the `9x9` portrait grid with zero overlap, leaving all 81 cells, sub-board stamps, `DRAW` badges, last-move highlight, and macro win line completely visible. Pressing `"Match Summary"`, `Escape`, or Android Back restores the modal card cleanly (`Escape`/Back does not dismiss the summary card itself).
- **Step 3 (Statistics Tab Pre-Selection, Play Again & Main Menu):** Tap `"Statistics"` for each bucket (`"easy"`, `"medium"`, `"hard"`, `"expert"`, `"pass_and_play"`), test `Escape`/Back while `StatisticsScreen` is open, then test `"Play Again"` and `"Main Menu"`.
- **Expected:** `StatisticsScreen` opens on the matching bucket tab, `Escape`/Back closes `StatisticsScreen` without disrupting `VictoryOverlay` state, `"Play Again"` hides the overlay and emits `play_again_requested`, and `"Main Menu"` emits `main_menu_requested` and transitions cleanly without calling `SaveManager.flush_save()` or resurrecting cleared completed saves.

## Test 4.7C: Portrait Gameplay Screen Layout, Turn/Routing Banner, Session Menu, Undo & Overlay Lifecycle
- **Automated Verification:** Covered by `game/tests/test_gameplay_screen.gd`.
- **Step 1 (Main Menu Transitions, Standalone Fallback & Back Navigation):** Launch `GameplayScreen` from `MainMenu` (`Easy`/`Medium`/`Hard`/`Expert` via `PlayAsModal`, `Pass & Play`, and `Resume ...`), also launch `res://scenes/gameplay_screen.tscn` directly, and tap `<` (`BackButton`) both mid-match and after completion.
- **Expected:** Launching from `MainMenu` opens `GameplayScreen` bound to the active or resumed match; direct standalone launch starts an `Easy` (`X`) match cleanly; `<` flushes active in-progress saves and pauses `TimeManager` before returning to `MainMenu` without resurrecting completed saves.
- **Step 2 (Portrait Aspect Ratios & Bundled Glyphs):** Inspect `GameplayScreen` across `9:16` (`720x1280`), `9:21` (`720x1680`), `3:4` (`960x1280`), and shorter `4:3` (`720x960`) portrait viewports, including `"VS. AI • MEDIUM"` and `00:00` / `01:01:01` timer states.
- **Expected:** `HeaderRow`, `TurnRoutingBanner`, `BoardUI`, and `BottomControlsRow` stack cleanly with zero overlap or clipping, `TimerLabel` maintains fixed `132px` width without horizontal jitter, and `<`, `||`, `☰`, `•`, and `↺` render crisply with zero missing-glyph boxes.
- **Step 3 (Turn & Routing Banner & AI Pacing Lock):** Observe `TurnRoutingBanner` during human turns, `AI THINKING...` (`0.40s` delay), `Pass & Play` turns, opening Free Move, forced routing across all 9 sub-boards (`TOP-LEFT` through `BOTTOM-RIGHT`), and match completion.
- **Expected:** `TurnLabel` and `RoutingLabel` accurately reflect the active player/state and target sub-board (or `"MATCH COMPLETE"` with the final outcome title), and `BoardUI` ignores taps while AI is thinking, a modal is open, or the match has ended.
- **Step 4 (Session Menu `Reset Match` vs. `New Match`):** Start a `"random"` AI match, open `SessionMenuButton` (`☰`), and test `Reset Match` and `New Match`.
- **Expected:** `Reset Match` restarts the board to move `0` and `00:00` while preserving the resolved `human_mark`; `New Match` starts a fresh match at `00:00` and re-rolls `"random"` side selection.
- **Step 5 (Mode-Specific Undo & Keyboard/Back Shortcuts):** Test `↺ Undo`, `Ctrl+Z`, and `U` across `Easy`/`Medium`/`Hard` (including when AI opens as `X`), `Pass & Play`, and `Expert`, plus `Escape` / Android Back.
- **Expected:** Undo is disabled on move `0` and on AI opening move before human play, reverts cleanly to the human's prior decision in `Easy`/`Medium`/`Hard`, reverts 1 half-move in `Pass & Play`, and remains strictly disabled with a muted border throughout `Expert`. `Escape` / Android Back opens `PauseOverlay` during active play without conflicting with modal dismissal.
- **Step 6 (Stats, Rules, Pause & Admire Board Coordination):** Open `Stats` and `Rules` during an active match and close them; trigger `PauseButton` and complete a match to open `VictoryOverlay` and toggle `Admire Board`.
- **Expected:** `Stats` and `Rules` pause the timer while open and resume it on close only if the match is still active and unpaused (opening `Statistics` from `VictoryOverlay` keeps the timer stopped on close). `PauseOverlay` conceals the board completely, and **Admire Board** conceals `BottomControlsRow` (`modulate.a = 0.0`) without shifting `BoardUI`, restoring cleanly on `"Match Summary"`, `Escape`, Android Back, or `Play Again`.
- **Step 7 (1.20s Match-End Reveal Delay, Smooth Popup Entrance & Cancellation Edge Cases):** Play the final winning or drawing move of a match, observe the `1.20s` unobstructed reveal beat, then in separate winning matches immediately press `<` (`BackButton`), `☰` -> `Reset Match`, or `☰` -> `New Match` during the `1.20s` window before `VictoryOverlay` appears.
- **Expected:** Immediately on the final move, `BoardUI` locks and `Undo`, `Pause`, `Stats`, and `Rules` disable while `TurnRoutingBanner` displays the final outcome and `"MATCH COMPLETE"` for `1.20s` so the final mark pop, sub-board stamp, and macro win-line sweep play unobstructed; then `VictoryOverlay` fades/pops in smoothly (`0.20s` backdrop fade and `0.92 -> 1.0` card scale). Pressing `<`, `Reset Match`, or `New Match` during the `1.20s` window cancels the pending popup cleanly so `VictoryOverlay` never opens unexpectedly afterward.

## Test 4.8: Full-Screen Opaque Statistics Screen
- **Automated Verification:** Covered by `game/tests/test_statistics_screen.gd`.
- **Step 1 (Opaque Concealment & Safe-Area Layout):** Open `game/scenes/statistics_screen.tscn` at `720x1280` portrait (or open `Statistics` from the Main Menu or Victory Overlay once wired).
- **Expected:** `StatisticsScreen` renders with a `100%` opaque `#121212` backdrop that completely conceals and blocks clicks to underlying content (`MOUSE_FILTER_STOP`), `SafeAreaLayout` margins (`24` L/R, `36` T/B), centered `48px` `"STATISTICS"` header, `64x64` `"✕"` button, `2px` white separator, and bottom `"Close"` button with crisp glyphs and zero scrollbars or clipping.
- **Step 2 (5-Tab Segregation, Metric Cards & Integer Formatting):** Switch across all five tabs (`Easy`, `Medium`, `Hard`, `Expert`, and `Pass & Play`) with both zeroed and populated statistics (including float-typed JSON values).
- **Expected:** All five tabs fit within the `672px` inner width with zero wrapping or clipping, highlighting only the active tab (`#2c2c30` / `#ffffff`) over inactive tabs (`#1c1c1e` / `#b3b3b3`). AI tabs render 8 cards (`Games Played`, `Wins`, `Losses`, `Draws`, `Win Rate` `%`, `Current Streak`, `Best Streak`, `Fastest Win` as `MM:SS`, `HH:MM:SS`, or `--:--` when `0` wins), `Pass & Play` renders 4 cards (`Games Played`, `X Wins`, `O Wins`, `Draws`), and all counts display as whole integers (never `.0`).
- **Step 3 (Live Updates & Dismissal Paths):** Trigger a `stats_updated` change (or stats reset) while `StatisticsScreen` is open, then dismiss the screen separately via top-right `"✕"`, bottom `"Close"`, `Escape` (`ui_cancel`), and Android hardware Back.
- **Expected:** Active metric cards update immediately on `stats_updated`, and each dismissal path hides the screen cleanly and emits `closed`.

## Test 4.9A: How to Play Modal (Rules Readability, Scaling & Dismissal)
- **Automated Verification:** Covered by `test_how_to_play_modal_structure_and_rules_copy` and `test_how_to_play_modal_lifecycle_and_dismissal` in `game/tests/test_menu_modals.gd`.
- **Step 1 (Card Framing & Rules Coverage):** Open `game/scenes/how_to_play_modal.tscn` at `720x1280` portrait (or tap `How to Play` / `Rules` once wired in Main Menu / Gameplay).
- **Expected:** Modal renders with a `0.94`-alpha `#121212` backdrop, `SafeAreaLayout` margins (`24` L/R, `48` T/B), `#0e0e10` card with `3px` `#ffffff` border and `12px` corners, centered `64px` faux-bold `"HOW TO PLAY"` header, `2px` `#ffffff` separator, and readable BBCode rules covering all six topics (Nested `3x3` Board / `81` Cells, Sub-Board Routing, Capturing & Closing Sub-Boards, Free Move Rule, Match Win & Draw with no tie-breaker, and Undo Policy) with crisp bullets (`•`) and arrow (`→`), zero scrollbars, and zero clipping.
- **Step 2 (Dismissal & Input Blocking):** Click outside the card on the dimmed backdrop, then dismiss the modal separately using `"Got It!"`, pressing `Escape` (`ui_cancel`), and pressing the Android hardware Back button.
- **Expected:** Clicks on the backdrop do not bleed through to underlying controls (`MOUSE_FILTER_STOP`); `"Got It!"`, `Escape`, and Android Back each close the modal cleanly and emit `closed`.

## Test 4.9B: Credits Modal (Studio Badges, External Links & Dismissal)
- **Automated Verification:** Covered by `test_credits_modal_structure_badges_and_no_raw_urls` and `test_credits_modal_url_opener_and_dismissal` in `game/tests/test_menu_modals.gd`.
- **Step 1 (Studio Badges, Copy & Clean UI):** Open `game/scenes/credits_modal.tscn` at `720x1280` portrait (or tap `Credits` once wired in Main Menu).
- **Expected:** Modal renders the matching 1930s monochrome card framing with `"CREDITS"` header and three horizontal rows showing `144x144` aspect-preserved badges (`OpenGameStackMonoChrome.png`, `AudrainEntertainment.png`, `github_icon.png`), `24px` wrapped copy (`"Developed by Open Game Stack"`, `"Published by Audrain Entertainment"`, `"Ultimate Tic-Tac-Toe is an open-source game hosted on GitHub"`), and `48x48` high-contrast `#ffffff` `web_icon.png` link buttons. Zero raw `http://` or `https://` URLs appear in visible labels or tooltips.
- **Step 2 (External Link Launch & Dismissal):** Click each of the three `web_icon.png` link buttons, then dismiss the modal via `"Got It!"`, `Escape`, and Android Back.
- **Expected:** Clicking the buttons opens `https://opengamestack.org/`, `https://audrain.games/`, and `https://github.com/OpenGameStack-Games/UltimateTicTacToe` respectively in the system/browser handler; `"Got It!"`, `Escape`, and Android Back each close the modal cleanly.

## Test 5.1: Atomic 5-Slot Mid-Match Auto-Save, Focus-Loss Flush & Recovery
- **Automated Verification:** Covered by `game/tests/test_save_manager.gd`.
- **Step 1 (5-Slot Independence):** Start and make moves in `"easy"`, `"medium"`, `"hard"`, `"expert"`, and `"pass_and_play"`, then clear `"hard"` via `clear_save("hard")` or match completion.
- **Expected:** Five separate files (`save_easy.json`, `save_medium.json`, `save_hard.json`, `save_expert.json`, `save_pass_and_play.json`) persist independently without `.tmp` leftovers, and clearing `"hard"` leaves the other four slots intact.
- **Step 2 (Auto-Flush & Completion Non-Resurrection):** Make moves, undo moves, trigger focus-loss/pause/close notifications (`NOTIFICATION_APPLICATION_FOCUS_OUT`, `NOTIFICATION_APPLICATION_PAUSED`, `NOTIFICATION_WM_WINDOW_FOCUS_OUT`, `NOTIFICATION_WM_CLOSE_REQUEST`), and resume from a slot; then complete the match and trigger focus-out again.
- **Expected:** Active `"IN_PROGRESS"` matches auto-flush cleanly with `elapsed_seconds` and full board/undo state (and resume AI turns when paused on AI's turn). After completion clears the slot, `flush_save()` and focus-out notifications never resurrect the deleted save file.
- **Step 3 (Corrupt & Invalid Save Recovery):** Replace a slot file with empty text, truncated JSON, a non-Dictionary JSON root (`[1, 2, 3]`), mismatched `slot_key`, or `"status": "COMPLETED"` while leaving another slot valid.
- **Expected:** Invalid files log `push_warning(...)` (or `print_debug()` for missing / `"COMPLETED"` saves), `has_save()` returns `false` and `load_match()` returns `{}`, and unrelated valid slots remain untouched.

## Test 5.2: Segregated Lifetime Statistics Persistence & Recovery
- **Automated Verification:** Covered by `game/tests/test_stats_manager.gd`.
- **Step 1 (Bucket Isolation & Integer Formatting):** Record matches across multiple AI difficulties (`easy`, `medium`, `hard`, `expert`) and `pass_and_play`, then restart the app and inspect statistics.
- **Expected:** Each AI tier (`games_played`, `wins`, `losses`, `draws`, `win_rate_percent`, `current_streak`, `best_streak`, `fastest_win_seconds`) and `pass_and_play` (`games_played`, `x_wins`, `o_wins`, `draws`) remain strictly isolated and persist across restarts; all counts render as whole integers (no `.0` floats), and `fastest_win_seconds` formats as `--:--` when `wins == 0`.
- **Step 2 (Corrupt or Missing File Recovery):** Delete `user://stats.json` or replace its contents with empty text, malformed JSON (`{bad json`), or a non-Dictionary JSON value (`[1, 2, 3]`), then launch the app.
- **Expected:** `StatsManager` logs a `push_warning(...)`, recovers cleanly to zeroed default buckets across all 5 categories without crashing, and writes future updates atomically via `stats.json.tmp`.
