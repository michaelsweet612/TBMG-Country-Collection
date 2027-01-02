"""Automated bug audit: Audit: Timers & Nil Safety.

Usage:
    python3 .github/scripts/audit_timer_and_nil.py [--dry-run] [--log-dir DIR]

Scans the repository for unsafe timer callbacks touching self without IsValid(self) and immediate nil-dereferences on GetPhysicsObject(), GetConVar(), and GetOwner().
- On main push / schedule / workflow_dispatch: opens deduplicated GitHub Issues
  labeled `audit-timer-and-nil` with `<!-- finding:<sha1> -->` markers so resolved or
  closed findings are never re-opened.
- Always writes Markdown + JSON reports to the log directory (uploaded as a
  workflow artifact) and appends a summary to `$GITHUB_STEP_SUMMARY` so every
  finding is logged even if issue creation is unavailable or fails.
"""
import re

from _audit_common import (Finding, lua_files, rel_posix, run_audit, strip_lua_comments)

AUDIT_SLUG = "timer-and-nil"
AUDIT_TITLE = "Audit: Timers & Nil Safety"
ISSUE_LABEL = "audit-timer-and-nil"
LABEL_COLOR = "fef2c0"

RULES = {
    "unsafe-timer-self": (
        "Timer callback uses self without IsValid(self)",
        "If the entity or weapon is removed before the timer fires, accessing `self` without an `IsValid(self)` guard throws a Lua error.",
    ),
    "unchecked-physics-object": (
        "Unchecked GetPhysicsObject() dereference",
        "`ent:GetPhysicsObject()` can return NULL on invalid or non-physics models; bind to a local and check `IsValid(phys)` first.",
    ),
    "unchecked-convar": (
        "Unchecked GetConVar() dereference",
        "`GetConVar(name)` returns nil if the ConVar does not exist yet; guard with `local cv = GetConVar(...) if cv then ... end`.",
    ),
    "unchecked-owner": (
        "Unchecked self:GetOwner() dereference",
        "`self:GetOwner()` can be NULL when a weapon is dropped or an entity loses its owner; verify `IsValid(owner)` first.",
    ),
}

BLOCK_TOKEN_RE = re.compile(r"\b(function|if|for|while|repeat|end|until)\b")


def extract_callback_body(lines, start_idx, after_header):
    depth = 1
    parts = [after_header]

    def step(s, d):
        for tok in BLOCK_TOKEN_RE.findall(s):
            if tok in ("function", "if", "for", "while", "repeat"):
                d += 1
            elif tok in ("end", "until"):
                d -= 1
                if d <= 0:
                    return d
        return d

    depth = step(after_header, depth)
    j = start_idx
    while depth > 0 and j + 1 < len(lines) and (j - start_idx) < 120:
        j += 1
        parts.append(lines[j])
        depth = step(lines[j], depth)
    return "\n".join(parts)


def collect_findings():
    for path in lua_files():
        rel = rel_posix(path)
        clean = strip_lua_comments(path.read_text(encoding="utf-8", errors="replace"))
        lines = clean.splitlines()
        for idx, line in enumerate(lines):
            lineno = idx + 1
            m = re.search(r"\btimer\.(?:Simple|Create)\s*\([^)]*function\s*\([^)]*\)", line)
            if m:
                body = extract_callback_body(lines, idx, line[m.end():])
                if re.search(r"\bself\s*[:.]", body) and not re.search(r"\bIsValid\s*\(\s*self\s*\)", body):
                    yield Finding("unsafe-timer-self", rel, lineno, line.strip())

            if re.search(r":GetPhysicsObject\s*\(\s*\)\s*:", line):
                yield Finding("unchecked-physics-object", rel, lineno, line.strip())

            if re.search(r"""GetConVar\s*\(\s*["'][^"']+["']\s*\)\s*:""", line):
                # Allow safe inline guard: (GetConVar("x") and GetConVar("x"):GetBool())
                if not re.search(r"""GetConVar\s*\([^)]+\)\s+and\s+GetConVar\s*\([^)]+\)\s*:""", line):
                    yield Finding("unchecked-convar", rel, lineno, line.strip())

            if re.search(r"\bself:GetOwner\s*\(\s*\)\s*:", line) and "IsValid" not in line:
                prev = lines[idx - 1] if idx > 0 else ""
                if "IsValid(self:GetOwner())" not in prev:
                    yield Finding("unchecked-owner", rel, lineno, line.strip())


def main():
    return run_audit(AUDIT_SLUG, AUDIT_TITLE, ISSUE_LABEL, LABEL_COLOR, RULES, collect_findings)


if __name__ == "__main__":
    main()
