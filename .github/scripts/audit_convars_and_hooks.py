"""Automated bug audit: Audit: ConVars & Hooks.

Usage:
    python3 .github/scripts/audit_convars_and_hooks.py [--dry-run] [--log-dir DIR]

Scans the repository for conflicting ConVar defaults, undefined custom GetConVar names, duplicate hook.Add pairs, and malformed hook.Remove calls.
- On main push / schedule / workflow_dispatch: opens deduplicated GitHub Issues
  labeled `audit-convars-and-hooks` with `<!-- finding:<sha1> -->` markers so resolved or
  closed findings are never re-opened.
- Always writes Markdown + JSON reports to the log directory (uploaded as a
  workflow artifact) and appends a summary to `$GITHUB_STEP_SUMMARY` so every
  finding is logged even if issue creation is unavailable or fails.
"""
import collections
import re

from _audit_common import (Finding, lua_files, rel_posix, run_audit, strip_lua_comments)

AUDIT_SLUG = "convars-and-hooks"
AUDIT_TITLE = "Audit: ConVars & Hooks"
ISSUE_LABEL = "audit-convars-and-hooks"
LABEL_COLOR = "d4c5f9"

RULES = {
    "convar-conflict": (
        "Conflicting CreateConVar default values",
        "The same ConVar is created in multiple places with different default values, making behavior depend on load order.",
    ),
    "convar-undefined": (
        "Custom ConVar read via GetConVar() but never created",
        "An addon-prefixed ConVar is queried with `GetConVar` without a matching `CreateConVar` or `CreateClientConVar`.",
    ),
    "duplicate-hook": (
        "Duplicate hook.Add(event, identifier) registration",
        "Registering the same `(event, identifier)` twice causes the second callback to silently overwrite the first.",
    ),
    "malformed-hook-remove": (
        "hook.Remove called with only one argument",
        "`hook.Remove(eventName, identifier)` requires both arguments; omitting the identifier does nothing.",
    ),
}


def collect_findings():
    convars = collections.defaultdict(list)
    convar_reads = collections.defaultdict(list)
    hooks = collections.defaultdict(list)

    for path in lua_files():
        rel = rel_posix(path)
        clean = strip_lua_comments(path.read_text(encoding="utf-8", errors="replace"))
        for lineno, line in enumerate(clean.splitlines(), 1):
            for m in re.finditer(r"""\bCreate(?:Client)?ConVar\s*\(\s*["']([^"']+)["']\s*,\s*["']([^"']*)["']""", line):
                convars[m.group(1)].append((m.group(2), rel, lineno, line.strip()))
            for m in re.finditer(r"""\bGetConVar\s*\(\s*["']((?:tbmg|mcpd|barnacle|hydra|grigori)_[^"']+)["']""", line):
                convar_reads[m.group(1)].append((rel, lineno, line.strip()))
            for m in re.finditer(r"""\bhook\.Add\s*\(\s*["'](\w+)["']\s*,\s*["']([^"']+)["']\s*,""", line):
                hooks[(m.group(1), m.group(2))].append((rel, lineno, line.strip()))
            if re.search(r"\bhook\.Remove\s*\(\s*[^,)]+\s*\)", line):
                yield Finding("malformed-hook-remove", rel, lineno, line.strip())

    for name, defs in sorted(convars.items()):
        defaults = {d[0] for d in defs}
        if len(defaults) > 1:
            _, rel, lineno, text = defs[1]
            yield Finding("convar-conflict", rel, lineno, f"ConVar '{name}' has conflicting defaults {sorted(defaults)} (first at {defs[0][1]}:{defs[0][2]})")

    for name, locs in sorted(convar_reads.items()):
        if name.startswith("tbmg_bg_"):
            continue
        if name not in convars:
            rel, lineno, text = locs[0]
            yield Finding("convar-undefined", rel, lineno, f"GetConVar('{name}') has no CreateConVar definition | {text}")

    for (ev, hid), locs in sorted(hooks.items()):
        if len(locs) > 1:
            for rel, lineno, text in locs[1:]:
                yield Finding("duplicate-hook", rel, lineno, f"hook.Add('{ev}', '{hid}') overwrites {locs[0][0]}:{locs[0][1]}")


def main():
    return run_audit(AUDIT_SLUG, AUDIT_TITLE, ISSUE_LABEL, LABEL_COLOR, RULES, collect_findings)


if __name__ == "__main__":
    main()
