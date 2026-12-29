#!/usr/bin/env python3
"""
Zero-dependency validator for Salesforce Agentic SDLC workspace (Python 3.11–3.15+).
Checks:
  1. sdlc.config.json structure and required fields
  2. All .github/skills/*/SKILL.md files have valid YAML frontmatter (name + description)
  3. All .vscode/*.json and config/presets/*.json parse cleanly
  4. Basic secret-pattern scan across tracked/workspace config files (never prints secret values)
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

SECRET_PATTERNS = [
    ("Atlassian API Token", re.compile(r"ATATT[A-Za-z0-9_\-=]{20,}")),
    ("GitHub Token", re.compile(r"\b(ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}\b|github_pat_[A-Za-z0-9_]{20,}")),
    ("GitLab Token", re.compile(r"\bglpat-[A-Za-z0-9_\-]{16,}\b")),
    ("AWS Access Key", re.compile(r"\bAKIA[0-9A-Z]{16}\b")),
    ("Private Key Block", re.compile(r"-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----")),
]

IGNORED_DIRS = {".git", "node_modules", ".sf", ".sfdx", ".sdlc"}
IGNORED_FILES = {".env", ".env.local"}


def check_json_files(errors: list[str]) -> None:
    targets = [
        ROOT / "sdlc.config.json",
        ROOT / "sdlc.config.schema.json",
        *sorted((ROOT / ".vscode").glob("*.json")),
        *sorted((ROOT / "config" / "presets").glob("*.json")),
    ]
    for path in targets:
        if not path.exists():
            errors.append(f"Missing JSON file: {path.relative_to(ROOT)}")
            continue
        try:
            json.loads(path.read_text(encoding="utf-8"))
        except json.JSONDecodeError as exc:
            errors.append(f"Invalid JSON in {path.relative_to(ROOT)}: {exc}")


def check_config_semantics(errors: list[str]) -> None:
    cfg_path = ROOT / "sdlc.config.json"
    if not cfg_path.exists():
        return
    cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
    for section in ("version", "project", "salesforce", "git", "jira", "workflow", "security"):
        if section not in cfg:
            errors.append(f"sdlc.config.json missing top-level section: '{section}'")
    mode = cfg.get("project", {}).get("mode")
    if mode not in ("brownfield", "greenfield"):
        errors.append(f"sdlc.config.json project.mode must be 'brownfield' or 'greenfield', got: {mode!r}")
    cov = cfg.get("salesforce", {}).get("minimumCodeCoverage", -1)
    if not isinstance(cov, int) or not (0 <= cov <= 100):
        errors.append(f"sdlc.config.json salesforce.minimumCodeCoverage must be 0..100, got: {cov!r}")
    if cfg.get("git", {}).get("allowForcePush") is True:
        errors.append("Policy warning: git.allowForcePush should remain false.")


def check_skills(errors: list[str]) -> int:
    skills_dir = ROOT / ".github" / "skills"
    if not skills_dir.exists():
        errors.append("Missing .github/skills directory")
        return 0
    count = 0
    for skill_dir in sorted(p for p in skills_dir.iterdir() if p.is_dir()):
        skill_md = skill_dir / "SKILL.md"
        if not skill_md.exists():
            errors.append(f"Skill missing SKILL.md: {skill_dir.relative_to(ROOT)}")
            continue
        text = skill_md.read_text(encoding="utf-8")
        m = re.match(r"^---\r?\n(.*?)\r?\n---", text, re.DOTALL)
        if not m:
            errors.append(f"Missing YAML frontmatter: {skill_md.relative_to(ROOT)}")
            continue
        fm = m.group(1)
        name_match = re.search(r"^name:\s*(.+)$", fm, re.MULTILINE)
        desc_match = re.search(r"^description:\s*(.+)$", fm, re.MULTILINE)
        if not name_match or not desc_match:
            errors.append(f"Frontmatter missing name/description: {skill_md.relative_to(ROOT)}")
            continue
        name = name_match.group(1).strip()
        if name != skill_dir.name:
            errors.append(f"Skill name '{name}' does not match folder '{skill_dir.name}'")
        count += 1
    return count


def scan_secrets(errors: list[str]) -> None:
    for path in ROOT.rglob("*"):
        if not path.is_file():
            continue
        if any(part in IGNORED_DIRS for part in path.parts):
            continue
        if path.name in IGNORED_FILES:
            continue
        if path.suffix.lower() not in {".json", ".md", ".js", ".ps1", ".py", ".yaml", ".yml", ".example"}:
            continue
        try:
            content = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            continue
        for label, pattern in SECRET_PATTERNS:
            if pattern.search(content):
                errors.append(f"Potential secret ({label}) detected in {path.relative_to(ROOT)}")


def main() -> int:
    errors: list[str] = []
    check_json_files(errors)
    check_config_semantics(errors)
    skill_count = check_skills(errors)
    scan_secrets(errors)

    print(f"Validated workspace: {ROOT}")
    print(f"Skills validated: {skill_count}")
    if errors:
        print(f"FAILED with {len(errors)} error(s):")
        for e in errors:
            print(f"  - {e}")
        return 1
    print("PASS: All configs, JSON files, SKILL.md frontmatter, and secret checks passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
