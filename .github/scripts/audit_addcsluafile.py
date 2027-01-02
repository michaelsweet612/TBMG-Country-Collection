"""Automated bug audit: Audit: AddCSLuaFile Coverage.

Usage:
    python3 .github/scripts/audit_addcsluafile.py [--dry-run] [--log-dir DIR]

Scans the repository for missing AddCSLuaFile() calls in entities, weapons, and shared autorun scripts that break multiplayer client downloads.
- On main push / schedule / workflow_dispatch: opens deduplicated GitHub Issues
  labeled `audit-addcsluafile` with `<!-- finding:<sha1> -->` markers so resolved or
  closed findings are never re-opened.
- Always writes Markdown + JSON reports to the log directory (uploaded as a
  workflow artifact) and appends a summary to `$GITHUB_STEP_SUMMARY` so every
  finding is logged even if issue creation is unavailable or fails.
"""
import re

from _audit_common import (Finding, ROOT, rel_posix, run_audit, strip_lua_comments)

AUDIT_SLUG = "addcsluafile"
AUDIT_TITLE = "Audit: AddCSLuaFile Coverage"
ISSUE_LABEL = "audit-addcsluafile"
LABEL_COLOR = "f9d0c4"

RULES = {
    "missing-addcsluafile-cl-init": (
        "Entity or weapon init.lua missing AddCSLuaFile(\"cl_init.lua\")",
        "When `cl_init.lua` exists alongside `init.lua`, `init.lua` must send it to multiplayer clients via `AddCSLuaFile(\"cl_init.lua\")`.",
    ),
    "missing-addcsluafile-shared": (
        "Entity or weapon init.lua missing AddCSLuaFile(\"shared.lua\")",
        "When `shared.lua` exists alongside `init.lua`, `init.lua` must call `AddCSLuaFile(\"shared.lua\")` so multiplayer clients receive shared code.",
    ),
    "missing-addcsluafile-autorun": (
        "Shared autorun script missing AddCSLuaFile()",
        "Files directly in `lua/autorun/` should call `AddCSLuaFile()` on `SERVER` so clients receive them on multiplayer servers.",
    ),
    "early-return-before-addcsluafile": (
        "Shared autorun exits on server before calling AddCSLuaFile()",
        "`if not CLIENT then return end` appears before `AddCSLuaFile()`, preventing the server from ever sending the file to clients.",
    ),
}


def collect_findings():
    for base in ("lua/entities", "lua/weapons"):
        folder = ROOT / base
        if not folder.is_dir():
            continue
        for ent_dir in sorted(folder.iterdir()):
            if not ent_dir.is_dir():
                continue
            init_f = ent_dir / "init.lua"
            if not init_f.is_file():
                continue
            rel = rel_posix(init_f)
            clean = strip_lua_comments(init_f.read_text(encoding="utf-8", errors="replace"))
            if (ent_dir / "cl_init.lua").is_file():
                if not re.search(r"""AddCSLuaFile\s*\(\s*["']cl_init\.lua["']""", clean):
                    yield Finding("missing-addcsluafile-cl-init", rel, 1, "cl_init.lua exists but init.lua does not call AddCSLuaFile('cl_init.lua')")
            if (ent_dir / "shared.lua").is_file():
                if not re.search(r"""AddCSLuaFile\s*\(\s*["']shared\.lua["']""", clean):
                    yield Finding("missing-addcsluafile-shared", rel, 1, "shared.lua exists but init.lua does not call AddCSLuaFile('shared.lua')")

    autorun_dir = ROOT / "lua/autorun"
    if autorun_dir.is_dir():
        for path in sorted(autorun_dir.glob("*.lua")):
            rel = rel_posix(path)
            clean = strip_lua_comments(path.read_text(encoding="utf-8", errors="replace"))
            add_match = re.search(r"\bAddCSLuaFile\s*\(", clean)
            if not add_match:
                yield Finding("missing-addcsluafile-autorun", rel, 1, f"{path.name} has no AddCSLuaFile() call")
                continue
            early = re.search(r"\bif\s+not\s+CLIENT\s+then\s+return\s+end\b", clean)
            if early and early.start() < add_match.start():
                lineno = clean[:early.start()].count("\n") + 1
                yield Finding("early-return-before-addcsluafile", rel, lineno, "if not CLIENT then return end runs before AddCSLuaFile()")


def main():
    return run_audit(AUDIT_SLUG, AUDIT_TITLE, ISSUE_LABEL, LABEL_COLOR, RULES, collect_findings)


if __name__ == "__main__":
    main()
