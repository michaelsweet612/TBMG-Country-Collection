"""Shared helpers for the automated bug-hunting audit scripts.

Provides common repository paths, cached Lua file discovery and comment
stripping, finding fingerprinting, GitHub Issue creation/deduplication, and
Markdown/JSON report + `$GITHUB_STEP_SUMMARY` output so all 15 `audit_*.py`
scripts stay concise and fast when executed either standalone or in-process.
"""
import collections
import datetime
import functools
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
MAX_NEW_ISSUES = 10
MAX_LINES_PER_ISSUE = 25

Finding = collections.namedtuple("Finding", "rule path line detail")

LUA_STRIP_RE = re.compile(
    r"--\[(=*)\[.*?\]\1\]"
    r"|/\*.*?\*/"
    r"|(?:--|//)[^\n]*"
    r"|\[(=*)\[.*?\]\2\]"
    r'|"(?:\\.|[^"\\\n])*"'
    r"|'(?:\\.|[^'\\\n])*'",
    re.S,
)


@functools.lru_cache(maxsize=1)
def _cached_lua_files():
    return tuple(sorted([*ROOT.glob("lua/**/*.lua"), *ROOT.glob("gamemodes/**/*.lua")]))


def lua_files():
    """Return sorted Lua files across lua/ and gamemodes/ (cached per process)."""
    return list(_cached_lua_files())


def rel_posix(path):
    return path.relative_to(ROOT).as_posix()


@functools.lru_cache(maxsize=512)
def strip_lua_comments(text):
    """Strip Lua block/line comments while preserving strings and exact line numbers (C-speed regex)."""
    def _repl(m):
        s = m.group(0)
        if s.startswith(("--", "/*", "//")):
            return "\n" * s.count("\n")
        return s
    return LUA_STRIP_RE.sub(_repl, text)


def fingerprint(audit_slug, finding):
    norm = " ".join(str(finding.detail).split())
    raw = f"{audit_slug}|{finding.rule}|{finding.path}|{norm}"
    return hashlib.sha1(raw.encode("utf-8")).hexdigest()[:16]


def load_known_fingerprints(issue_label):
    res = subprocess.run(
        ["gh", "issue", "list", "--label", issue_label, "--state", "all", "--limit", "1000", "--json", "body"],
        cwd=ROOT, capture_output=True, text=True,
    )
    if res.returncode != 0:
        raise RuntimeError(res.stderr.strip() or f"gh issue list exited {res.returncode}")
    known = set()
    for issue in json.loads(res.stdout or "[]"):
        for mark in re.findall(r"<!-- finding:([0-9a-f]+) -->", issue.get("body") or ""):
            known.add(mark)
    return known


def format_issue_body(audit_slug, audit_title, rules, rule, path, items):
    repo = os.environ.get("GITHUB_REPOSITORY", "")
    sha = os.environ.get("GITHUB_SHA", "main")
    rule_title, rule_desc = rules.get(rule, (rule, "Automated audit finding."))
    lines = [
        f"### {rule_title}",
        "",
        rule_desc,
        "",
        f"**File:** `{path}`",
        "",
    ]
    for f in items[:MAX_LINES_PER_ISSUE]:
        mark = fingerprint(audit_slug, f)
        if repo and f.line > 0:
            loc = f"[line {f.line}](https://github.com/{repo}/blob/{sha}/{path}#L{f.line})"
        elif f.line > 0:
            loc = f"line {f.line}"
        else:
            loc = "file-level"
        safe_detail = str(f.detail).replace("```", "~" * 3)[:300]
        lines.append(f"- [ ] {loc} <!-- finding:{mark} -->")
        lines.append("")
        lines.append("  ```text")
        lines.append(f"  {safe_detail}")
        lines.append("  ```")
    if len(items) > MAX_LINES_PER_ISSUE:
        lines.append(f"_...and {len(items) - MAX_LINES_PER_ISSUE} more in this file._")
    lines += [
        "",
        "---",
        f"_Opened automatically by **{audit_title}** (`{audit_slug}`). Nothing in the repository was modified._",
        "_Close this issue if it is intentional or already handled and these exact findings will not be reopened._",
    ]
    return "\n".join(lines)


def write_logs_and_summary(audit_slug, audit_title, rules, findings, new_groups, opened_urls, issue_status, log_dir):
    ts = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC")
    counts = collections.Counter(f.rule for f in findings)

    md_lines = [
        f"# {audit_title}",
        "",
        f"- **Timestamp:** {ts}",
        f"- **Total findings:** {len(findings)}",
        f"- **New issue groups:** {len(new_groups)}",
        f"- **Issue tracking status:** {issue_status}",
    ]
    if opened_urls:
        md_lines.append(f"- **Issues opened this run:** {len(opened_urls)}")
        for url in opened_urls:
            md_lines.append(f"  - {url}")
    md_lines.append("")

    if counts:
        md_lines += ["## Findings by Rule", "", "| Rule | Count | Description |", "|------|------:|-------------|"]
        for rule, cnt in sorted(counts.items()):
            title, desc = rules.get(rule, (rule, ""))
            md_lines.append(f"| `{rule}` ({title}) | {cnt} | {desc} |")
        md_lines.append("")
        md_lines += ["## Detailed Findings", ""]
        for f in findings[:250]:
            loc = f"{f.path}:{f.line}" if f.line > 0 else f.path
            safe = str(f.detail).replace("|", "\\|").replace("\n", " ")[:220]
            md_lines.append(f"- **`{f.rule}`** `{loc}` — `{safe}`")
        if len(findings) > 250:
            md_lines.append(f"- _...and {len(findings) - 250} additional findings (see JSON log)._")
    else:
        md_lines.append("No bugs detected by this audit.")

    md_text = "\n".join(md_lines) + "\n"

    if log_dir:
        out_dir = pathlib.Path(log_dir)
        out_dir.mkdir(parents=True, exist_ok=True)
        (out_dir / f"audit-report-{audit_slug}.md").write_text(md_text, encoding="utf-8")
        payload = {
            "audit": audit_slug,
            "title": audit_title,
            "timestamp_utc": ts,
            "total_findings": len(findings),
            "issue_status": issue_status,
            "opened_issues": opened_urls,
            "counts_by_rule": dict(counts),
            "findings": [
                {
                    "rule": f.rule,
                    "path": f.path,
                    "line": f.line,
                    "detail": f.detail,
                    "fingerprint": fingerprint(audit_slug, f),
                }
                for f in findings
            ],
        }
        (out_dir / f"audit-report-{audit_slug}.json").write_text(
            json.dumps(payload, indent=2) + "\n", encoding="utf-8"
        )

    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary_path:
        try:
            with open(summary_path, "a", encoding="utf-8") as fh:
                fh.write(md_text + "\n")
        except OSError as exc:
            print(f"Warning: could not write GITHUB_STEP_SUMMARY: {exc}")


def run_audit(audit_slug, audit_title, issue_label, label_color, rules, collect_findings,
              argv=None, dry_run=None, log_dir=None):
    args = sys.argv[1:] if argv is None else list(argv)
    if dry_run is None:
        dry_run = "--dry-run" in args
    if log_dir is None:
        log_dir = os.environ.get("AUDIT_LOG_DIR", "")
        for i, arg in enumerate(args):
            if arg == "--log-dir" and i + 1 < len(args):
                log_dir = args[i + 1]
    if not log_dir:
        runner_tmp = os.environ.get("RUNNER_TEMP")
        if runner_tmp:
            log_dir = str(pathlib.Path(runner_tmp) / "audit-logs")

    findings = list(collect_findings())
    counts = collections.Counter(f.rule for f in findings)
    print(f"[{audit_slug}] {len(findings)} finding(s): {dict(counts)}")

    opened_urls = []
    if dry_run:
        groups = collections.defaultdict(dict)
        for f in findings:
            groups[(f.rule, f.path)].setdefault(fingerprint(audit_slug, f), f)
        for (rule, path), items in sorted(groups.items()):
            for f in list(items.values())[:5]:
                print(f"  {rule}  {path}:{f.line}  {str(f.detail)[:150]}")
        write_logs_and_summary(
            audit_slug, audit_title, rules, findings, groups, opened_urls,
            "dry-run (logged to summary & artifact)", log_dir,
        )
        return len(findings)

    if not findings:
        write_logs_and_summary(
            audit_slug, audit_title, rules, findings, {}, opened_urls,
            "clean (0 findings)", log_dir,
        )
        return 0

    try:
        known = load_known_fingerprints(issue_label)
        groups = collections.defaultdict(dict)
        for f in findings:
            mark = fingerprint(audit_slug, f)
            if mark not in known:
                groups[(f.rule, f.path)].setdefault(mark, f)

        if not groups:
            print(f"[{audit_slug}] All {len(findings)} finding(s) are already tracked in existing issues.")
            write_logs_and_summary(
                audit_slug, audit_title, rules, findings, {}, opened_urls,
                "all findings already tracked in issues", log_dir,
            )
            return len(findings)

        lbl = subprocess.run(
            ["gh", "label", "create", issue_label, "--force", "--color", label_color,
             "--description", f"Automated findings from {audit_title}"],
            cwd=ROOT, capture_output=True, text=True,
        )
        if lbl.returncode != 0:
            print(f"[{audit_slug}] Note: could not ensure label {issue_label}: {lbl.stderr.strip()}")

        failures = []
        for (rule, path), items in sorted(groups.items())[:MAX_NEW_ISSUES]:
            rule_title = rules.get(rule, (rule, ""))[0]
            base_name = pathlib.PurePosixPath(path).name
            title = f"[{audit_title}] {rule_title} in {base_name}"
            body = format_issue_body(audit_slug, audit_title, rules, rule, path, list(items.values()))
            cmd = ["gh", "issue", "create", "--title", title, "--body-file", "-"]
            if lbl.returncode == 0:
                cmd += ["--label", issue_label]
            created = subprocess.run(cmd, cwd=ROOT, input=body, capture_output=True, text=True)
            if created.returncode == 0:
                url = created.stdout.strip().splitlines()[-1] if created.stdout.strip() else "(created)"
                opened_urls.append(url)
                print(f"[{audit_slug}] Opened issue: {url}")
            else:
                err = created.stderr.strip() or f"exit {created.returncode}"
                failures.append(err)
                print(f"[{audit_slug}] Fallback log: gh issue create failed ({err})")

        if len(groups) > MAX_NEW_ISSUES:
            print(f"[{audit_slug}] {len(groups) - MAX_NEW_ISSUES} more issue group(s) deferred to next run.")

        if failures and not opened_urls:
            status = f"fallback_logged (issue creation unavailable: {failures[0][:120]})"
        elif failures:
            status = f"partial ({len(opened_urls)} issues opened, {len(failures)} fallback-logged)"
        else:
            status = f"opened {len(opened_urls)} new issue(s)"

        write_logs_and_summary(audit_slug, audit_title, rules, findings, groups, opened_urls, status, log_dir)
    except Exception as exc:
        print(f"[{audit_slug}] Issue filing unavailable ({exc}); saving full findings to fallback logs.")
        groups = collections.defaultdict(dict)
        for f in findings:
            groups[(f.rule, f.path)].setdefault(fingerprint(audit_slug, f), f)
        write_logs_and_summary(
            audit_slug, audit_title, rules, findings, groups, opened_urls,
            f"fallback_logged ({type(exc).__name__}: {str(exc)[:120]})",
            log_dir,
        )
    return len(findings)
