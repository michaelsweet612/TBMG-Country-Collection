"""Automated bug audit: Audit: Client/Server Realms.

Usage:
    python3 .github/scripts/audit_realm_leaks.py [--dry-run] [--log-dir DIR]

Scans the repository for server-only APIs in client files, client-only rendering/HUD APIs in server files, and client-side :Health() calls.
- On main push / schedule / workflow_dispatch: opens deduplicated GitHub Issues
  labeled `audit-realm-leaks` with `<!-- finding:<sha1> -->` markers so resolved or
  closed findings are never re-opened.
- Always writes Markdown + JSON reports to the log directory (uploaded as a
  workflow artifact) and appends a summary to `$GITHUB_STEP_SUMMARY` so every
  finding is logged even if issue creation is unavailable or fails.
"""
import re

from _audit_common import (Finding, lua_files, rel_posix, run_audit, strip_lua_comments)

AUDIT_SLUG = "realm-leaks"
AUDIT_TITLE = "Audit: Client/Server Realms"
ISSUE_LABEL = "audit-realm-leaks"
LABEL_COLOR = "fbca04"

RULES = {
    "client-api-in-server": (
        "Client-only API called in server Lua file",
        "Functions like `surface.*`, `draw.*`, `vgui.*`, `cam.*`, `render.*`, `LocalPlayer`, `ScrW`, `ScrH`, and `language.Add` do not exist on dedicated servers.",
    ),
    "server-api-in-client": (
        "Server-only API called in client Lua file",
        "Functions like `util.AddNetworkString`, `AddCSLuaFile`, `net.Broadcast`, `net.Send`, and `resource.AddFile` only exist on the server.",
    ),
    "client-health-call": (
        "Client Lua calls :Health()",
        "Calling `:Health()` directly on client entities can desync or error on non-player entities; use networked values or guard carefully.",
    ),
}

SV_ONLY_RE = re.compile(
    r"\b(util\.AddNetworkString|AddCSLuaFile|net\.Broadcast|net\.Send|net\.SendOmit|net\.SendPAS|net\.SendPVS|resource\.AddFile|resource\.AddSingleFile|resource\.AddWorkshop)\s*\("
)
CL_ONLY_RE = re.compile(
    r"\b(surface\.\w+|draw\.\w+|vgui\.\w+|cam\.Start\w*|render\.\w+|LocalPlayer|ScrW|ScrH|chat\.AddText|killicon\.Add\w*|language\.Add)\s*\("
)


def collect_findings():
    for path in lua_files():
        rel = rel_posix(path)
        is_cl = path.name == "cl_init.lua" or path.name.startswith("cl_") or "/client/" in rel
        is_sv = (path.name == "init.lua" or path.name.startswith("sv_") or "/server/" in rel) and not is_cl
        if not (is_cl or is_sv):
            continue
        clean = strip_lua_comments(path.read_text(encoding="utf-8", errors="replace"))
        for lineno, line in enumerate(clean.splitlines(), 1):
            if is_cl:
                if ":Health()" in line:
                    yield Finding("client-health-call", rel, lineno, line.strip())
                m = SV_ONLY_RE.search(line)
                if m:
                    yield Finding("server-api-in-client", rel, lineno, f"{m.group(1)} | {line.strip()}")
            elif is_sv:
                m = CL_ONLY_RE.search(line)
                if m:
                    yield Finding("client-api-in-server", rel, lineno, f"{m.group(1)} | {line.strip()}")


def main():
    return run_audit(AUDIT_SLUG, AUDIT_TITLE, ISSUE_LABEL, LABEL_COLOR, RULES, collect_findings)


if __name__ == "__main__":
    main()
