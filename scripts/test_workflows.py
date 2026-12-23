#!/usr/bin/env python3
"""Unit tests validating GitHub Actions workflow files for common parser pitfalls."""

from __future__ import annotations

import re
import unittest
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parent.parent
WORKFLOWS_DIR = REPO_ROOT / ".github" / "workflows"
EXPECTED_WORKFLOWS = frozenset(
    {
        "ci.yml",
        "android_release.yml",
        "play_release.yml",
        "web_release.yml",
    }
)
PLAY_PACKAGE_NAME = "com.AudrainEntertainment.UltimateTicTacToe"


def _extract_top_level_block(text: str, key: str) -> str:
    """Return the indented body lines of a top-level YAML mapping key."""
    lines = text.splitlines()
    collecting = False
    block_lines: list[str] = []
    header_pattern = re.compile(rf"^{re.escape(key)}\s*:\s*(?:#.*)?$")
    for line in lines:
        if not collecting:
            if header_pattern.match(line):
                collecting = True
            continue
        if line.strip() == "" or line.lstrip().startswith("#"):
            block_lines.append(line)
            continue
        if line[0].isspace():
            block_lines.append(line)
        else:
            break
    return "\n".join(block_lines)


class WorkflowValidationTests(unittest.TestCase):
    def test_workflows_exist_and_have_no_utf8_bom(self) -> None:
        workflows = sorted(WORKFLOWS_DIR.glob("*.yml"))
        workflow_names = {wf.name for wf in workflows}
        missing = sorted(EXPECTED_WORKFLOWS - workflow_names)
        self.assertEqual(
            missing,
            [],
            f"Missing expected workflow files: {', '.join(missing)}",
        )
        for wf in workflows:
            raw = wf.read_bytes()
            self.assertFalse(
                raw.startswith(b"\xef\xbb\xbf"),
                f"{wf.name} must not contain a UTF-8 BOM",
            )

    def test_workflows_do_not_reference_secrets_context_in_if_conditionals(self) -> None:
        # GitHub Actions rejects workflows that reference `secrets.*` directly in `if:` expressions.
        if_secrets_pattern = re.compile(r"^\s*if\s*:.*\bsecrets\.", re.MULTILINE)
        for wf in sorted(WORKFLOWS_DIR.glob("*.yml")):
            text = wf.read_text(encoding="utf-8")
            match = if_secrets_pattern.search(text)
            self.assertIsNone(
                match,
                f"{wf.name} references `secrets.` inside an `if:` expression "
                "(bind to `env:` first and check `env.<VAR> != ''`).",
            )

    def test_play_release_workflow_permissions_and_env_bindings(self) -> None:
        play_wf = WORKFLOWS_DIR / "play_release.yml"
        self.assertTrue(play_wf.is_file(), "play_release.yml must exist.")
        text = play_wf.read_text(encoding="utf-8")

        permissions_block = _extract_top_level_block(text, "permissions")
        self.assertRegex(
            permissions_block,
            r"(?m)^\s+contents:\s*read\s*$",
            "play_release.yml permissions must declare `contents: read`.",
        )
        self.assertNotRegex(
            text,
            r"(?m)^\s*contents:\s*write\b",
            "play_release.yml must not elevate permissions to `contents: write`.",
        )

        env_block = _extract_top_level_block(text, "env")
        self.assertRegex(
            env_block,
            r"(?m)^\s+KEYSTORE_BASE64:\s*\$\{\{\s*secrets\.KEYSTORE_BASE64\s*\}\}\s*$",
            "play_release.yml must bind KEYSTORE_BASE64 in top-level env:.",
        )
        self.assertRegex(
            env_block,
            r"(?m)^\s+GOOGLE_PLAY_SERVICE_ACCOUNT_JSON:\s*\$\{\{\s*secrets\.GOOGLE_PLAY_SERVICE_ACCOUNT_JSON\s*\}\}\s*$",
            "play_release.yml must bind GOOGLE_PLAY_SERVICE_ACCOUNT_JSON in top-level env:.",
        )

    def test_play_release_workflow_package_and_ownership(self) -> None:
        play_wf = WORKFLOWS_DIR / "play_release.yml"
        self.assertTrue(play_wf.is_file(), "play_release.yml must exist.")
        text = play_wf.read_text(encoding="utf-8")

        self.assertRegex(
            text,
            rf"(?m)^\s+packageName:\s*{re.escape(PLAY_PACKAGE_NAME)}\s*$",
            f"play_release.yml must target exact mixed-case packageName `{PLAY_PACKAGE_NAME}`.",
        )
        self.assertNotIn(
            "softprops/action-gh-release",
            text,
            "play_release.yml must not upload GitHub Release assets (owned by android_release.yml).",
        )
        self.assertIn(
            "UltimateTicTacToe.aab",
            text,
            "play_release.yml must export UltimateTicTacToe.aab.",
        )
        self.assertIn(
            "name: UltimateTicTacToe-Android",
            text,
            "play_release.yml must upload the UltimateTicTacToe-Android artifact.",
        )
        self.assertIn(
            "if: env.KEYSTORE_BASE64 != ''",
            text,
            "play_release.yml must guard signing with env.KEYSTORE_BASE64.",
        )
        self.assertIn(
            "if: env.GOOGLE_PLAY_SERVICE_ACCOUNT_JSON != '' && env.KEYSTORE_BASE64 != ''",
            text,
            "play_release.yml must guard Google Play upload with env secret checks.",
        )


if __name__ == "__main__":
    unittest.main()
