"""Automated bug audit: Audit: Creature & Trap Safety.

Usage:
    python3 .github/scripts/audit_creature_safety.py [--dry-run] [--log-dir DIR]

Scans the repository for trapped-player NWBools missing from PrePlayerDraw or CanGrabPlayer, missing PlayerDeath/SilentDeath/Spawn/Disconnect cleanup hooks, and cam/render push-pop imbalances.
- On main push / schedule / workflow_dispatch: opens deduplicated GitHub Issues
  labeled `audit-creature-safety` with `<!-- finding:<sha1> -->` markers so resolved or
  closed findings are never re-opened.
- Always writes Markdown + JSON reports to the log directory (uploaded as a
  workflow artifact) and appends a summary to `$GITHUB_STEP_SUMMARY` so every
  finding is logged even if issue creation is unavailable or fails.
"""
import collections
import re

from _audit_common import (Finding, ROOT, lua_files, rel_posix, run_audit, strip_lua_comments)

AUDIT_SLUG = "creature-safety"
AUDIT_TITLE = "Audit: Creature & Trap Safety"
ISSUE_LABEL = "audit-creature-safety"
LABEL_COLOR = "b60205"

RULES = {
    "trap-missing-preplayerdraw": (
        "Trapped-player NWBool missing from PrePlayerDraw avatar-hide guard",
        "Without hiding the trapped local player in `cl_barnacle_giant.lua` (`PrePlayerDraw`), players can see their own avatar glitching while eaten.",
    ),
    "trap-missing-cangrab": (
        "Trapped-player NWBool missing from CanGrabPlayer double-grab guard",
        "Without checking every trapped flag in `sv_barnacle_giant.lua` (`CanGrabPlayer`), multiple creatures can simultaneously grab the same player.",
    ),
    "trap-missing-cleanup-hook": (
        "Trapped-player system missing death/spawn/disconnect cleanup hook",
        "Every creature trap NWBool must clean up on `PlayerDeath`, `PlayerSilentDeath`, `PlayerSpawn`, and `PlayerDisconnected` so players never get stuck invisible or frozen.",
    ),
    "render-stack-imbalance": (
        "Unbalanced cam.Start*/End* or render.Push*/Pop* stack",
        "Mismatched 3D2D/3D/2D camera or render-target push/pop calls corrupt Garry's Mod rendering for the rest of the frame.",
    ),
}

TRAP_SET_RE = re.compile(r"""SetNW2?Bool\s*\(\s*["']((?:TBMG_|BG_)[^"']*(?:Trapped|Grabbed|Swallowed))["']""")
STACK_PAIRS = (
    (r"\bcam\.Start3D2D\s*\(", r"\bcam\.End3D2D\s*\(", "cam.Start3D2D/End3D2D"),
    (r"\bcam\.Start3D\s*\(", r"\bcam\.End3D\s*\(", "cam.Start3D/End3D"),
    (r"\bcam\.Start2D\s*\(", r"\bcam\.End2D\s*\(", "cam.Start2D/End2D"),
    (r"\bcam\.PushModelMatrix\s*\(", r"\bcam\.PopModelMatrix\s*\(", "cam.Push/PopModelMatrix"),
    (r"\brender\.PushRenderTarget\s*\(", r"\brender\.PopRenderTarget\s*\(", "render.Push/PopRenderTarget"),
)


def collect_findings():
    cl_bg_path = ROOT / "lua/autorun/client/cl_barnacle_giant.lua"
    sv_bg_path = ROOT / "lua/autorun/server/sv_barnacle_giant.lua"
    cl_bg = strip_lua_comments(cl_bg_path.read_text(encoding="utf-8", errors="replace")) if cl_bg_path.is_file() else ""
    sv_bg = strip_lua_comments(sv_bg_path.read_text(encoding="utf-8", errors="replace")) if sv_bg_path.is_file() else ""

    flag_files = collections.defaultdict(list)
    for path in lua_files():
        rel = rel_posix(path)
        clean = strip_lua_comments(path.read_text(encoding="utf-8", errors="replace"))

        for start_re, end_re, label in STACK_PAIRS:
            s_cnt = len(re.findall(start_re, clean))
            e_cnt = len(re.findall(end_re, clean))
            if s_cnt != e_cnt:
                yield Finding("render-stack-imbalance", rel, 1, f"{label}: start={s_cnt}, end={e_cnt}")

        for m in TRAP_SET_RE.finditer(clean):
            flag_files[m.group(1)].append((rel, clean))

    for flag, entries in sorted(flag_files.items()):
        primary_rel = entries[0][0]
        if flag not in cl_bg:
            yield Finding("trap-missing-preplayerdraw", "lua/autorun/client/cl_barnacle_giant.lua", 299, f"NWBool '{flag}' (set in {primary_rel}) is not checked in PrePlayerDraw")
        if flag not in sv_bg:
            yield Finding("trap-missing-cangrab", "lua/autorun/server/sv_barnacle_giant.lua", 273, f"NWBool '{flag}' (set in {primary_rel}) is not checked in CanGrabPlayer")

        combined = "\n".join(c for _, c in entries)
        for req_hook in ("PlayerDeath", "PlayerSilentDeath", "PlayerSpawn", "PlayerDisconnected"):
            if f'"{req_hook}"' not in combined and f"'{req_hook}'" not in combined:
                yield Finding("trap-missing-cleanup-hook", primary_rel, 1, f"Trap flag '{flag}' has no '{req_hook}' cleanup hook")


def main():
    return run_audit(AUDIT_SLUG, AUDIT_TITLE, ISSUE_LABEL, LABEL_COLOR, RULES, collect_findings)


if __name__ == "__main__":
    main()
