"""Automated bug audit: Audit: Models & Bone Rigs.

Usage:
    python3 .github/scripts/audit_models_and_bones.py [--dry-run] [--log-dir DIR]

Scans the repository for incomplete compiled Source model triads (.mdl/.vvd/.dx90.vtx), corrupt MDL headers, and broken or cyclic bone parent tables.
- On main push / schedule / workflow_dispatch: opens deduplicated GitHub Issues
  labeled `audit-models-and-bones` with `<!-- finding:<sha1> -->` markers so resolved or
  closed findings are never re-opened.
- Always writes Markdown + JSON reports to the log directory (uploaded as a
  workflow artifact) and appends a summary to `$GITHUB_STEP_SUMMARY` so every
  finding is logged even if issue creation is unavailable or fails.
"""
import pathlib
import re

from _audit_common import (Finding, ROOT, rel_posix, run_audit, strip_lua_comments)

AUDIT_SLUG = "models-and-bones"
AUDIT_TITLE = "Audit: Models & Bone Rigs"
ISSUE_LABEL = "audit-models-and-bones"
LABEL_COLOR = "0075ca"

RULES = {
    "mdl-bad-header": (
        "Corrupt or empty Source .mdl file",
        "Compiled Source `.mdl` files must begin with the 4-byte `IDST` header.",
    ),
    "mdl-missing-companion": (
        "Compiled .mdl missing .vvd or .dx90.vtx companion file",
        "Source models require matching `.mdl`, `.vvd`, and `.dx90.vtx` files or they render invisibly / crash in Garry's Mod.",
    ),
    "mdl-orphan-companion": (
        "Orphan .vvd or .dx90.vtx without matching .mdl",
        "Leftover model geometry files with no matching `.mdl` waste addon space.",
    ),
    "bone-table-invalid": (
        "Broken bone rig table (missing parent, duplicate bone, or cycle)",
        "Procedural rig files (`sh_*_bones.lua`) must define unique bone names with valid acyclic parent chains.",
    ),
}


def collect_findings():
    models_dir = ROOT / "models"
    if models_dir.is_dir():
        for mdl in sorted(models_dir.glob("**/*.mdl")):
            rel = rel_posix(mdl)
            data = mdl.read_bytes()
            if len(data) < 16 or data[:4] != b"IDST":
                yield Finding("mdl-bad-header", rel, 0, f"Invalid MDL header (size={len(data)}, magic={data[:4]!r})")
            stem = mdl.with_suffix("")
            for ext in (".vvd", ".dx90.vtx"):
                comp = pathlib.Path(str(stem) + ext)
                if not comp.is_file() or comp.stat().st_size == 0:
                    yield Finding("mdl-missing-companion", rel, 0, f"Missing or empty companion file: {rel_posix(comp)}")

        for ext in ("*.vvd", "*.dx90.vtx"):
            for comp in sorted(models_dir.glob(f"**/{ext}")):
                name = comp.name
                base = name[:-9] if name.endswith(".dx90.vtx") else name[:-4]
                if not (comp.parent / (base + ".mdl")).is_file():
                    yield Finding("mdl-orphan-companion", rel_posix(comp), 0, f"No matching {base}.mdl found")

    for bone_file in sorted(ROOT.glob("lua/**/*bone*.lua")):
        rel = rel_posix(bone_file)
        clean = strip_lua_comments(bone_file.read_text(encoding="utf-8", errors="replace"))
        bones = {}
        for lineno, line in enumerate(clean.splitlines(), 1):
            m = re.search(r"""\{\s*["']([^"']+)["']\s*,\s*["']([^"']*)["']\s*,""", line)
            if not m:
                continue
            bname, parent = m.group(1), m.group(2)
            if bname in bones:
                yield Finding("bone-table-invalid", rel, lineno, f"Duplicate bone '{bname}' (first at line {bones[bname][1]})")
            else:
                bones[bname] = (parent, lineno)
        for bname, (parent, lineno) in bones.items():
            if parent and parent not in bones:
                yield Finding("bone-table-invalid", rel, lineno, f"Bone '{bname}' references unknown parent '{parent}'")
                continue
            seen = {bname}
            cur = parent
            while cur:
                if cur in seen:
                    yield Finding("bone-table-invalid", rel, lineno, f"Cyclic bone parent chain involving '{bname}'")
                    break
                seen.add(cur)
                cur = bones[cur][0] if cur in bones else ""


def main():
    return run_audit(AUDIT_SLUG, AUDIT_TITLE, ISSUE_LABEL, LABEL_COLOR, RULES, collect_findings)


if __name__ == "__main__":
    main()
