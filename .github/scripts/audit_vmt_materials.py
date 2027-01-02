"""Automated bug audit: Audit: VMT & Textures.

Usage:
    python3 .github/scripts/audit_vmt_materials.py [--dry-run] [--log-dir DIR]

Scans the repository for malformed VMT files, unbalanced braces, invalid shaders, bad path syntax, and missing custom VTF textures.
- On main push / schedule / workflow_dispatch: opens deduplicated GitHub Issues
  labeled `audit-vmt-materials` with `<!-- finding:<sha1> -->` markers so resolved or
  closed findings are never re-opened.
- Always writes Markdown + JSON reports to the log directory (uploaded as a
  workflow artifact) and appends a summary to `$GITHUB_STEP_SUMMARY` so every
  finding is logged even if issue creation is unavailable or fails.
"""
import re

from _audit_common import (Finding, ROOT, rel_posix, run_audit)

AUDIT_SLUG = "vmt-materials"
AUDIT_TITLE = "Audit: VMT & Textures"
ISSUE_LABEL = "audit-vmt-materials"
LABEL_COLOR = "bfdadc"

RULES = {
    "vmt-unbalanced-braces": (
        "Unbalanced braces in VMT material",
        "Unmatched `{` or `}` causes Source to fail parsing the material and render pink/black checkerboards.",
    ),
    "vmt-missing-shader": (
        "VMT material missing shader header",
        "Every `.vmt` file must declare a Source shader (e.g. `VertexLitGeneric`, `UnlitGeneric`, `LightmappedGeneric`) before `{`.",
    ),
    "vmt-missing-vtf": (
        "Custom VMT references a missing VTF texture",
        "A `$basetexture`, `$bumpmap`, or `$detail` path pointing into addon materials has no matching `.vtf` file.",
    ),
    "vmt-bad-texture-path": (
        "Malformed texture path in VMT",
        "VMT texture paths should use forward slashes and omit the `.vtf` file extension.",
    ),
}

CUSTOM_PREFIXES = ("tbmg", "mcpd", "echidna", "flytrap", "frog", "furry", "juniper", "barnacle", "zelda", "grigori")
TEX_KEY_RE = re.compile(r"""^\s*["']?(\$basetexture2?|\$bumpmap2?|\$detail|\$envmapmask)["']?\s+["']?([^"'\s}]+)["']?""", re.I)


def collect_findings():
    mat_dir = ROOT / "materials"
    if not mat_dir.is_dir():
        return
    for vmt in sorted(mat_dir.glob("**/*.vmt")):
        rel = rel_posix(vmt)
        raw = vmt.read_text(encoding="utf-8", errors="replace")
        lines = raw.splitlines()
        clean_lines = [re.sub(r"//.*", "", ln) for ln in lines]
        clean = "\n".join(clean_lines)

        if clean.count("{") != clean.count("}") or clean.count("{") == 0:
            yield Finding("vmt-unbalanced-braces", rel, 1, f"Brace counts: '{{'={clean.count('{')}, '}}'={clean.count('}')}")

        first_token = clean.strip()
        if not first_token or first_token.startswith("{"):
            yield Finding("vmt-missing-shader", rel, 1, "No shader name found before opening '{'")

        for lineno, ln in enumerate(clean_lines, 1):
            m = TEX_KEY_RE.match(ln)
            if not m:
                continue
            key, val = m.group(1), m.group(2)
            if "\\" in val or val.lower().endswith(".vtf"):
                yield Finding("vmt-bad-texture-path", rel, lineno, f"{key} {val}")
            norm = val.replace("\\", "/").lower()
            if norm.endswith(".vtf"):
                norm = norm[:-4]
            if any(p in norm for p in CUSTOM_PREFIXES):
                if not (mat_dir / f"{norm}.vtf").is_file():
                    yield Finding("vmt-missing-vtf", rel, lineno, f"{key} points to missing materials/{norm}.vtf")


def main():
    return run_audit(AUDIT_SLUG, AUDIT_TITLE, ISSUE_LABEL, LABEL_COLOR, RULES, collect_findings)


if __name__ == "__main__":
    main()
