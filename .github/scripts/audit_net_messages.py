"""Automated bug audit: Audit: Net Messages.

Usage:
    python3 .github/scripts/audit_net_messages.py [--dry-run] [--log-dir DIR]

Scans the repository for unregistered net strings, unbalanced net.Start/Send pairs, orphan network strings, and invalid net integer bit widths.
- On main push / schedule / workflow_dispatch: opens deduplicated GitHub Issues
  labeled `audit-net-messages` with `<!-- finding:<sha1> -->` markers so resolved or
  closed findings are never re-opened.
- Always writes Markdown + JSON reports to the log directory (uploaded as a
  workflow artifact) and appends a summary to `$GITHUB_STEP_SUMMARY` so every
  finding is logged even if issue creation is unavailable or fails.
"""
import collections
import re

from _audit_common import (Finding, lua_files, rel_posix, run_audit, strip_lua_comments)

AUDIT_SLUG = "net-messages"
AUDIT_TITLE = "Audit: Net Messages"
ISSUE_LABEL = "audit-net-messages"
LABEL_COLOR = "e99695"

RULES = {
    "net-missing-add": (
        "net.Start uses an unregistered network string",
        "Calling `net.Start` without a matching `util.AddNetworkString` throws a runtime error in Garry's Mod.",
    ),
    "net-unclosed-start": (
        "Unbalanced net.Start / net.Send count",
        "Every `net.Start` must be paired with `net.Send`, `net.Broadcast`, `net.SendToServer`, `net.SendOmit`, `net.SendPAS`, or `net.SendPVS`.",
    ),
    "net-orphan-add": (
        "Network string registered but never sent or received",
        "Unused `util.AddNetworkString` consumes slots in GMod's global 4096 network string pool.",
    ),
    "net-bad-bits": (
        "Invalid bit width in net.WriteInt/UInt or net.ReadInt/UInt",
        "GMod `net.WriteInt`/`net.WriteUInt`/`net.ReadInt`/`net.ReadUInt` require a bit count between 1 and 32.",
    ),
}


def collect_findings():
    adds = {}
    starts = collections.defaultdict(list)
    recvs = collections.defaultdict(list)

    for path in lua_files():
        rel = rel_posix(path)
        clean = strip_lua_comments(path.read_text(encoding="utf-8", errors="replace"))
        lines = clean.splitlines()

        start_count = len(re.findall(r"\bnet\.Start\s*\(", clean))
        send_count = len(re.findall(r"\bnet\.(?:Send|SendToServer|SendOmit|SendPAS|SendPVS|Broadcast)\s*\(", clean))
        if start_count != send_count:
            yield Finding("net-unclosed-start", rel, 1, f"net.Start count ({start_count}) != net.Send*/Broadcast count ({send_count})")

        for lineno, line in enumerate(lines, 1):
            for msg in re.findall(r"""\butil\.AddNetworkString\s*\(\s*["']([^"']+)["']""", line):
                adds.setdefault(msg, (rel, lineno))
            # Support both direct net.Start("Msg") and ternary net.Start(cond and "A" or "B")
            for m in re.finditer(r"\bnet\.Start\s*\(([^)]+)\)", line):
                expr = m.group(1)
                for msg in re.findall(r"""["']([^"']+)["']""", expr):
                    starts[msg].append((rel, lineno, line.strip()))
            for msg in re.findall(r"""\bnet\.Receive\s*\(\s*["']([^"']+)["']""", line):
                recvs[msg].append((rel, lineno))
            # Validate literal bit widths in net.ReadInt(bits) / net.WriteInt(val, bits)
            for m in re.finditer(r"\bnet\.ReadU?Int\s*\(\s*(-?\d+)\s*\)", line):
                bits = int(m.group(1))
                if bits < 1 or bits > 32:
                    yield Finding("net-bad-bits", rel, lineno, line.strip())
            for m in re.finditer(r"\bnet\.WriteU?Int\s*\((.+)\)", line):
                # Extract the final top-level comma argument inside this Write*Int call
                inner = m.group(1)
                depth = 0
                last_comma = -1
                end_pos = len(inner)
                for idx, ch in enumerate(inner):
                    if ch == "(":
                        depth += 1
                    elif ch == ")":
                        if depth == 0:
                            end_pos = idx
                            break
                        depth -= 1
                    elif ch == "," and depth == 0:
                        last_comma = idx
                if last_comma != -1:
                    bits_str = inner[last_comma + 1:end_pos].strip()
                    if re.fullmatch(r"-?\d+", bits_str):
                        bits = int(bits_str)
                        if bits < 1 or bits > 32:
                            yield Finding("net-bad-bits", rel, lineno, line.strip())

    for msg, locs in sorted(starts.items()):
        if msg not in adds:
            rel, lineno, text = locs[0]
            yield Finding("net-missing-add", rel, lineno, f"net message '{msg}' started without util.AddNetworkString | {text}")

    for msg, (rel, lineno) in sorted(adds.items()):
        if msg not in starts and msg not in recvs:
            yield Finding("net-orphan-add", rel, lineno, f"util.AddNetworkString('{msg}') is never sent or received")


def main():
    return run_audit(AUDIT_SLUG, AUDIT_TITLE, ISSUE_LABEL, LABEL_COLOR, RULES, collect_findings)


if __name__ == "__main__":
    main()
