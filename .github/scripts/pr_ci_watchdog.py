"""PR & CI Watchdog: verifies Pull Requests & workflow runs went through cleanly.

Usage:
    python3 .github/scripts/pr_ci_watchdog.py [--dry-run] [--no-restart] [--log-dir DIR]

What it does:
1. Checks every open Pull Request to verify whether it can go through cleanly:
   - Detects merge conflicts (`CONFLICTING` / `DIRTY`).
   - Detects failed, timed-out, action-required, or cancelled CI checks on the PR head commit.
   - Detects checks stuck in `QUEUED` / `IN_PROGRESS` beyond STALL_MINUTES (45 min).
   - Detects PRs sitting in a `BLOCKED` merge state with no clear passing path.
2. Checks recent workflow runs (including the triggering `workflow_run`, `main` pushes,
   `release` runs like `Release zip`, and open PR runs), skipping superseded runs and
   ignoring its own workflow so it can never self-loop.
3. For failed/stalled/cancelled runs:
   - Inspects failing jobs and steps (`gh run view --json jobs`) and trims error snippets
     from `gh run view --log-failed` (redacting any token-like strings) to diagnose what happened.
   - On the first failure (`attempt < 2`) of a restartable run (when not `--dry-run` and
     auto-restart is enabled): attempts ONE automatic restart via `gh run rerun <id> --failed`
     (falling back to `gh run rerun <id>`).
   - If the run still failed after retry (`attempt >= 2`), if auto-restart failed or was
     not possible, or if a PR is blocked by merge conflicts / non-restartable checks:
     opens a deduplicated GitHub Issue labeled `pr-ci-watchdog` with full diagnosis,
     links to the PR/run, and `<!-- finding:<sha1> -->` fingerprint markers so closed
     issues are never reopened.
4. Always writes Markdown + JSON diagnostic reports to `--log-dir` (uploaded as a
   30-day workflow artifact) and appends a summary to `$GITHUB_STEP_SUMMARY` as a
   guaranteed fallback even if GitHub issue creation is unavailable.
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
WATCHDOG_SLUG = "pr-ci-watchdog"
WATCHDOG_TITLE = "PR & CI Watchdog"
SELF_WORKFLOW_NAMES = {"PR & CI Watchdog"}
ISSUE_LABEL = "pr-ci-watchdog"
LABEL_COLOR = "b60205"
MAX_NEW_ISSUES = 10
MAX_RESTARTS_PER_SWEEP = 8
MAX_AUTO_ATTEMPTS = 2
STALL_MINUTES = 45
RUN_SCAN_LIMIT = 50
PR_SCAN_LIMIT = 50

HARD_FAIL_CONCLUSIONS = {
    "failure",
    "timed_out",
    "startup_failure",
    "action_required",
}
RESTARTABLE_CONCLUSIONS = {
    "failure",
    "timed_out",
    "cancelled",
    "action_required",
}
PENDING_STATUSES = {
    "queued",
    "in_progress",
    "pending",
    "waiting",
    "requested",
    "expected",
}

RUN_ID_URL_RE = re.compile(r"/actions/runs/(\d+)")
TOKEN_REDACT_RE = re.compile(
    r"(?:gh[pousr]_[A-Za-z0-9_]{16,}|github_pat_[A-Za-z0-9_]{20,}|Bearer\s+[A-Za-z0-9._\-]{16,})",
    re.I,
)
ERROR_LINE_RE = re.compile(
    r"(##\[error\]|\berror\b|\bfailed\b|\bfailure\b|\bexception\b|traceback|"
    r"\bfatal:|\bdenied\b|\bconflict\b|\btimeout\b|\btimed out\b|\bsyntaxerror\b|"
    r"exit code [1-9]|returned non-zero|not found|permission|403|404|429|500|502|503)",
    re.I,
)

DIAGNOSIS_SIGNATURES = [
    (
        re.compile(r"Resource not accessible by integration|Permission denied|HttpError: 403|403 Forbidden", re.I),
        "GitHub permissions or token scope error (the workflow token was denied access to a resource or branch).",
    ),
    (
        re.compile(r"API rate limit exceeded|secondary rate limit|HTTP 429|Too Many Requests", re.I),
        "GitHub API rate limit hit; restarting the run after a short cooldown usually resolves this.",
    ),
    (
        re.compile(r"Could not resolve host|Connection timed out|502 Bad Gateway|503 Service Unavailable|ETIMEDOUT|ECONNRESET|TLS handshake timeout", re.I),
        "Transient network or upstream service failure during the job.",
    ),
    (
        re.compile(r"No space left on device|ENOSPC", re.I),
        "Runner ran out of disk space during execution.",
    ),
    (
        re.compile(r"SyntaxError|IndentationError|ModuleNotFoundError|ImportError|Traceback \(most recent call last\)", re.I),
        "Python script exception or missing dependency during the workflow step.",
    ),
    (
        re.compile(r"glualint|\[Error\]|Lua syntax|unbalanced|check\.py", re.I),
        "Addon Lua or repository integrity validation failed.",
    ),
    (
        re.compile(r"CONFLICT \(|merge conflict|could not apply|failed to merge", re.I),
        "Git merge conflict prevented the changes from merging cleanly.",
    ),
    (
        re.compile(r"invalid workflow|yaml|mapping values are not allowed", re.I),
        "Workflow YAML syntax or configuration error.",
    ),
    (
        re.compile(r"The operation was canceled|canceled by|canceling since a higher priority", re.I),
        "Run was cancelled before finishing (concurrency cancellation or runner interruption).",
    ),
]


def utc_now():
    return datetime.datetime.now(datetime.timezone.utc)


def parse_iso_utc(raw):
    if not raw:
        return None
    text = str(raw).strip()
    if text.endswith("Z"):
        text = text[:-1] + "+00:00"
    try:
        dt = datetime.datetime.fromisoformat(text)
    except ValueError:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=datetime.timezone.utc)
    return dt.astimezone(datetime.timezone.utc)


def minutes_since(raw):
    dt = parse_iso_utc(raw)
    if dt is None:
        return 0.0
    return max(0.0, (utc_now() - dt).total_seconds() / 60.0)


def run_gh(args, input_text=None, timeout=45):
    cmd = ["gh", *args]
    try:
        proc = subprocess.run(
            cmd,
            cwd=ROOT,
            input=input_text,
            capture_output=True,
            text=True,
            timeout=timeout,
        )
        return proc.returncode, proc.stdout or "", proc.stderr or ""
    except subprocess.TimeoutExpired:
        return 124, "", f"gh command timed out after {timeout}s: {' '.join(args[:4])}"
    except OSError as exc:
        return 127, "", f"failed to execute gh: {exc}"


def run_gh_json(args, timeout=45):
    rc, out, err = run_gh(args, timeout=timeout)
    if rc != 0:
        raise RuntimeError(err.strip() or f"gh {' '.join(args[:3])} exited {rc}")
    if not out.strip():
        return []
    return json.loads(out)


def sanitize_log_text(text):
    cleaned = TOKEN_REDACT_RE.sub("[REDACTED]", text)
    cleaned = cleaned.replace("```", "~" * 3)
    return cleaned


def extract_error_snippet(raw_log, max_lines=35, max_chars=3200):
    if not raw_log:
        return []
    lines = [ln.rstrip() for ln in raw_log.splitlines() if ln.strip()]
    if not lines:
        return []
    matched = [ln for ln in lines if ERROR_LINE_RE.search(ln)]
    tail = lines[-20:]
    selected = []
    seen = set()
    for ln in matched[-20:] + tail:
        if ln not in seen:
            seen.add(ln)
            selected.append(ln)
    selected = selected[-max_lines:]
    out = []
    total = 0
    for ln in selected:
        safe = sanitize_log_text(ln)[:260]
        if total + len(safe) + 1 > max_chars:
            break
        out.append(safe)
        total += len(safe) + 1
    return out


def fetch_run_details(run_id, cache):
    key = str(run_id)
    if key in cache:
        return cache[key]
    fields = (
        "databaseId,workflowName,event,status,conclusion,headBranch,"
        "headSha,url,createdAt,updatedAt,attempt,jobs"
    )
    try:
        info = run_gh_json(["run", "view", key, "--json", fields], timeout=45)
        if not isinstance(info, dict):
            info = {}
    except Exception as exc:
        info = {"databaseId": int(run_id), "_error": str(exc)}
    cache[key] = info
    return info


def fetch_failed_log_snippet(run_id):
    rc, out, err = run_gh(["run", "view", str(run_id), "--log-failed"], timeout=40)
    if rc == 0 and out.strip():
        return extract_error_snippet(out)
    if err.strip():
        return [f"(Could not fetch failed log: {sanitize_log_text(err.strip())[:200]})"]
    return []


def summarize_failing_jobs(run_info):
    failing_jobs = []
    failing_steps = []
    for job in run_info.get("jobs") or []:
        j_conc = (job.get("conclusion") or "").lower()
        j_stat = (job.get("status") or "").lower()
        j_name = job.get("name") or "unnamed-job"
        if j_conc in HARD_FAIL_CONCLUSIONS or j_conc == "cancelled" or j_stat in PENDING_STATUSES:
            failing_jobs.append(f"{j_name} ({j_conc or j_stat})")
        for step in job.get("steps") or []:
            s_conc = (step.get("conclusion") or "").lower()
            if s_conc in HARD_FAIL_CONCLUSIONS or s_conc == "cancelled":
                s_name = step.get("name") or f"step #{step.get('number', '?')}"
                failing_steps.append(f"{j_name} -> {s_name} ({s_conc})")
    return failing_jobs, failing_steps


def diagnose_run_failure(run_info, log_snippet):
    conclusion = (run_info.get("conclusion") or "").lower()
    status = (run_info.get("status") or "").lower()
    failing_jobs, failing_steps = summarize_failing_jobs(run_info)
    joined_log = "\n".join(log_snippet)

    if status in PENDING_STATUSES and not conclusion:
        age = minutes_since(run_info.get("updatedAt") or run_info.get("createdAt"))
        cause = f"Workflow run has been stuck in `{status}` for ~{int(age)} minutes without completing."
    elif conclusion == "startup_failure":
        cause = (
            "Workflow failed during startup before any job ran "
            "(usually invalid workflow YAML, missing permissions, or malformed trigger/expression)."
        )
    elif conclusion == "timed_out":
        cause = "Workflow hit its job timeout limit and was terminated by GitHub Actions."
    else:
        cause = ""
        for pattern, message in DIAGNOSIS_SIGNATURES:
            if pattern.search(joined_log):
                cause = message
                break
        if not cause:
            if conclusion == "cancelled":
                cause = "Workflow run was cancelled before completion (often concurrency cancellation or runner preemption)."
            elif failing_steps:
                cause = f"Workflow failed during step `{failing_steps[0]}`."
            elif failing_jobs:
                cause = f"Workflow job `{failing_jobs[0]}` ended with `{conclusion or status}`."
            else:
                cause = f"Workflow ended with `{conclusion or status}` (see run link and logs for details)."

    return {
        "cause": cause,
        "failing_jobs": failing_jobs,
        "failing_steps": failing_steps,
    }


def attempt_restart_run(run_id, conclusion, dry_run, allow_restart, restarts_done):
    if dry_run:
        return "dry_run_would_restart", "Dry-run mode: would run `gh run rerun`."
    if not allow_restart:
        return "restart_disabled", "Auto-restart disabled for this sweep."
    if restarts_done >= MAX_RESTARTS_PER_SWEEP:
        return "restart_cap_reached", f"Reached safety cap of {MAX_RESTARTS_PER_SWEEP} auto-restarts in one sweep."
    if conclusion not in RESTARTABLE_CONCLUSIONS:
        return "not_restartable", f"Conclusion `{conclusion}` cannot be auto-restarted safely."

    # Try rerunning only failed jobs first; fall back to full rerun (e.g. cancelled runs).
    rc, out, err = run_gh(["run", "rerun", str(run_id), "--failed"], timeout=30)
    if rc == 0:
        return "restarted", (out.strip() or f"Restarted failed jobs for run {run_id}.")

    rc2, out2, err2 = run_gh(["run", "rerun", str(run_id)], timeout=30)
    if rc2 == 0:
        return "restarted", (out2.strip() or f"Restarted full workflow run {run_id}.")

    combined = (err2 or err or f"exit {rc2}").strip()
    return "restart_failed", sanitize_log_text(combined)[:240]


def make_fingerprint(parts):
    raw = "|".join(str(p) for p in parts)
    return hashlib.sha1(raw.encode("utf-8")).hexdigest()[:16]


def load_known_fingerprints():
    issues = run_gh_json(
        ["issue", "list", "--label", ISSUE_LABEL, "--state", "all", "--limit", "1000", "--json", "body"],
        timeout=45,
    )
    known = set()
    for issue in issues:
        for mark in re.findall(r"<!-- finding:([0-9a-f]+) -->", issue.get("body") or ""):
            known.add(mark)
    return known


def format_incident_issue(incident):
    lines = [
        f"### {incident['headline']}",
        "",
        f"<!-- finding:{incident['fingerprint']} -->",
        "",
        f"**Category:** `{incident['kind']}`",
    ]
    if incident.get("pr_number"):
        lines.append(f"**Pull Request:** [#{incident['pr_number']} — {incident.get('pr_title', '')}]({incident.get('pr_url', '')})")
    if incident.get("workflow_name"):
        lines.append(f"**Workflow:** `{incident['workflow_name']}`")
    if incident.get("head_branch"):
        sha_short = (incident.get("head_sha") or "")[:10]
        sha_suffix = f" (`{sha_short}`)" if sha_short else ""
        lines.append(f"**Branch / Ref:** `{incident['head_branch']}`{sha_suffix}")
    if incident.get("run_url"):
        attempt = incident.get("attempt")
        att_txt = f" (attempt {attempt})" if attempt else ""
        lines.append(f"**Workflow Run:** [{incident.get('run_id', 'view run')}]({incident['run_url']}){att_txt}")
    if incident.get("conclusion"):
        lines.append(f"**Status / Conclusion:** `{incident['conclusion']}`")

    lines += [
        "",
        "#### What Happened",
        "",
        incident["diagnosis"],
    ]

    if incident.get("failing_jobs"):
        lines += ["", "**Failing job(s):**"]
        for jb in incident["failing_jobs"][:10]:
            lines.append(f"- `{jb}`")

    if incident.get("failing_steps"):
        lines += ["", "**Failing step(s):**"]
        for st in incident["failing_steps"][:10]:
            lines.append(f"- `{st}`")

    if incident.get("restart_status"):
        lines += [
            "",
            "#### Auto-Restart Attempt",
            "",
            f"- **Outcome:** `{incident['restart_status']}`",
            f"- **Detail:** {incident.get('restart_detail', '')}",
        ]

    if incident.get("log_snippet"):
        lines += [
            "",
            "#### Extracted Error Log",
            "",
            "```text",
            *incident["log_snippet"],
            "```",
        ]

    lines += [
        "",
        "---",
        f"_Opened automatically by **{WATCHDOG_TITLE}** (`{WATCHDOG_SLUG}`)._",
        "_Close this issue once resolved or if it can be ignored — this exact incident fingerprint will not be reopened._",
    ]
    return "\n".join(lines)


def inspect_open_prs(open_prs, run_cache, handled_run_ids, dry_run, allow_restart, restart_counter):
    incidents = []
    restarted_records = []

    for pr in open_prs:
        pr_num = pr.get("number")
        pr_title = pr.get("title") or f"PR #{pr_num}"
        pr_url = pr.get("url") or ""
        head_branch = pr.get("headRefName") or ""
        head_sha = pr.get("headRefOid") or ""
        mergeable = (pr.get("mergeable") or "").upper()
        merge_state = (pr.get("mergeStateStatus") or "").upper()
        is_draft = bool(pr.get("isDraft"))

        # 1. Merge conflicts preventing the PR from going through
        if mergeable == "CONFLICTING" or merge_state == "DIRTY":
            fp = make_fingerprint([WATCHDOG_SLUG, "pr-merge-conflict", f"pr-{pr_num}", head_sha])
            incidents.append({
                "kind": "pr-merge-conflict",
                "fingerprint": fp,
                "title": f"[{WATCHDOG_TITLE}] PR #{pr_num} has merge conflicts ({head_branch})",
                "headline": f"Pull Request #{pr_num} cannot merge due to merge conflicts",
                "pr_number": pr_num,
                "pr_title": pr_title,
                "pr_url": pr_url,
                "head_branch": head_branch,
                "head_sha": head_sha,
                "conclusion": f"{mergeable}/{merge_state}",
                "diagnosis": (
                    f"Pull Request #{pr_num} (`{head_branch}`) has merge conflicts against the base branch "
                    f"(`mergeable={mergeable}`, `mergeStateStatus={merge_state}`). "
                    "It cannot go through until the branch is rebased or updated to resolve the conflicts."
                ),
                "restart_status": "not_applicable",
                "restart_detail": "Merge conflicts require updating the PR branch rather than restarting CI.",
            })

        # 2. Check statusCheckRollup on the open PR
        pr_had_check_issue = False
        rollup = pr.get("statusCheckRollup") or []
        seen_pr_runs = set()
        for chk in rollup:
            typename = chk.get("__typename") or ""
            if typename == "StatusContext":
                state = (chk.get("state") or "").lower()
                ctx_name = chk.get("context") or "status-check"
                target_url = chk.get("targetUrl") or ""
                if state in ("failure", "error"):
                    pr_had_check_issue = True
                    fp = make_fingerprint([WATCHDOG_SLUG, "pr-status-failure", f"pr-{pr_num}", ctx_name, head_sha])
                    incidents.append({
                        "kind": "pr-status-failure",
                        "fingerprint": fp,
                        "title": f"[{WATCHDOG_TITLE}] PR #{pr_num} check '{ctx_name}' failed",
                        "headline": f"External status check '{ctx_name}' failed on PR #{pr_num}",
                        "pr_number": pr_num,
                        "pr_title": pr_title,
                        "pr_url": pr_url,
                        "workflow_name": ctx_name,
                        "head_branch": head_branch,
                        "head_sha": head_sha,
                        "run_url": target_url,
                        "conclusion": state,
                        "diagnosis": f"Status check `{ctx_name}` reported `{state}` on PR #{pr_num}.",
                        "restart_status": "not_applicable",
                        "restart_detail": "External status contexts cannot be restarted via GitHub Actions.",
                    })
                continue

            wf_name = chk.get("workflowName") or chk.get("name") or "CI Check"
            if wf_name in SELF_WORKFLOW_NAMES:
                continue
            status = (chk.get("status") or "").lower()
            conclusion = (chk.get("conclusion") or "").lower()
            details_url = chk.get("detailsUrl") or ""
            m_run = RUN_ID_URL_RE.search(details_url)
            run_id = int(m_run.group(1)) if m_run else None

            is_failed = conclusion in HARD_FAIL_CONCLUSIONS or conclusion == "cancelled"
            is_stalled = (
                status in PENDING_STATUSES
                and not conclusion
                and minutes_since(chk.get("startedAt")) >= STALL_MINUTES
            )
            if not is_failed and not is_stalled:
                continue

            pr_had_check_issue = True
            if run_id is not None:
                if run_id in seen_pr_runs:
                    continue
                seen_pr_runs.add(run_id)
                handled_run_ids.add(run_id)
                run_info = fetch_run_details(run_id, run_cache)
                attempt = int(run_info.get("attempt") or 1)
                eff_conc = (run_info.get("conclusion") or conclusion or status).lower()
                eff_wf = run_info.get("workflowName") or wf_name
                eff_url = run_info.get("url") or details_url
                log_snippet = fetch_failed_log_snippet(run_id) if eff_conc in HARD_FAIL_CONCLUSIONS else []
                diag = diagnose_run_failure(run_info if run_info.get("jobs") else {"conclusion": eff_conc, "status": status}, log_snippet)

                # Try ONE automatic restart on first failure/cancellation
                if is_failed and attempt < MAX_AUTO_ATTEMPTS:
                    r_status, r_detail = attempt_restart_run(
                        run_id, eff_conc, dry_run, allow_restart, restart_counter["count"]
                    )
                    if r_status == "restarted":
                        restart_counter["count"] += 1
                        restarted_records.append({
                            "run_id": run_id,
                            "workflow_name": eff_wf,
                            "pr_number": pr_num,
                            "head_branch": head_branch,
                            "conclusion": eff_conc,
                            "attempt": attempt,
                            "url": eff_url,
                            "diagnosis": diag["cause"],
                            "detail": r_detail,
                        })
                        continue
                else:
                    if is_stalled:
                        r_status = "not_restarted_stalled"
                        r_detail = f"Run has been stuck in `{status}` for over {STALL_MINUTES} minutes."
                    else:
                        r_status = "already_retried"
                        r_detail = f"Run already failed on attempt {attempt} (max auto-restart limit reached)."

                kind = "pr-check-stalled" if is_stalled else "pr-check-failed"
                fp = make_fingerprint([WATCHDOG_SLUG, kind, f"pr-{pr_num}", eff_wf, head_sha])
                incidents.append({
                    "kind": kind,
                    "fingerprint": fp,
                    "title": f"[{WATCHDOG_TITLE}] PR #{pr_num}: '{eff_wf}' {eff_conc}",
                    "headline": f"PR #{pr_num} check '{eff_wf}' did not pass (`{eff_conc}`)",
                    "pr_number": pr_num,
                    "pr_title": pr_title,
                    "pr_url": pr_url,
                    "workflow_name": eff_wf,
                    "head_branch": head_branch,
                    "head_sha": head_sha,
                    "run_id": run_id,
                    "run_url": eff_url,
                    "attempt": attempt,
                    "conclusion": eff_conc,
                    "diagnosis": diag["cause"],
                    "failing_jobs": diag["failing_jobs"],
                    "failing_steps": diag["failing_steps"],
                    "log_snippet": log_snippet,
                    "restart_status": r_status,
                    "restart_detail": r_detail,
                })
            else:
                fp = make_fingerprint([WATCHDOG_SLUG, "pr-check-failed", f"pr-{pr_num}", wf_name, head_sha])
                incidents.append({
                    "kind": "pr-check-failed",
                    "fingerprint": fp,
                    "title": f"[{WATCHDOG_TITLE}] PR #{pr_num}: '{wf_name}' {conclusion or status}",
                    "headline": f"PR #{pr_num} check '{wf_name}' did not pass",
                    "pr_number": pr_num,
                    "pr_title": pr_title,
                    "pr_url": pr_url,
                    "workflow_name": wf_name,
                    "head_branch": head_branch,
                    "head_sha": head_sha,
                    "run_url": details_url,
                    "conclusion": conclusion or status,
                    "diagnosis": f"Check `{wf_name}` ended with `{conclusion or status}` on PR #{pr_num}.",
                    "restart_status": "not_applicable",
                    "restart_detail": "No GitHub Actions run ID found in check details URL.",
                })

        # 3. Open non-draft PR blocked from merging without a failing CI check or conflict
        if (
            not is_draft
            and not pr_had_check_issue
            and mergeable != "CONFLICTING"
            and merge_state == "BLOCKED"
        ):
            fp = make_fingerprint([WATCHDOG_SLUG, "pr-blocked", f"pr-{pr_num}", head_sha])
            incidents.append({
                "kind": "pr-blocked",
                "fingerprint": fp,
                "title": f"[{WATCHDOG_TITLE}] PR #{pr_num} is blocked from merging ({head_branch})",
                "headline": f"Pull Request #{pr_num} is blocked from going through",
                "pr_number": pr_num,
                "pr_title": pr_title,
                "pr_url": pr_url,
                "head_branch": head_branch,
                "head_sha": head_sha,
                "conclusion": merge_state,
                "diagnosis": (
                    f"Pull Request #{pr_num} (`{head_branch}`) is in `BLOCKED` state "
                    "(for example, waiting on a required review, required status check, or branch protection rule)."
                ),
                "restart_status": "not_applicable",
                "restart_detail": "Repository/review requirements must be satisfied before merging.",
            })

    return incidents, restarted_records


def inspect_workflow_runs(
    recent_runs,
    open_pr_by_branch,
    trigger_run_id,
    run_cache,
    handled_run_ids,
    dry_run,
    allow_restart,
    restart_counter,
):
    incidents = []
    restarted_records = []

    candidates = []
    seen_latest = set()

    # Always prioritize the exact run that triggered workflow_run (if any)
    if trigger_run_id:
        trig = fetch_run_details(trigger_run_id, run_cache)
        if trig and trig.get("databaseId") and trig.get("workflowName") not in SELF_WORKFLOW_NAMES:
            candidates.append(trig)
            seen_latest.add((trig.get("workflowName"), trig.get("headBranch")))

    # Add latest run per (workflowName, headBranch) from recent history
    for run in recent_runs:
        wf_name = run.get("workflowName") or ""
        if not wf_name or wf_name in SELF_WORKFLOW_NAMES:
            continue
        key = (wf_name, run.get("headBranch") or "")
        if key in seen_latest:
            continue
        seen_latest.add(key)
        candidates.append(run)

    for run in candidates:
        run_id = run.get("databaseId")
        if not run_id or run_id in handled_run_ids:
            continue
        wf_name = run.get("workflowName") or "Workflow"
        event = (run.get("event") or "").lower()
        head_branch = run.get("headBranch") or ""
        head_sha = run.get("headSha") or ""
        status = (run.get("status") or "").lower()
        conclusion = (run.get("conclusion") or "").lower()
        attempt = int(run.get("attempt") or 1)

        # Skip pull_request runs whose PR has already been merged or closed
        linked_pr = open_pr_by_branch.get(head_branch)
        if event in ("pull_request", "pull_request_target") and linked_pr is None:
            continue
        # If an open PR moved on to a newer commit, skip the superseded run
        if linked_pr is not None and head_sha and linked_pr.get("headRefOid") and head_sha != linked_pr.get("headRefOid"):
            continue

        is_hard_fail = conclusion in HARD_FAIL_CONCLUSIONS
        is_important_cancel = conclusion == "cancelled" and (event == "release" or linked_pr is not None)
        is_stalled = (
            status in PENDING_STATUSES
            and not conclusion
            and minutes_since(run.get("updatedAt") or run.get("createdAt")) >= STALL_MINUTES
        )
        if not (is_hard_fail or is_important_cancel or is_stalled):
            continue

        handled_run_ids.add(run_id)
        full_info = fetch_run_details(run_id, run_cache)
        if full_info.get("workflowName"):
            wf_name = full_info["workflowName"]
        if full_info.get("attempt"):
            attempt = int(full_info["attempt"])
        eff_conc = (full_info.get("conclusion") or conclusion or status).lower()
        eff_url = full_info.get("url") or run.get("url") or ""
        log_snippet = fetch_failed_log_snippet(run_id) if eff_conc in HARD_FAIL_CONCLUSIONS else []
        diag = diagnose_run_failure(full_info if full_info.get("jobs") else run, log_snippet)

        if (is_hard_fail or is_important_cancel) and attempt < MAX_AUTO_ATTEMPTS:
            r_status, r_detail = attempt_restart_run(
                run_id, eff_conc, dry_run, allow_restart, restart_counter["count"]
            )
            if r_status == "restarted":
                restart_counter["count"] += 1
                restarted_records.append({
                    "run_id": run_id,
                    "workflow_name": wf_name,
                    "pr_number": linked_pr.get("number") if linked_pr else None,
                    "head_branch": head_branch,
                    "conclusion": eff_conc,
                    "attempt": attempt,
                    "url": eff_url,
                    "diagnosis": diag["cause"],
                    "detail": r_detail,
                })
                continue
        else:
            if is_stalled:
                r_status = "not_restarted_stalled"
                r_detail = f"Run has been stuck in `{status}` for over {STALL_MINUTES} minutes."
            else:
                r_status = "already_retried"
                r_detail = f"Run still failed on attempt {attempt} after automatic retry."

        kind = "workflow-stalled" if is_stalled else "workflow-failed"
        fp = make_fingerprint([WATCHDOG_SLUG, kind, wf_name, head_branch, head_sha or run_id])
        pr_prefix = f"PR #{linked_pr['number']} " if linked_pr else ""
        incidents.append({
            "kind": kind,
            "fingerprint": fp,
            "title": f"[{WATCHDOG_TITLE}] {pr_prefix}'{wf_name}' {eff_conc} on {head_branch or event}",
            "headline": f"Workflow '{wf_name}' failed on `{head_branch or event}` (`{eff_conc}`)",
            "pr_number": linked_pr.get("number") if linked_pr else None,
            "pr_title": linked_pr.get("title") if linked_pr else None,
            "pr_url": linked_pr.get("url") if linked_pr else None,
            "workflow_name": wf_name,
            "head_branch": head_branch,
            "head_sha": head_sha,
            "run_id": run_id,
            "run_url": eff_url,
            "attempt": attempt,
            "conclusion": eff_conc,
            "diagnosis": diag["cause"],
            "failing_jobs": diag["failing_jobs"],
            "failing_steps": diag["failing_steps"],
            "log_snippet": log_snippet,
            "restart_status": r_status,
            "restart_detail": r_detail,
        })

    return incidents, restarted_records


def write_reports(open_prs, recent_runs, restarted, incidents, opened_urls, status_msg, log_dir):
    ts = utc_now().strftime("%Y-%m-%d %H:%M:%S UTC")
    counts = collections.Counter(item["kind"] for item in incidents)

    md_lines = [
        f"# {WATCHDOG_TITLE}",
        "",
        f"- **Timestamp:** {ts}",
        f"- **Open PRs inspected:** {len(open_prs)}",
        f"- **Recent workflow runs scanned:** {len(recent_runs)}",
        f"- **Auto-restarted runs:** {len(restarted)}",
        f"- **Unresolved incidents diagnosed:** {len(incidents)}",
        f"- **Watchdog status:** {status_msg}",
    ]
    if opened_urls:
        md_lines.append(f"- **Issues opened this run:** {len(opened_urls)}")
        for url in opened_urls:
            md_lines.append(f"  - {url}")
    md_lines.append("")

    if restarted:
        md_lines += [
            "## Auto-Restarted Runs",
            "",
            "| Workflow | Branch / PR | Previous Result | Run | Diagnosis |",
            "|----------|-------------|-----------------|-----|-----------|",
        ]
        for rec in restarted:
            ref = f"PR #{rec['pr_number']} (`{rec['head_branch']}`)" if rec.get("pr_number") else f"`{rec['head_branch']}`"
            diag_safe = str(rec["diagnosis"]).replace("|", "\\|").replace("\n", " ")[:160]
            md_lines.append(
                f"| `{rec['workflow_name']}` | {ref} | `{rec['conclusion']}` (attempt {rec['attempt']}) "
                f"| [{rec['run_id']}]({rec['url']}) | {diag_safe} |"
            )
        md_lines.append("")

    if incidents:
        md_lines += [
            "## Diagnosed Incidents",
            "",
            "| Category | Workflow / PR | Result | Diagnosis |",
            "|----------|---------------|--------|-----------|",
        ]
        for item in incidents:
            target = item.get("workflow_name") or (f"PR #{item['pr_number']}" if item.get("pr_number") else item.get("head_branch", ""))
            diag_safe = str(item["diagnosis"]).replace("|", "\\|").replace("\n", " ")[:180]
            md_lines.append(
                f"| `{item['kind']}` | `{target}` | `{item.get('conclusion', '')}` | {diag_safe} |"
            )
        md_lines.append("")
    elif not restarted:
        md_lines.append("All open pull requests and recent workflow runs look healthy.")

    md_text = "\n".join(md_lines) + "\n"

    if log_dir:
        out_dir = pathlib.Path(log_dir)
        out_dir.mkdir(parents=True, exist_ok=True)
        (out_dir / f"watchdog-report-{WATCHDOG_SLUG}.md").write_text(md_text, encoding="utf-8")
        payload = {
            "watchdog": WATCHDOG_SLUG,
            "title": WATCHDOG_TITLE,
            "timestamp_utc": ts,
            "open_prs_checked": len(open_prs),
            "recent_runs_scanned": len(recent_runs),
            "status": status_msg,
            "restarted_runs": restarted,
            "counts_by_kind": dict(counts),
            "opened_issues": opened_urls,
            "incidents": incidents,
        }
        (out_dir / f"watchdog-report-{WATCHDOG_SLUG}.json").write_text(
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
    dry_run = "--dry-run" in sys.argv or os.environ.get("WATCHDOG_DRY_RUN", "").lower() == "true"
    allow_restart = (
        "--no-restart" not in sys.argv
        and os.environ.get("WATCHDOG_AUTO_RESTART", "true").lower() != "false"
    )
    log_dir = os.environ.get("WATCHDOG_LOG_DIR", "")
    for idx, arg in enumerate(sys.argv[1:], 1):
        if arg == "--log-dir" and idx + 1 < len(sys.argv):
            log_dir = sys.argv[idx + 1]
    if not log_dir:
        runner_tmp = os.environ.get("RUNNER_TEMP")
        if runner_tmp:
            log_dir = str(pathlib.Path(runner_tmp) / "watchdog-logs")

    trigger_run_id = os.environ.get("TRIGGER_RUN_ID", "").strip()
    trigger_conclusion = os.environ.get("TRIGGER_CONCLUSION", "").strip().lower()
    if trigger_run_id and trigger_conclusion == "success":
        print(f"[{WATCHDOG_SLUG}] Triggering run {trigger_run_id} succeeded; running quick open-PR health check only.")
        trigger_run_id = ""

    open_prs = []
    recent_runs = []
    restarted = []
    incidents = []
    opened_urls = []

    try:
        pr_fields = (
            "number,title,headRefName,headRefOid,mergeable,mergeStateStatus,"
            "statusCheckRollup,url,createdAt,updatedAt,isDraft"
        )
        open_prs = run_gh_json(
            ["pr", "list", "--state", "open", "--limit", str(PR_SCAN_LIMIT), "--json", pr_fields],
            timeout=45,
        )
        run_fields = (
            "databaseId,workflowName,event,status,conclusion,headBranch,"
            "headSha,url,createdAt,updatedAt,attempt"
        )
        recent_runs = run_gh_json(
            ["run", "list", "--limit", str(RUN_SCAN_LIMIT), "--json", run_fields],
            timeout=45,
        )
    except Exception as exc:
        msg = f"fallback_logged (GitHub API query failed: {type(exc).__name__}: {str(exc)[:140]})"
        print(f"[{WATCHDOG_SLUG}] {msg}")
        write_reports(open_prs, recent_runs, restarted, incidents, opened_urls, msg, log_dir)
        return

    open_pr_by_branch = {
        pr.get("headRefName"): pr for pr in open_prs if pr.get("headRefName")
    }
    run_cache = {}
    handled_run_ids = set()
    restart_counter = {"count": 0}

    pr_incidents, pr_restarts = inspect_open_prs(
        open_prs, run_cache, handled_run_ids, dry_run, allow_restart, restart_counter
    )
    run_incidents, run_restarts = inspect_workflow_runs(
        recent_runs,
        open_pr_by_branch,
        trigger_run_id,
        run_cache,
        handled_run_ids,
        dry_run,
        allow_restart,
        restart_counter,
    )

    restarted = pr_restarts + run_restarts
    # Deduplicate incidents by fingerprint within this sweep
    dedup_incidents = []
    seen_fps = set()
    for inc in pr_incidents + run_incidents:
        if inc["fingerprint"] not in seen_fps:
            seen_fps.add(inc["fingerprint"])
            dedup_incidents.append(inc)
    incidents = dedup_incidents

    print(
        f"[{WATCHDOG_SLUG}] Checked {len(open_prs)} open PR(s) & {len(recent_runs)} recent run(s): "
        f"{len(restarted)} auto-restarted, {len(incidents)} incident(s)."
    )

    if dry_run:
        for rec in restarted:
            print(f"  [restarted] {rec['workflow_name']} run={rec['run_id']} :: {rec['diagnosis']}")
        for inc in incidents:
            print(f"  [{inc['kind']}] {inc['title']} :: {inc['diagnosis']}")
        write_reports(
            open_prs,
            recent_runs,
            restarted,
            incidents,
            opened_urls,
            "dry-run (no restarts executed, no issues opened)",
            log_dir,
        )
        return

    if not incidents:
        status = (
            f"restarted {len(restarted)} failed run(s); no issues needed"
            if restarted
            else "clean (all open PRs and recent runs healthy)"
        )
        write_reports(open_prs, recent_runs, restarted, incidents, opened_urls, status, log_dir)
        return

    try:
        known = load_known_fingerprints()
        new_incidents = [inc for inc in incidents if inc["fingerprint"] not in known]

        if not new_incidents:
            status = (
                f"restarted {len(restarted)} run(s); all {len(incidents)} incident(s) already tracked"
                if restarted
                else f"all {len(incidents)} incident(s) already tracked in existing issues"
            )
            print(f"[{WATCHDOG_SLUG}] {status}")
            write_reports(open_prs, recent_runs, restarted, incidents, opened_urls, status, log_dir)
            return

        lbl_rc, _, lbl_err = run_gh(
            [
                "label",
                "create",
                ISSUE_LABEL,
                "--force",
                "--color",
                LABEL_COLOR,
                "--description",
                "Automated PR & CI failure diagnosis from PR & CI Watchdog",
            ],
            timeout=30,
        )
        if lbl_rc != 0:
            print(f"[{WATCHDOG_SLUG}] Note: could not ensure label {ISSUE_LABEL}: {lbl_err.strip()}")

        failures = []
        for inc in new_incidents[:MAX_NEW_ISSUES]:
            body = format_incident_issue(inc)
            cmd = ["issue", "create", "--title", inc["title"][:240], "--body-file", "-"]
            if lbl_rc == 0:
                cmd += ["--label", ISSUE_LABEL]
            rc, out, err = run_gh(cmd, input_text=body, timeout=30)
            if rc == 0:
                url = out.strip().splitlines()[-1] if out.strip() else "(created)"
                opened_urls.append(url)
                print(f"[{WATCHDOG_SLUG}] Opened issue: {url}")
            else:
                err_txt = err.strip() or f"exit {rc}"
                failures.append(err_txt)
                print(f"[{WATCHDOG_SLUG}] Fallback log: gh issue create failed ({err_txt})")

        if len(new_incidents) > MAX_NEW_ISSUES:
            print(f"[{WATCHDOG_SLUG}] {len(new_incidents) - MAX_NEW_ISSUES} more incident(s) deferred to next run.")

        if failures and not opened_urls:
            status = f"fallback_logged (issue creation unavailable: {failures[0][:120]})"
        elif failures:
            status = f"partial ({len(opened_urls)} issues opened, {len(failures)} fallback-logged)"
        else:
            status = f"restarted {len(restarted)} run(s); opened {len(opened_urls)} new issue(s)"

        write_reports(open_prs, recent_runs, restarted, incidents, opened_urls, status, log_dir)
    except Exception as exc:
        msg = f"fallback_logged ({type(exc).__name__}: {str(exc)[:120]})"
        print(f"[{WATCHDOG_SLUG}] Issue filing unavailable ({exc}); saving full report to fallback logs.")
        write_reports(open_prs, recent_runs, restarted, incidents, opened_urls, msg, log_dir)


if __name__ == "__main__":
    main()
