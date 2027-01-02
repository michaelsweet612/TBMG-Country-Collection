"""Automated bug audit: Audit: Spawnmenu & Icons.

Usage:
    python3 .github/scripts/audit_spawnmenu_icons.py [--dry-run] [--log-dir DIR]

Scans the repository for NPC spawnmenu registrations with missing entity classes, missing language labels, missing PNG/live icons, missing ENT.Type, or broken killicons.
- On main push / schedule / workflow_dispatch: opens deduplicated GitHub Issues
  labeled `audit-spawnmenu-icons` with `<!-- finding:<sha1> -->` markers so resolved or
  closed findings are never re-opened.
- Always writes Markdown + JSON reports to the log directory (uploaded as a
  workflow artifact) and appends a summary to `$GITHUB_STEP_SUMMARY` so every
  finding is logged even if issue creation is unavailable or fails.
"""
import pathlib
import re

from _audit_common import (Finding, ROOT, lua_files, rel_posix, run_audit, strip_lua_comments)

AUDIT_SLUG = "spawnmenu-icons"
AUDIT_TITLE = "Audit: Spawnmenu & Icons"
ISSUE_LABEL = "audit-spawnmenu-icons"
LABEL_COLOR = "5319e7"

RULES = {
    "npc-missing-entity": (
        "Spawnmenu NPC references a missing entity class",
        "`list.Set(\"NPC\", ...)` registers a custom class that has no matching folder or file under `lua/entities/`.",
    ),
    "npc-missing-language": (
        "Spawnmenu NPC missing language.Add display name",
        "Without `language.Add(class, name)`, the killfeed and HUD show raw entity class names.",
    ),
    "npc-missing-icon": (
        "Spawnmenu NPC missing icon (neither PNG nor live icon)",
        "Custom NPCs need either `materials/entities/<key>.png` or a live icon entry in `cl_tbmg_live_icons.lua`.",
    ),
    "entity-missing-type": (
        "Scripted entity shared.lua missing ENT.Type",
        "Every scripted entity in `lua/entities/*/shared.lua` must set `ENT.Type`.",
    ),
    "killicon-missing-vmt": (
        "killicon.Add references a missing material",
        "The custom killicon material registered via `killicon.Add` has no matching `.vmt` file under `materials/`.",
    ),
}


def collect_findings():
    ent_dir = ROOT / "lua/entities"
    existing_ents = set()
    if ent_dir.is_dir():
        for p in ent_dir.iterdir():
            existing_ents.add(p.stem if p.is_file() else p.name)
            if p.is_dir() and (p / "shared.lua").is_file():
                sh = strip_lua_comments((p / "shared.lua").read_text(encoding="utf-8", errors="replace"))
                if "ENT.Type" not in sh:
                    yield Finding("entity-missing-type", rel_posix(p / "shared.lua"), 1, f"{p.name}/shared.lua does not define ENT.Type")

    live_icons_path = ROOT / "lua/autorun/client/cl_tbmg_live_icons.lua"
    live_icons = live_icons_path.read_text(encoding="utf-8", errors="replace") if live_icons_path.is_file() else ""

    all_clean = {}
    lang_keys = set()
    for path in lua_files():
        rel = rel_posix(path)
        c = strip_lua_comments(path.read_text(encoding="utf-8", errors="replace"))
        all_clean[rel] = c
        for k in re.findall(r"""\blanguage\.Add\s*\(\s*["']([^"']+)["']""", c):
            lang_keys.add(k)
        for m in re.finditer(r"""\bscripted_ents\.Register\s*\([^,]+,\s*["']([^"']+)["']""", c):
            existing_ents.add(m.group(1))

    for rel, c in sorted(all_clean.items()):
        for m in re.finditer(r"""\blist\.Set\s*\(\s*["']NPC["']\s*,\s*["']([^"']+)["']\s*,\s*\{(.*?)\}\s*\)""", c, re.S):
            key, body = m.group(1), m.group(2)
            cm = re.search(r"""Class\s*=\s*["']([^"']+)["']""", body)
            if not cm:
                continue
            cls = cm.group(1)
            lineno = c[:m.start()].count("\n") + 1
            if not cls.startswith("npc_"):
                if cls not in existing_ents:
                    yield Finding("npc-missing-entity", rel, lineno, f"NPC '{key}' points to missing class '{cls}'")
                if cls not in lang_keys and key not in lang_keys:
                    yield Finding("npc-missing-language", rel, lineno, f"NPC '{key}' ({cls}) has no language.Add() entry")
                has_png = (ROOT / f"materials/entities/{key}.png").is_file() or (ROOT / f"materials/entities/{cls}.png").is_file()
                has_live = (cls in live_icons) or (key in live_icons)
                om = re.search(r"""IconOverride\s*=\s*["']([^"']+)["']""", body)
                if om:
                    ov = om.group(1).lower()
                    ov_stem = pathlib.PurePosixPath(ov).stem
                    has_ov = (ROOT / "materials" / ov).is_file() or (ov_stem in live_icons)
                    if not has_ov:
                        yield Finding("npc-missing-icon", rel, lineno, f"NPC '{key}' IconOverride '{om.group(1)}' does not exist")
                elif not has_png and not has_live:
                    yield Finding("npc-missing-icon", rel, lineno, f"NPC '{key}' ({cls}) has neither PNG icon nor cl_tbmg_live_icons entry")

        # Check killicon.Add custom materials (skip string concatenation prefixes ending in '/')
        for lineno, line in enumerate(c.splitlines(), 1):
            for m in re.finditer(r"""\bkillicon\.Add\s*\(\s*[^,]+,\s*["'](tbmg/[^"']+)["']\s*,""", line):
                mat = m.group(1)
                if mat.endswith("/"):
                    continue
                if not (ROOT / "materials" / f"{mat}.vmt").is_file():
                    yield Finding("killicon-missing-vmt", rel, lineno, f"Missing materials/{mat}.vmt")
            # Also check Icon(class, "name") helper in sh_tbmg_killicons.lua
            if rel.endswith("sh_tbmg_killicons.lua"):
                for m in re.finditer(r"""\bIcon\s*\(\s*[^,]+,\s*["']([^"']+)["']\s*\)""", line):
                    mat = f"tbmg/killicons/{m.group(1)}"
                    if not (ROOT / "materials" / f"{mat}.vmt").is_file():
                        yield Finding("killicon-missing-vmt", rel, lineno, f"Missing materials/{mat}.vmt")


def main():
    return run_audit(AUDIT_SLUG, AUDIT_TITLE, ISSUE_LABEL, LABEL_COLOR, RULES, collect_findings)


if __name__ == "__main__":
    main()
