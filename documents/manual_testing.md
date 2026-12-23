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
