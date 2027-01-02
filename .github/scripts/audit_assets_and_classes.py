"""Automated bug audit: Audit: Assets & Entity Classes.

Usage:
    python3 .github/scripts/audit_assets_and_classes.py [--dry-run] [--log-dir DIR]

Scans the repository for missing custom models/materials/sounds referenced in Lua and ents.Create()/Give() calls pointing to nonexistent custom classes.
- On main push / schedule / workflow_dispatch: opens deduplicated GitHub Issues
  labeled `audit-assets-and-classes` with `<!-- finding:<sha1> -->` markers so resolved or
  closed findings are never re-opened.
- Always writes Markdown + JSON reports to the log directory (uploaded as a
  workflow artifact) and appends a summary to `$GITHUB_STEP_SUMMARY` so every
  finding is logged even if issue creation is unavailable or fails.
"""
import pathlib
import re

from _audit_common import (Finding, ROOT, lua_files, rel_posix, run_audit, strip_lua_comments)

AUDIT_SLUG = "assets-and-classes"
AUDIT_TITLE = "Audit: Assets & Entity Classes"
ISSUE_LABEL = "audit-assets-and-classes"
LABEL_COLOR = "1d76db"

RULES = {
    "missing-custom-asset": (
        "Lua references a missing custom model, material, or sound",
        "Missing addon assets cause red `ERROR` models, pink checkerboards, or silent missing-sound console spam.",
    ),
    "missing-entity-class": (
        "ents.Create() references a nonexistent custom entity class",
        "Spawning an unregistered custom entity returns NULL and breaks gameplay logic.",
    ),
    "missing-weapon-class": (
        ":Give() references a nonexistent custom weapon class",
        "Giving an unregistered custom SWEP class fails silently.",
    ),
}

CUSTOM_ASSET_KW = ("tbmg", "mcpd", "grigori", "echidna", "flytrap", "giant_frog", "big_furry", "gobbler", "fire_baba", "deku", "barnacle_")


def collect_findings():
    have = {
        rel_posix(p).lower()
        for folder in ("materials", "models", "sound")
        if (ROOT / folder).is_dir()
        for p in (ROOT / folder).glob("**/*")
        if p.is_file()
    }
    live_icons_f = ROOT / "lua/autorun/client/cl_tbmg_live_icons.lua"
    drawn = live_icons_f.read_text(encoding="utf-8", errors="replace").lower() if live_icons_f.is_file() else ""

    existing_ents = set()
    if (ROOT / "lua/entities").is_dir():
        for p in (ROOT / "lua/entities").iterdir():
            existing_ents.add(p.stem if p.is_file() else p.name)
    existing_weps = set()
    if (ROOT / "lua/weapons").is_dir():
        for p in (ROOT / "lua/weapons").iterdir():
            existing_weps.add(p.stem if p.is_file() else p.name)

    parsed = []
    for path in lua_files():
        rel = rel_posix(path)
        c = strip_lua_comments(path.read_text(encoding="utf-8", errors="replace"))
        parsed.append((rel, c))
        for m in re.findall(r"""scripted_ents\.Register\s*\([^,]+,\s*["']([^"']+)["']""", c):
            existing_ents.add(m)
        for m in re.findall(r"""weapons\.Register\s*\([^,]+,\s*["']([^"']+)["']""", c):
            existing_weps.add(m)

    asset_re = re.compile(r"""["']((?:models|materials|sound|entities)/[^"']+\.(?:mdl|vmt|vtf|png|wav|mp3|ogg))["']""", re.I)

    for rel, c in parsed:
        for lineno, line in enumerate(c.splitlines(), 1):
            for asset in asset_re.findall(line):
                low = asset.lower()
                if not any(kw in low for kw in CUSTOM_ASSET_KW):
                    continue
                if low.startswith("entities/"):
                    stem = pathlib.PurePosixPath(low).stem
                    if re.search(rf"\b{re.escape(stem)}\b", drawn):
                        continue
                candidates = (low, "materials/" + low, "sound/" + low)
                if not any(cand in have for cand in candidates):
                    yield Finding("missing-custom-asset", rel, lineno, asset)

            for cls in re.findall(r"""\bents\.Create\s*\(\s*["']((?:ent_tbmg_|ent_mcpd_|ent_barnacle_|ent_zelda_|ent_angel_|tbmg_)[^"']+)["']""", line):
                if cls not in existing_ents:
                    yield Finding("missing-entity-class", rel, lineno, f"ents.Create('{cls}')")

            for wep in re.findall(r""":Give\s*\(\s*["']((?:weapon_tbmg_|weapon_mcpd_)[^"']+)["']""", line):
                if wep not in existing_weps:
                    yield Finding("missing-weapon-class", rel, lineno, f":Give('{wep}')")


def main():
    return run_audit(AUDIT_SLUG, AUDIT_TITLE, ISSUE_LABEL, LABEL_COLOR, RULES, collect_findings)


if __name__ == "__main__":
    main()
