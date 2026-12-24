# Ultimate Tic-Tac-Toe

An open-source 1930s-styled Godot 4.7.2 strategy game played across nine interconnected Tic-Tac-Toe boards. Built as an **OpenGameStack (OGS)** project and v2.0 remake of *Ultimate Tic-Tac-Toe* (`com.AudrainEntertainment.UltimateTicTacToe`), featuring Single Player vs. AI and 2-Player Pass & Play modes, strict static typing, and automated CI/CD pipelines.

## Gameplay, Modes & Controls
- **Nested 3x3 Rules & Routing:** `X` always opens with a Free Move anywhere on the 9x9 grid (81 cells across 9 sub-boards). Playing in local cell `(row, col)` routes the next turn to macro sub-board `(row, col)`. Form 3-in-a-row inside a sub-board to capture it (`X` or `O`), or fill all 9 cells with no line to close it as a Draw. Routing a player to an already closed sub-board grants a **Free Move** in any remaining open sub-board. The first player to capture 3 macro sub-boards in a row wins; if all 9 sub-boards close with no macro line, the match ends in a Draw (no sub-board count tie-breaker).
- **Single Player vs. AI (`Easy`, `Medium`, `Hard`, `Expert`):** Choose `X (First)`, `O (Second)`, or `Random` before play. AI turns use a `0.40s` pacing delay with live `TurnRoutingBanner` cues (`YOUR TURN`, `AI THINKING...`, `FREE MOVE`, or `PLAY IN [TARGET] BOARD`).
- **2-Player Pass & Play:** Local two-player hot-seat mode (`PLAYER X'S TURN` / `PLAYER O'S TURN`) on a single portrait screen.
- **Mode-Specific Undo Policy:** `Undo` (`↺ Undo`) steps back to your prior decision on `Easy`, `Medium`, and `Hard`, reverts 1 half-move per press in `Pass & Play`, and is strictly disabled on `Expert` (no take-backs).
- **5-Slot Auto-Save, Statistics & Match-End Polish:** In-progress matches auto-save independently per slot (`Easy`, `Medium`, `Hard`, `Expert`, `Pass & Play`) and surface as `Resume <Mode>` on the Main Menu. Lifetime Statistics track wins, losses, draws, win rate, streaks, and fastest win per bucket. Live moves, sub-board captures, and 3-in-a-row macro wins feature 1930s rubber-hose placement, stamp, and strike-line animations with a `1.20s` reveal beat before the Victory/Draw overlay opens, and completed matches offer **Admire Board** inspection.
- **Touch, Mouse & Keyboard Controls:** Tap or click any highlighted open cell to place a mark. Use header actions for `<` (Back), `||` (Pause), and `☰` (`Reset Match` / `New Match`), or bottom controls for `↺ Undo`, `Stats`, and `Rules`. Keyboard & Android Back shortcuts: `Ctrl+Z` or `U` triggers Undo when allowed, and `Esc` or Android Back opens Pause / closes active modals or exits Admire Board mode.

## Getting Started
1. Clone this repository (`https://github.com/OpenGameStack-Games/UltimateTicTacToe`).
2. Ensure you have Godot 4.7.2 installed and add the directory containing the executable to your system's `PATH` environment variable. Make sure the executable is named `godot` (or `godot.exe` / `godot.bat` on Windows) so the command line can find it.
3. Run the headless asset import and automated test suite (including core rules, undo, AI engine, 1930s theme/layout, timer, statistics, atomic 5-slot auto-save, match coordinator, BoardUI, main menu and Play-As popup, gameplay overlays, statistics screen, menu modals, and portrait gameplay screen suites `test_ultimate_board.gd`, `test_undo_manager.gd`, `test_ultimate_ai.gd`, `test_theme_and_helpers.gd`, `test_time_manager.gd`, `test_stats_manager.gd`, `test_save_manager.gd`, `test_game_manager.gd`, `test_board_ui.gd`, `test_main_menu.gd`, `test_gameplay_overlays.gd`, `test_statistics_screen.gd`, `test_menu_modals.gd`, and `test_gameplay_screen.gd`):
   ```powershell
   godot --headless --editor --quit --path game
   godot --headless --path game -s res://tests/test_runner.gd
   ```

## AI Agent Architecture (`AGENTS.md` & `.agents/`)
This repository is structured for autonomous and pair-programming AI agents:
- **[`AGENTS.md`](AGENTS.md) & [`game/AGENTS.md`](game/AGENTS.md):** Hierarchical instruction manuals automatically loaded by AI coding agents (such as Google Antigravity, Claude Code, Cursor, and Codex), defining environment constraints, GDScript static typing rules, testing requirements, and workflow guardrails.
- **Agent Rules ([`.agents/rules/`](.agents/rules/)):** Always-on security and secret management policies ([`security_secrets.md`](.agents/rules/security_secrets.md)).
- **Agent Skills ([`.agents/skills/`](.agents/skills/)):**
  - **[`issue-orchestration`](.agents/skills/issue-orchestration/SKILL.md):** Multi-agent pipeline orchestrating `issue_creator`, `issue_resolver`, and `pr_reviewer` subagents across isolated Git worktrees.
  - **[`release-management`](.agents/skills/release-management/SKILL.md):** Automated version bumping, draft release creation, CI monitoring, and release publication.
  - **[`mcp-visual-qa`](.agents/skills/mcp-visual-qa/SKILL.md):** Runbook for interactive visual inspection and UI verification via the MCP TCP bridge.
  - **[`project-bootstrap`](.agents/skills/project-bootstrap/SKILL.md):** Runbook for initializing a new game project from this template.

## OpenGameStack Integration
This project is configured as an **OpenGameStack (OGS)** project. It includes `ogs_stack.json` and `ogs_config.json` files which define the exact environment (like Godot 4.7.2) required to run and build this game.

To get started with OGS:
1. Download the [OGS Launcher](https://github.com/OpenGameStack-Launcher/ogs-launcher).
2. Open the OGS Launcher and click **Add Project** to register this repository.
3. The launcher will read `ogs_stack.json` and automatically download the correct Godot version and any other required tools for your team.

## AI Agent Integration (MCP)
This template integrates the Model Context Protocol (MCP) to allow AI assistants (like Antigravity, Claude Desktop, or Cursor) to directly interact with the running game.

The `McpInteractionServer` is pre-registered as an AutoLoad (`res://autoloads/mcp_interaction_server.gd`). When you run your game in debug mode (`godot --path game`), it exposes a local TCP bridge on `127.0.0.1:9090` (automatically disabled in non-debug release exports and Web builds).

### Option A: Zero-Dependency Python Client (Recommended for Agents)
A lightweight CLI script [`mcp_client.py`](mcp_client.py) is included in the project root. While the game is running, execute:
```powershell
python mcp_client.py ping                        # Verifies McpInteractionServer is reachable
python mcp_client.py screenshot                  # Saves high-res visual snapshot to screenshot.png
python mcp_client.py click 360 640               # Sends click input at coordinates (x, y)
python mcp_client.py key_press ENTER             # Sends key or action press
python mcp_client.py get_scene_tree              # Returns full SceneTree hierarchy as JSON
python mcp_client.py get_ui_elements             # Lists visible UI controls with rects and text
python mcp_client.py get_node_info /root/Node    # Inspects properties, signals, and methods of a node
python mcp_client.py get_property /root/Node name
python mcp_client.py set_property /root/Node visible true
python mcp_client.py get_performance             # Returns FPS, frame times, and orphan node counts
python mcp_client.py eval "return 2 + 2"         # Evaluates runtime GDScript expression
python mcp_client.py raw --file payload.json     # Sends custom MCP JSON payload
```

### Option B: Full Node.js MCP Server Bridge
For assistant integration in Claude Desktop or IDEs:
1. Clone or download the [godot-mcp](https://github.com/tugcantopaloglu/godot-mcp) repository locally.
2. In the `godot-mcp` directory, run `npm install` and `npm run build`.
3. Configure your AI agent configuration (e.g. `claude_desktop_config.json`):
   ```json
   "mcpServers": {
     "godot": {
       "command": "node",
       "args": ["/path/to/godot-mcp/build/index.js", "/path/to/UltimateTicTacToe/game"]
     }
   }
   ```
4. Run your game! Your AI agent can now use the `screenshot` tool to visually inspect the game (which automatically saves a high-res snapshot to `res://agent_screenshot.png`), interact with UI elements, and execute runtime GDScript.

## Cross-Platform Builds & CI/CD
This template includes production-tested GitHub Actions workflows:
- **Continuous Integration (`ci.yml`):** Automatically runs on every Pull Request and push to `main`. Executes Python unit tests, runs a headless Godot asset import pass, and runs the GDScript unit test suite (`res://tests/test_runner.gd`).
- **Android Release (`android_release.yml`):** Automatically triggers on tag push (`v*`). Runs headless tests, validates 16 KiB page size compliance, builds `UltimateTicTacToe.aab` with ProGuard mappings and native debug symbols, signs the bundle when `KEYSTORE_BASE64` is configured, uploads the `UltimateTicTacToe-Android` workflow artifact, and publishes release assets.
- **Google Play Release (`play_release.yml`):** Triggers on tag push (`v*`) or manual `workflow_dispatch` with a selectable `track` (`internal`, `alpha`, `beta`, or `production`, defaulting to `production`). Runs Python and Godot headless tests, exports `UltimateTicTacToe.aab`, verifies 16 KiB native library alignment, uploads the `UltimateTicTacToe-Android` artifact, and signs/deploys `com.AudrainEntertainment.UltimateTicTacToe` to Google Play when `KEYSTORE_BASE64` and `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` secrets are configured (leaving GitHub Release uploads to `android_release.yml`).
- **Web Release (`web_release.yml`):** Automatically builds an HTML5 Web export, attaches a zip archive to GitHub Releases, and supports automated deployment to Itch.io via Butler when `BUTLER_API_KEY`, `ITCH_USERNAME`, and `ITCH_GAME` secrets are configured.
- **GL Compatibility Renderer:** Configured out of the box with `gl_compatibility` (OpenGL ES 3.0 / WebGL 2.0), guaranteeing optimal compatibility across Web/HTML5 exports and Android mobile hardware.

## Git LFS and Starter Assets
This template uses a hybrid approach for binary asset management to guarantee seamless repository instantiation via GitHub's "Use this template" feature:
- **Starter Assets (Committed Directly to Git):** Prepackaged template starter assets in `game/assets/fonts/` and `game/assets/icons/` are committed directly to standard Git history. Because GitHub template instantiation copies repository commits without Git LFS storage objects, keeping starter fonts and icons in Git prevents HTTP 404 pointer errors and allows newly generated repositories to clone, import, and test immediately without special LFS setup.
- **User-Added Binary Assets (Tracked via Git LFS):** User-added binary media (large audio files, 3D models, videos, texture archives, and compiled libraries) are tracked via [Git Large File Storage (LFS)](https://git-lfs.com/) using wildcard rules in `.gitattributes`.

To ensure your new binary assets are tracked correctly:
1. Ensure Git LFS is installed on your machine (`git lfs install`).
2. The provided `.gitattributes` file will automatically handle LFS tracking for standard game asset extensions while preserving starter asset exemptions.


## License
This project uses a split license:
- **Source Code:** Licensed under the [GNU General Public License v3.0 (GPLv3)](LICENSE).
- **Game Assets:** Unless otherwise specified, art, audio, and models in `game/assets/` are licensed under [Creative Commons Attribution-ShareAlike 4.0 (CC BY-SA 4.0)](LICENSE-ASSETS).
