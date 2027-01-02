"""Automated bug audit: Audit: GMA & Workshop Packaging.

Usage:
    python3 .github/scripts/audit_gma_packaging.py [--dry-run] [--log-dir DIR]

Scans the repository for invalid addon.json schema, files rejected by Steam Workshop GMA allowlist, and uppercase characters in game asset paths.
- On main push / schedule / workflow_dispatch: opens deduplicated GitHub Issues
  labeled `audit-gma-packaging` with `<!-- finding:<sha1> -->` markers so resolved or
  closed findings are never re-opened.
- Always writes Markdown + JSON reports to the log directory (uploaded as a
  workflow artifact) and appends a summary to `$GITHUB_STEP_SUMMARY` so every
  finding is logged even if issue creation is unavailable or fails.
"""
import json
import re
import subprocess

from _audit_common import (Finding, ROOT, rel_posix, run_audit)

AUDIT_SLUG = "gma-packaging"
AUDIT_TITLE = "Audit: GMA & Workshop Packaging"
ISSUE_LABEL = "audit-gma-packaging"
LABEL_COLOR = "0e8a16"

RULES = {
    "addon-json-invalid": (
        "Invalid or incomplete addon.json",
        "`addon.json` must be valid JSON with required `title`, `type`, and at most 2 valid Garry's Mod Workshop `tags`.",
    ),
    "gma-disallowed-file": (
        "Tracked game file violates Steam Workshop GMA allowlist",
        "`gmad` / GM Publisher rejects files outside the allowed Workshop extensions and paths, breaking release packaging.",
    ),
    "uppercase-asset-path": (
        "Uppercase characters in game asset path",
        "Source Engine Linux servers and Workshop `.gma` archives require lowercase filenames in `materials/`, `models/`, `sound/`, and `maps/`.",
    ),
}

KEEP_DIRS = ("lua", "maps", "materials", "models", "sound", "gamemodes", "resource", "particles", "scenes", "scripts")
GMA_ALLOWED = re.compile(
    r"^(addon\.json|lua/.*\.lua|maps/[^/]*\.(bsp|nav|ain)|maps/thumb/[^/]*\.png|materials/.*\.(vmt|vtf|png|jpg)"
    r"|models/.*\.(mdl|vtx|phy|ani|vvd)|sound/.*\.(wav|mp3|ogg)|gamemodes/[^/]+/[^/]+\.txt"
    r"|resource/.*|particles/.*\.pcf|scenes/.*\.vcd|scripts/.*)$"
)
VALID_TYPES = {"ServerContent", "gamemode", "map", "weapon", "vehicle", "npc", "tool", "effects", "model", "entity"}
VALID_TAGS = {"fun", "roleplay", "scenic", "movie", "realism", "cartoon", "water", "comic", "build"}


def collect_findings():
    addon_path = ROOT / "addon.json"
    if not addon_path.is_file():
        yield Finding("addon-json-invalid", "addon.json", 0, "addon.json is missing")
    else:
        try:
            data = json.loads(addon_path.read_text(encoding="utf-8"))
            if not isinstance(data, dict):
                yield Finding("addon-json-invalid", "addon.json", 1, "addon.json root must be a JSON object")
            else:
                if not data.get("title"):
                    yield Finding("addon-json-invalid", "addon.json", 1, "addon.json missing 'title'")
                if data.get("type") not in VALID_TYPES:
                    yield Finding("addon-json-invalid", "addon.json", 1, f"Invalid addon.json type: {data.get('type')!r}")
                tags = data.get("tags")
                if not isinstance(tags, list) or not (1 <= len(tags) <= 2):
                    yield Finding("addon-json-invalid", "addon.json", 1, f"addon.json 'tags' must have 1-2 entries, got {tags!r}")
                elif any(t not in VALID_TAGS for t in tags):
                    yield Finding("addon-json-invalid", "addon.json", 1, f"Invalid Workshop tag in {tags!r}")
        except ValueError as exc:
            yield Finding("addon-json-invalid", "addon.json", 1, f"JSON parse error: {exc}")

    res = subprocess.run(["git", "ls-files", "-z"], cwd=ROOT, capture_output=True)
    if res.returncode == 0:
        tracked = [f for f in res.stdout.decode("utf-8", errors="replace").split("\0") if f]
    else:
        tracked = [rel_posix(p) for p in ROOT.rglob("*") if p.is_file() and ".git" not in p.parts]

    for f in sorted(tracked):
        top = f.split("/")[0]
        if f == "addon.json" or top in KEEP_DIRS:
            if not GMA_ALLOWED.match(f):
                yield Finding("gma-disallowed-file", f, 0, f"Rejected by GMA allowlist: {f}")
            if top in ("materials", "models", "sound", "maps") and f != f.lower():
                yield Finding("uppercase-asset-path", f, 0, f"Uppercase path breaks Linux/Workshop GMA loading: {f}")


def main():
    return run_audit(AUDIT_SLUG, AUDIT_TITLE, ISSUE_LABEL, LABEL_COLOR, RULES, collect_findings)


if __name__ == "__main__":
    main()
