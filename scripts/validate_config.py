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
    for section in ("version", "project", "salesforce", "git", "jira", "workflow"):
        if section not in cfg:
            errors.append(f"sdlc.config.json missing top-level section: '{section}'")
    mode = cfg.get("project", {}).get("mode")
    if mode not in ("brownfield", "greenfield"):
        errors.append(f"sdlc.config.json project.mode must be 'brownfield' or 'greenfield', got: {mode!r}")
    cov = cfg.get("salesforce", {}).get("minimumCodeCoverage", -1)
    if not isinstance(cov, int) or not (0 <= cov <= 100):
        errors.append(f"sdlc.config.json salesforce.minimumCodeCoverage must be 0..100, got: {cov!r}")
    if "pipeline" in cfg:
        check_pipeline(cfg, errors)


TEST_LEVELS = ("NoTestRun", "RunSpecifiedTests", "RunLocalTests", "RunAllTestsInOrg")
DATE_TOKENS = ("date", "dateIso", "time", "year", "month", "day")


def _lowercase_for(cfg: dict) -> bool:
    p = cfg.get("pipeline") or {}
    v = p["lowercaseBranchNames"] if "lowercaseBranchNames" in p else (cfg.get("git") or {}).get("lowercaseBranchNames")
    return v is not False


def _release_stage_tokens(stages: list, i: int) -> dict[str, str]:
    """Mirrors releaseStageTokens() in pipeline.js: tokens that are fixed for a release stage."""
    s = stages[i]
    prev = stages[i - 1] if i > 0 and isinstance(stages[i - 1], dict) else {}
    source_branch = str((s.get("promoteVia") or {}).get("cherryPickFrom") or prev.get("branch") or "").strip()
    source_stage = next(
        (o for o in stages if isinstance(o, dict) and str(o.get("branch") or "").strip() == source_branch), None
    )
    name = str(s.get("name") or "").strip()
    return {
        "target": name,
        "stage": name,
        "targetBranch": str(s.get("branch") or "").strip(),
        "orgAlias": str(s.get("orgAlias") or "").strip(),
        "source": str(source_stage.get("name")).strip() if source_stage else source_branch,
        "sourceBranch": source_branch,
    }


def _sanitize_segment(value: str, lowercase: bool) -> str:
    out = str(value or "").strip()
    out = re.sub(r"\s+", "-", out)
    out = re.sub(r"[~^:?*\[\\@{}\x00-\x1f]+", "-", out)
    out = re.sub(r"\.{2,}", ".", out)
    out = re.sub(r"/+", "/", out)
    out = re.sub(r"-+", "-", out)
    out = re.sub(r"^[-./]+|[-./]+$", "", out)
    return out.lower() if lowercase else out


def _release_prefix(template: str, tokens: dict[str, str], lowercase: bool) -> str:
    """Mirrors computeReleasePrefix() in pipeline.js."""
    filled = re.sub(r"\{([a-zA-Z0-9_]+)\}", lambda m: tokens.get(m.group(1), m.group(0)), template)
    raw, sep, rest = filled.partition("{")
    prefix = "/".join(seg for seg in (_sanitize_segment(x, lowercase) for x in raw.split("/")) if seg)
    if not prefix:
        return prefix
    if raw.endswith("/"):
        return prefix + "/"
    nxt = re.match(r"([a-zA-Z0-9_]+)\}", rest) if sep else None
    trailing = re.sub(r"-+", "-", re.sub(r"\.{2,}", ".", (re.search(r"[-.]+$", raw) or [""])[0]))
    if trailing and nxt and nxt.group(1) in DATE_TOKENS:
        prefix += trailing
    return prefix


def check_pipeline(cfg: dict, errors: list[str]) -> None:
    """Mirrors validatePipeline() in mcp-servers/git-mcp/pipeline.js."""
    p = cfg.get("pipeline")
    if not isinstance(p, dict):
        errors.append("pipeline must be an object")
        return
    if not str(p.get("baseBranch", "")).strip():
        errors.append("pipeline.baseBranch is required")
    stages = p.get("stages")
    if not isinstance(stages, list) or not stages:
        errors.append("pipeline.stages must be a non-empty array")
        return
    protected = {str(a).lower() for a in cfg.get("salesforce", {}).get("protectedOrgAliases", [])}
    names: set[str] = set()
    branches: set[str] = set()
    for i, s in enumerate(stages):
        label = f"pipeline.stages[{i}]"
        if not isinstance(s, dict) or not str(s.get("name", "")).strip() or not str(s.get("branch", "")).strip():
            errors.append(f"{label} needs a name and a branch")
            continue
        if s["name"] in names:
            errors.append(f"duplicate stage name '{s['name']}'")
        if s["branch"] in branches:
            errors.append(f"duplicate stage branch '{s['branch']}'")
        names.add(s["name"])
        branches.add(s["branch"])
        org = str(s.get("orgAlias", "") or "").strip()
        if org and org.lower() in protected:
            errors.append(f"{label}.orgAlias '{org}' is listed in salesforce.protectedOrgAliases")
        if s.get("requireDeploy") is True and not org:
            errors.append(f"{label}.requireDeploy is true but no orgAlias is set")
        if "testLevel" in s:
            if s["testLevel"] not in TEST_LEVELS:
                errors.append(f"{label}.testLevel must be one of {', '.join(TEST_LEVELS)}")
            elif not org:
                errors.append(f"{label}.testLevel is set but no orgAlias is set (tests need an org)")
        via = s.get("promoteVia")
        if via is not None:
            vtype = (via or {}).get("type", "pr")
            if vtype not in ("pr", "release"):
                errors.append(f"{label}.promoteVia.type must be 'pr' or 'release'")
            if vtype == "release" and i == 0 and not via.get("cherryPickFrom"):
                errors.append(f"{label}.promoteVia.cherryPickFrom is required for the first stage")
            tpl = via.get("branchTemplate")
            if vtype == "release" and tpl is not None and not re.match(r"^[^{]+/", str(tpl)):
                errors.append(f"{label}.promoteVia.branchTemplate must start with a fixed prefix folder, e.g. 'release/'")
    # Release branches are matched to their stage by the fixed prefix (stage tokens filled in), so
    # prefixes must not overlap.
    lowercase = _lowercase_for(cfg)
    prefixes: list[tuple[str, str]] = []
    for i, s in enumerate(stages):
        if not isinstance(s, dict) or (s.get("promoteVia") or {}).get("type") != "release":
            continue
        tpl = str(s["promoteVia"].get("branchTemplate") or "release/{targetBranch}-{date}-{time}")
        prefix = _release_prefix(tpl, _release_stage_tokens(stages, i), lowercase)
        clash = next((o for o in prefixes if o[1].startswith(prefix) or prefix.startswith(o[1])), None)
        if clash:
            errors.append(
                f"pipeline.stages[{i}].promoteVia.branchTemplate prefix '{prefix}' overlaps stage '{clash[0]}' ('{clash[1]}'); "
                f"give each release stage its own prefix, e.g. 'release/{s.get('branch')}/'"
            )
        prefixes.append((str(s.get("name")), prefix))
    ft = p.get("featureTarget")
    if ft is not None:
        match = next((s for s in stages if isinstance(s, dict) and ft in (s.get("name"), s.get("branch"))), None)
        if match is None:
            errors.append(f"pipeline.featureTarget '{ft}' does not match any stage")
        elif (match.get("promoteVia") or {}).get("type", "pr") == "release":
            errors.append(f"pipeline.featureTarget '{ft}' is a release stage; feature branches cannot PR into it")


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
