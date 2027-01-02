"""Automated bug audit: Audit: DataTables & NW Vars.

Usage:
    python3 .github/scripts/audit_dt_and_nwvars.py [--dry-run] [--log-dir DIR]

Scans the repository for NetworkVar type+slot collisions, duplicate DataTable names, NW key case mismatches, and misspelled trapped/swallowed NWBool keys.
- On main push / schedule / workflow_dispatch: opens deduplicated GitHub Issues
  labeled `audit-dt-and-nwvars` with `<!-- finding:<sha1> -->` markers so resolved or
  closed findings are never re-opened.
- Always writes Markdown + JSON reports to the log directory (uploaded as a
  workflow artifact) and appends a summary to `$GITHUB_STEP_SUMMARY` so every
  finding is logged even if issue creation is unavailable or fails.
"""
import collections
import re

from _audit_common import (Finding, lua_files, rel_posix, run_audit, strip_lua_comments)

AUDIT_SLUG = "dt-and-nwvars"
AUDIT_TITLE = "Audit: DataTables & NW Vars"
ISSUE_LABEL = "audit-dt-and-nwvars"
LABEL_COLOR = "c2e0c6"

RULES = {
    "dt-slot-collision": (
        "DataTable NetworkVar slot collision",
        "Two `self:NetworkVar` declarations share the same `(type, slot)` in `SetupDataTables`, causing one to overwrite the other.",
    ),
    "dt-duplicate-name": (
        "Duplicate DataTable NetworkVar name",
        "Two `self:NetworkVar` declarations define the same accessor name in the same entity or weapon.",
    ),
    "nw-case-mismatch": (
        "Networked variable key capitalization mismatch",
        "GMod `GetNW*`/`SetNW*` keys are case-sensitive; inconsistent capitalization causes silent state bugs.",
    ),
    "nw-trap-typo": (
        "Trapped/swallowed NWBool key read but never set",
        "A creature trapped/grabbed/swallowed NWBool is queried via `GetNWBool` but never written with `SetNWBool` anywhere (usually a typo).",
    ),
}

TRAP_KEY_RE = re.compile(r"^(?:TBMG_|BG_|Barnacle|MCPD_).*(?:Trap|Grab|Swallow|Eaten|Digest|Devour)", re.I)


def collect_findings():
    nw_cases = collections.defaultdict(lambda: collections.defaultdict(list))
    nw_sets = set()
    nw_gets = collections.defaultdict(list)

    for path in lua_files():
        rel = rel_posix(path)
        clean = strip_lua_comments(path.read_text(encoding="utf-8", errors="replace"))
        lines = clean.splitlines()

        seen_slots = {}
        seen_names = {}
        for lineno, line in enumerate(lines, 1):
            for m in re.finditer(r"""self:NetworkVar\s*\(\s*["'](\w+)["']\s*,\s*(\d+)\s*,\s*["'](\w+)["']""", line):
                dtype, slot, name = m.group(1), int(m.group(2)), m.group(3)
                key = (dtype, slot)
                if key in seen_slots:
                    prev_name, prev_line = seen_slots[key]
                    yield Finding("dt-slot-collision", rel, lineno, f"NetworkVar({dtype}, {slot}, {name}) collides with {prev_name} at line {prev_line}")
                else:
                    seen_slots[key] = (name, lineno)
                if name in seen_names:
                    yield Finding("dt-duplicate-name", rel, lineno, f"Duplicate NetworkVar name '{name}' (first at line {seen_names[name]})")
                else:
                    seen_names[name] = lineno

            for m in re.finditer(r"""SetNW2?(?:Bool|Int|Float|String|Entity|Vector|Angle|Var)\s*\(\s*["']([^"']+)["']""", line):
                k = m.group(1)
                nw_sets.add(k)
                nw_cases[k.lower()][k].append((rel, lineno))

            for m in re.finditer(r"""GetNW2?(?:Bool|Int|Float|String|Entity|Vector|Angle|Var)\s*\(\s*["']([^"']+)["']""", line):
                k = m.group(1)
                nw_gets[k].append((rel, lineno, line.strip()))
                nw_cases[k.lower()][k].append((rel, lineno))

    for low, variants in sorted(nw_cases.items()):
        if len(variants) > 1:
            names = sorted(variants.keys())
            first_rel, first_line = variants[names[0]][0]
            yield Finding("nw-case-mismatch", first_rel, first_line, f"Conflicting NW key spellings: {', '.join(names)}")

    for k, locs in sorted(nw_gets.items()):
        if k not in nw_sets and TRAP_KEY_RE.search(k):
            for rel, lineno, text in locs:
                yield Finding("nw-trap-typo", rel, lineno, f"NW key '{k}' is never SetNW anywhere | {text}")


def main():
    return run_audit(AUDIT_SLUG, AUDIT_TITLE, ISSUE_LABEL, LABEL_COLOR, RULES, collect_findings)


if __name__ == "__main__":
    main()
