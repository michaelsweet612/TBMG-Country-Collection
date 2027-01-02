"""Automated bug audit: Audit: Python Tooling.

Usage:
    python3 .github/scripts/audit_python_tools.py [--dry-run] [--log-dir DIR]

Scans the repository for Python syntax errors, duplicate top-level definitions, duplicate dict keys, mutable default arguments, and unreachable code in tools/ and .github/scripts/.
- On main push / schedule / workflow_dispatch: opens deduplicated GitHub Issues
  labeled `audit-python-tools` with `<!-- finding:<sha1> -->` markers so resolved or
  closed findings are never re-opened.
- Always writes Markdown + JSON reports to the log directory (uploaded as a
  workflow artifact) and appends a summary to `$GITHUB_STEP_SUMMARY` so every
  finding is logged even if issue creation is unavailable or fails.
"""
import ast

from _audit_common import (Finding, ROOT, rel_posix, run_audit)

AUDIT_SLUG = "python-tools"
AUDIT_TITLE = "Audit: Python Tooling"
ISSUE_LABEL = "audit-python-tools"
LABEL_COLOR = "006b75"

RULES = {
    "py-syntax-error": (
        "Python syntax error",
        "The script cannot be parsed or executed by Python 3.",
    ),
    "py-duplicate-def": (
        "Duplicate top-level function or class definition",
        "Redefining the same top-level function or class silently shadows the earlier definition.",
    ),
    "py-duplicate-dict-key": (
        "Duplicate literal key in Python dictionary",
        "Repeating a constant dictionary key silently overwrites the first value.",
    ),
    "py-mutable-default": (
        "Mutable default argument in Python function",
        "Using `[]`, `{}`, or `set()` as a default argument shares state across calls.",
    ),
    "py-unreachable-code": (
        "Unreachable code after return/raise/break/continue",
        "Statements placed immediately after an unconditional jump in the same block never execute.",
    ),
}


def check_block_unreachable(stmts, rel):
    terminators = (ast.Return, ast.Raise, ast.Break, ast.Continue)
    for idx, stmt in enumerate(stmts[:-1]):
        if isinstance(stmt, terminators):
            nxt = stmts[idx + 1]
            yield Finding("py-unreachable-code", rel, nxt.lineno, f"Unreachable statement after {type(stmt).__name__.lower()} on line {stmt.lineno}")
            break
    for stmt in stmts:
        for attr in ("body", "orelse", "finalbody"):
            sub = getattr(stmt, attr, None)
            if isinstance(sub, list) and sub:
                yield from check_block_unreachable(sub, rel)
        if isinstance(stmt, ast.Try):
            for h in stmt.handlers:
                if h.body:
                    yield from check_block_unreachable(h.body, rel)


def collect_findings():
    py_files = sorted([*ROOT.glob("tools/**/*.py"), *ROOT.glob(".github/scripts/*.py")])
    for path in py_files:
        rel = rel_posix(path)
        src = path.read_text(encoding="utf-8", errors="replace")
        try:
            tree = ast.parse(src, filename=rel)
        except SyntaxError as exc:
            yield Finding("py-syntax-error", rel, exc.lineno or 1, f"{exc.msg}: {(exc.text or '').strip()}")
            continue

        seen_top = {}
        for node in tree.body:
            if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
                if node.name in seen_top:
                    yield Finding("py-duplicate-def", rel, node.lineno, f"Redefines '{node.name}' (first at line {seen_top[node.name]})")
                else:
                    seen_top[node.name] = node.lineno

        yield from check_block_unreachable(tree.body, rel)

        for node in ast.walk(tree):
            if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
                for default in list(node.args.defaults) + [d for d in node.args.kw_defaults if d is not None]:
                    if isinstance(default, (ast.List, ast.Dict, ast.Set)):
                        yield Finding("py-mutable-default", rel, node.lineno, f"Function '{node.name}' uses mutable default literal")
                        break
            elif isinstance(node, ast.Dict):
                seen_keys = {}
                for k in node.keys:
                    if isinstance(k, ast.Constant) and isinstance(k.value, (str, int, float, bool)):
                        ck = (type(k.value), k.value)
                        if ck in seen_keys:
                            yield Finding("py-duplicate-dict-key", rel, k.lineno, f"Duplicate dict key {k.value!r} (first at line {seen_keys[ck]})")
                        else:
                            seen_keys[ck] = k.lineno


def main():
    return run_audit(AUDIT_SLUG, AUDIT_TITLE, ISSUE_LABEL, LABEL_COLOR, RULES, collect_findings)


if __name__ == "__main__":
    main()
