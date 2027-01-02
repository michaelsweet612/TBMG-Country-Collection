"""Automated bug audit: Audit: Lua Syntax & Balance.

Usage:
    python3 .github/scripts/audit_lua_syntax.py [--dry-run] [--log-dir DIR]

Scans the repository for unbalanced delimiters, unterminated strings/comments, missing time-function parens, inverted math bounds, and invalid Color channels.
- On main push / schedule / workflow_dispatch: opens deduplicated GitHub Issues
  labeled `audit-lua-syntax` with `<!-- finding:<sha1> -->` markers so resolved or
  closed findings are never re-opened.
- Always writes Markdown + JSON reports to the log directory (uploaded as a
  workflow artifact) and appends a summary to `$GITHUB_STEP_SUMMARY` so every
  finding is logged even if issue creation is unavailable or fails.
"""
import re

from _audit_common import (Finding, lua_files, rel_posix, run_audit, strip_lua_comments)

AUDIT_SLUG = "lua-syntax"
AUDIT_TITLE = "Audit: Lua Syntax & Balance"
ISSUE_LABEL = "audit-lua-syntax"
LABEL_COLOR = "d73a4a"

RULES = {
    "unbalanced-delimiters": (
        "Unbalanced brackets or parentheses in Lua",
        "Mismatched `()`, `{}`, or `[]` will fail to parse in Garry's Mod.",
    ),
    "unterminated-literal": (
        "Unterminated string or long comment in Lua",
        "A string literal or `--[[...]]` long comment was opened but never closed.",
    ),
    "missing-time-parens": (
        "Time function used without parentheses",
        "`CurTime`, `RealTime`, `SysTime`, or `FrameTime` appears in arithmetic/comparison without `()`, which errors at runtime.",
    ),
    "inverted-math-bounds": (
        "Inverted math.Clamp or math.random bounds",
        "Lower bound is greater than upper bound (`min > max`), causing unexpected clamping or Lua runtime errors.",
    ),
    "invalid-color-channel": (
        "Out-of-range Color() channel value",
        "`Color(r, g, b, a)` expects integer channels between 0 and 255.",
    ),
}


LUA_TOK_RE = re.compile(
    r"--\[(=*)\[.*?\]\1\]"
    r"|--\[(=*)\["
    r"|/\*.*?\*/"
    r"|/\*"
    r"|(?:--|//)[^\n]*"
    r"|\[(=*)\[.*?\]\3\]"
    r"|\[(=*)\["
    r'|"(?:\\.|[^"\\\n])*"'
    r'|"(?:\\.|[^"\\\n])*'
    r"|'(?:\\.|[^'\\\n])*'"
    r"|'(?:\\.|[^'\\\n])*"
    r"|[(){}\[\]]",
    re.S,
)


def scan_lua_tokens(path, raw):
    """Lex Lua strings/comments at C speed in O(N) time and verify balanced (), {}, []."""
    stack = []
    pairs = {")": "(", "}": "{", "]": "["}
    line = 1
    last_pos = 0
    for m in LUA_TOK_RE.finditer(raw):
        pos = m.start()
        line += raw.count("\n", last_pos, pos)
        last_pos = pos
        tok = m.group(0)
        if len(tok) == 1 and tok in "({[":
            stack.append((tok, line))
        elif len(tok) == 1 and tok in ")}]":
            if not stack or stack[-1][0] != pairs[tok]:
                yield Finding("unbalanced-delimiters", path, line, f"Unexpected closing '{tok}'")
                return
            stack.pop()
        elif tok.startswith("--[") and not tok.endswith("]"):
            yield Finding("unterminated-literal", path, line, "Unterminated Lua long comment --[[")
            return
        elif tok == "/*":
            yield Finding("unterminated-literal", path, line, "Unterminated /* block comment")
            return
        elif tok.startswith("[") and not tok.endswith("]"):
            yield Finding("unterminated-literal", path, line, "Unterminated Lua long string [[...]]")
            return
        elif (tok.startswith('"') and (len(tok) < 2 or not tok.endswith('"'))) or (
            tok.startswith("'") and (len(tok) < 2 or not tok.endswith("'"))
        ):
            yield Finding("unterminated-literal", path, line, f"Unterminated {tok[0]}...{tok[0]} string literal")
            return
    if stack:
        ch, open_line = stack[-1]
        yield Finding("unbalanced-delimiters", path, open_line, f"Unclosed '{ch}' opened at line {open_line}")


def collect_findings():
    for path in lua_files():
        rel = rel_posix(path)
        raw = path.read_text(encoding="utf-8", errors="replace")
        yield from scan_lua_tokens(rel, raw)
        clean = strip_lua_comments(raw)
        for lineno, line in enumerate(clean.splitlines(), 1):
            if re.search(r"\b(CurTime|RealTime|SysTime|FrameTime)\s*[+\-*/<>]", line):
                yield Finding("missing-time-parens", rel, lineno, line.strip())
            for m in re.finditer(r"\bmath\.random\s*\(\s*(-?\d+)\s*,\s*(-?\d+)\s*\)", line):
                if int(m.group(1)) > int(m.group(2)):
                    yield Finding("inverted-math-bounds", rel, lineno, line.strip())
            for m in re.finditer(r"\bmath\.Clamp\s*\(\s*[^,()]+,\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*\)", line):
                if float(m.group(1)) > float(m.group(2)):
                    yield Finding("inverted-math-bounds", rel, lineno, line.strip())
            for m in re.finditer(r"\bColor\s*\(\s*(-?\d+)\s*,\s*(-?\d+)\s*,\s*(-?\d+)\s*(?:,\s*(-?\d+)\s*)?\)", line):
                vals = [int(v) for v in m.groups() if v is not None]
                if any(v < 0 or v > 255 for v in vals):
                    yield Finding("invalid-color-channel", rel, lineno, line.strip())


def main():
    return run_audit(AUDIT_SLUG, AUDIT_TITLE, ISSUE_LABEL, LABEL_COLOR, RULES, collect_findings)


if __name__ == "__main__":
    main()
