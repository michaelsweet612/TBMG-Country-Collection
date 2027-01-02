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
import datetime
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
AUDIT_SLUG = "net-messages"
AUDIT_TITLE = "Audit: Net Messages"
ISSUE_LABEL = "audit-net-messages"
LABEL_COLOR = "e99695"
MAX_NEW_ISSUES = 10
MAX_LINES_PER_ISSUE = 25

Finding = collections.namedtuple("Finding", "rule path line detail")

def lua_files():
    return sorted([*ROOT.glob("lua/**/*.lua"), *ROOT.glob("gamemodes/**/*.lua")])


def rel_posix(path):
    return path.relative_to(ROOT).as_posix()


LUA_STRIP_RE = re.compile(
    r"--\[(=*)\[.*?\]\1\]"
    r"|/\*.*?\*/"
    r"|(?:--|//)[^\n]*"
    r"|\[(=*)\[.*?\]\2\]"
    r'|"(?:\\.|[^"\\\n])*"'
    r"|'(?:\\.|[^'\\\n])*'",
    re.S,
)


def strip_lua_comments(text):
    """Strip Lua block/line comments while preserving strings and exact line numbers (C-speed regex)."""
    def _repl(m):
        s = m.group(0)
        if s.startswith(("--", "/*", "//")):
            return "\n" * s.count("\n")
        return s
    return LUA_STRIP_RE.sub(_repl, text)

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

def fingerprint(finding):
    norm = " ".join(str(finding.detail).split())
    raw = f"{AUDIT_SLUG}|{finding.rule}|{finding.path}|{norm}"
    return hashlib.sha1(raw.encode("utf-8")).hexdigest()[:16]


def load_known_fingerprints():
    res = subprocess.run(
        ["gh", "issue", "list", "--label", ISSUE_LABEL, "--state", "all", "--limit", "1000", "--json", "body"],
        cwd=ROOT, capture_output=True, text=True,
    )
    if res.returncode != 0:
        raise RuntimeError(res.stderr.strip() or f"gh issue list exited {res.returncode}")
    known = set()
    for issue in json.loads(res.stdout or "[]"):
        for mark in re.findall(r"<!-- finding:([0-9a-f]+) -->", issue.get("body") or ""):
            known.add(mark)
    return known


def format_issue_body(rule, path, items):
    repo = os.environ.get("GITHUB_REPOSITORY", "")
    sha = os.environ.get("GITHUB_SHA", "main")
    rule_title, rule_desc = RULES.get(rule, (rule, "Automated audit finding."))
    lines = [
        f"### {rule_title}",
        "",
        rule_desc,
        "",
        f"**File:** `{path}`",
        "",
    ]
    for f in items[:MAX_LINES_PER_ISSUE]:
        mark = fingerprint(f)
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
        f"_Opened automatically by **{AUDIT_TITLE}** (`{AUDIT_SLUG}`). Nothing in the repository was modified._",
        "_Close this issue if it is intentional or already handled and these exact findings will not be reopened._",
    ]
    return "\n".join(lines)


def write_logs_and_summary(findings, new_groups, opened_urls, issue_status, log_dir):
    ts = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC")
    counts = collections.Counter(f.rule for f in findings)

    md_lines = [
        f"# {AUDIT_TITLE}",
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
            title, desc = RULES.get(rule, (rule, ""))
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
        (out_dir / f"audit-report-{AUDIT_SLUG}.md").write_text(md_text, encoding="utf-8")
        payload = {
            "audit": AUDIT_SLUG,
            "title": AUDIT_TITLE,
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
                    "fingerprint": fingerprint(f),
                }
                for f in findings
            ],
        }
        (out_dir / f"audit-report-{AUDIT_SLUG}.json").write_text(
            json.dumps(payload, indent=2) + "\n", encoding="utf-8"
        )

    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary_path:
        try:
            with open(summary_path, "a", encoding="utf-8") as fh:
                fh.write(md_text + "\n")
        except OSError as exc:
            print(f"Warning: could not write GITHUB_STEP_SUMMARY: {exc}")


def main():
    dry_run = "--dry-run" in sys.argv
    log_dir = os.environ.get("AUDIT_LOG_DIR", "")
    for i, arg in enumerate(sys.argv[1:], 1):
        if arg == "--log-dir" and i + 1 < len(sys.argv):
            log_dir = sys.argv[i + 1]
    if not log_dir:
        runner_tmp = os.environ.get("RUNNER_TEMP")
        if runner_tmp:
            log_dir = str(pathlib.Path(runner_tmp) / "audit-logs")

    findings = list(collect_findings())
    counts = collections.Counter(f.rule for f in findings)
    print(f"[{AUDIT_SLUG}] {len(findings)} finding(s): {dict(counts)}")

    opened_urls = []
    if dry_run:
        groups = collections.defaultdict(dict)
        for f in findings:
            groups[(f.rule, f.path)].setdefault(fingerprint(f), f)
        for (rule, path), items in sorted(groups.items()):
            for f in list(items.values())[:5]:
                print(f"  {rule}  {path}:{f.line}  {str(f.detail)[:150]}")
        write_logs_and_summary(findings, groups, opened_urls, "dry-run (logged to summary & artifact)", log_dir)
        return

    if not findings:
        write_logs_and_summary(findings, {}, opened_urls, "clean (0 findings)", log_dir)
        return

    try:
        known = load_known_fingerprints()
        groups = collections.defaultdict(dict)
        for f in findings:
            mark = fingerprint(f)
            if mark not in known:
                groups[(f.rule, f.path)].setdefault(mark, f)

        if not groups:
            print(f"[{AUDIT_SLUG}] All {len(findings)} finding(s) are already tracked in existing issues.")
            write_logs_and_summary(findings, {}, opened_urls, "all findings already tracked in issues", log_dir)
            return

        lbl = subprocess.run(
            ["gh", "label", "create", ISSUE_LABEL, "--force", "--color", LABEL_COLOR,
             "--description", f"Automated findings from {AUDIT_TITLE}"],
            cwd=ROOT, capture_output=True, text=True,
        )
        if lbl.returncode != 0:
            print(f"[{AUDIT_SLUG}] Note: could not ensure label {ISSUE_LABEL}: {lbl.stderr.strip()}")

        failures = []
        for (rule, path), items in sorted(groups.items())[:MAX_NEW_ISSUES]:
            rule_title = RULES.get(rule, (rule, ""))[0]
            base_name = pathlib.PurePosixPath(path).name
            title = f"[{AUDIT_TITLE}] {rule_title} in {base_name}"
            body = format_issue_body(rule, path, list(items.values()))
            cmd = ["gh", "issue", "create", "--title", title, "--body-file", "-"]
            if lbl.returncode == 0:
                cmd += ["--label", ISSUE_LABEL]
            created = subprocess.run(cmd, cwd=ROOT, input=body, capture_output=True, text=True)
            if created.returncode == 0:
                url = created.stdout.strip().splitlines()[-1] if created.stdout.strip() else "(created)"
                opened_urls.append(url)
                print(f"[{AUDIT_SLUG}] Opened issue: {url}")
            else:
                err = created.stderr.strip() or f"exit {created.returncode}"
                failures.append(err)
                print(f"[{AUDIT_SLUG}] Fallback log: gh issue create failed ({err})")

        if len(groups) > MAX_NEW_ISSUES:
            print(f"[{AUDIT_SLUG}] {len(groups) - MAX_NEW_ISSUES} more issue group(s) deferred to next run.")

        if failures and not opened_urls:
            status = f"fallback_logged (issue creation unavailable: {failures[0][:120]})"
        elif failures:
            status = f"partial ({len(opened_urls)} issues opened, {len(failures)} fallback-logged)"
        else:
            status = f"opened {len(opened_urls)} new issue(s)"

        write_logs_and_summary(findings, groups, opened_urls, status, log_dir)
    except Exception as exc:
        print(f"[{AUDIT_SLUG}] Issue filing unavailable ({exc}); saving full findings to fallback logs.")
        groups = collections.defaultdict(dict)
        for f in findings:
            groups[(f.rule, f.path)].setdefault(fingerprint(f), f)
        write_logs_and_summary(
            findings, groups, opened_urls,
            f"fallback_logged ({type(exc).__name__}: {str(exc)[:120]})",
            log_dir,
        )


if __name__ == "__main__":
    main()
