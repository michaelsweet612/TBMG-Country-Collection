"""Automated bug audit: Audit: Docs & Workflows.

Usage:
    python3 .github/scripts/audit_docs_and_workflows.py [--dry-run] [--log-dir DIR]

Scans the repository for workflow YAML/SHA-pinning/timeout issues, broken relative links in top-level Markdown docs, and hostile creatures missing from MCPD Police/Civilians/Terminal registries.
- On main push / schedule / workflow_dispatch: opens deduplicated GitHub Issues
  labeled `audit-docs-and-workflows` with `<!-- finding:<sha1> -->` markers so resolved or
  closed findings are never re-opened.
- Always writes Markdown + JSON reports to the log directory (uploaded as a
  workflow artifact) and appends a summary to `$GITHUB_STEP_SUMMARY` so every
  finding is logged even if issue creation is unavailable or fails.
"""
import re

from _audit_common import (Finding, ROOT, rel_posix, run_audit, strip_lua_comments)

AUDIT_SLUG = "docs-and-workflows"
AUDIT_TITLE = "Audit: Docs & Workflows"
ISSUE_LABEL = "audit-docs-and-workflows"
LABEL_COLOR = "c5def5"

RULES = {
    "workflow-invalid": (
        "GitHub Actions workflow syntax or structure issue",
        "Workflow YAML files must parse cleanly without tabs and define `on:`, `permissions:`, and `jobs:`.",
    ),
    "workflow-unpinned-action": (
        "GitHub Actions step uses unpinned action reference",
        "Pin third-party and official actions to a full 40-character commit SHA for supply-chain safety.",
    ),
    "workflow-missing-timeout": (
        "GitHub Actions job missing timeout-minutes",
        "Jobs without `timeout-minutes` can hang for up to 6 hours on stalled runners.",
    ),
    "broken-doc-link": (
        "Broken relative link in Markdown documentation",
        "A Markdown link points to a local file that does not exist in the repository.",
    ),
    "creature-missing-ai-registry": (
        "Hostile creature missing from MCPD Police, Civilians, or Terminal registry",
        "Hostile creatures registered in `sh_tbmg_killicons.lua` should also be known to MCPD Police, Civilians, and the MCPD Command Terminal.",
    ),
}

SHA_PIN_RE = re.compile(r"^[^@\s]+@[0-9a-f]{40}$")
FRIENDLY_EXEMPT = {"ent_tbmg_angel", "ent_tbmg_angel_police", "ent_tbmg_juniper", "ent_tbmg_furry", "ent_tbmg_normal_plant", "ent_tbmg_the_g"}


def collect_findings():
    # 1. Validate GitHub Actions workflows
    wf_dir = ROOT / ".github/workflows"
    if wf_dir.is_dir():
        try:
            import yaml
        except ImportError:
            yaml = None
        for wf in sorted([*wf_dir.glob("*.yml"), *wf_dir.glob("*.yaml")]):
            rel = rel_posix(wf)
            raw = wf.read_text(encoding="utf-8", errors="replace")
            lines = raw.splitlines()
            for lineno, ln in enumerate(lines, 1):
                if "\t" in ln:
                    yield Finding("workflow-invalid", rel, lineno, "Tab character in YAML indentation")
                m = re.match(r"^\s*-?\s*uses:\s*([^\s#]+)", ln)
                if m:
                    ref = m.group(1).strip("'\"")
                    if not ref.startswith("./") and not ref.startswith("docker://") and not SHA_PIN_RE.match(ref):
                        yield Finding("workflow-unpinned-action", rel, lineno, f"Unpinned action: {ref}")
            if "timeout-minutes:" not in raw:
                yield Finding("workflow-missing-timeout", rel, 1, "No timeout-minutes set in workflow jobs")
            if "permissions:" not in raw:
                yield Finding("workflow-invalid", rel, 1, "Missing explicit top-level or job permissions block")
            if yaml is not None:
                try:
                    parsed = yaml.safe_load(raw)
                    if not isinstance(parsed, dict) or "jobs" not in parsed:
                        yield Finding("workflow-invalid", rel, 1, "YAML root missing 'jobs'")
                except Exception as exc:
                    yield Finding("workflow-invalid", rel, 1, f"YAML parse error: {exc}")

    # 2. Check broken relative links in top-level Markdown files (README.md, CHANGELOG.md, etc.)
    for md in sorted(ROOT.glob("*.md")):
        rel = rel_posix(md)
        txt = md.read_text(encoding="utf-8", errors="replace")
        for lineno, ln in enumerate(txt.splitlines(), 1):
            for target in re.findall(r"\]\(([^)\s#]+)", ln):
                if target.startswith(("http://", "https://", "mailto:", "#")):
                    continue
                if not (md.parent / target).exists() and not (ROOT / target).exists():
                    yield Finding("broken-doc-link", rel, lineno, f"Broken link target: {target}")

    # 3. Verify hostile creatures from sh_tbmg_killicons.lua are integrated across Police/Civilians/Terminal
    kill_f = ROOT / "lua/autorun/sh_tbmg_killicons.lua"
    pol_f = ROOT / "lua/autorun/server/sv_mcpd_police.lua"
    civ_f = ROOT / "lua/autorun/server/sv_tbmg_civilians.lua"
    trm_f = ROOT / "lua/autorun/server/sv_mcpd_terminal.lua"
    if all(f.is_file() for f in (kill_f, pol_f, civ_f, trm_f)):
        kill_txt = strip_lua_comments(kill_f.read_text(encoding="utf-8", errors="replace"))
        pol_txt = pol_f.read_text(encoding="utf-8", errors="replace")
        civ_txt = civ_f.read_text(encoding="utf-8", errors="replace")
        trm_txt = trm_f.read_text(encoding="utf-8", errors="replace")
        m = re.search(r"for\s+_,\s*class\s+in\s+ipairs\s*\(\s*\{(.*?)\}\s*\)\s*do\s*Icon\s*\(\s*class\s*,\s*[\"']bite[\"']\s*\)", kill_txt, re.S)
        if m:
            for cls in re.findall(r"""["'](ent_[^"']+)["']""", m.group(1)):
                if cls in FRIENDLY_EXEMPT:
                    continue
                missing = []
                if cls not in pol_txt:
                    missing.append("sv_mcpd_police.lua")
                if cls not in civ_txt:
                    missing.append("sv_tbmg_civilians.lua")
                if cls not in trm_txt:
                    missing.append("sv_mcpd_terminal.lua")
                if missing:
                    yield Finding("creature-missing-ai-registry", "lua/autorun/sh_tbmg_killicons.lua", 28, f"Hostile creature '{cls}' missing from: {', '.join(missing)}")


def main():
    return run_audit(AUDIT_SLUG, AUDIT_TITLE, ISSUE_LABEL, LABEL_COLOR, RULES, collect_findings)


if __name__ == "__main__":
    main()
