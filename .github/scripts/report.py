"""Look for possible mistakes and open a GitHub issue about them. Nothing is fixed.

    python .github/scripts/report.py security [--dry-run]
    python .github/scripts/report.py code     [--dry-run]

Each finding is remembered inside the issue that reported it. Close an issue that
is not a real problem and those findings are never reported again.
"""
import collections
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

Finding = collections.namedtuple("Finding", "rule path line text")

RULES = {
    # security
    "runs-text-as-code": ("Text is run as code",
                          "RunString or CompileString runs text as code. If a player or a web page can change that text, they can run anything."),
    "web-request": ("The addon talks to a website",
                    "Make sure you know which website this is and what gets sent."),
    "webhook": ("A webhook address is in the code", "Anyone who reads the code can post to it."),
    "net-without-check": ("A player message is handled without a permission check",
                          "Any player on a server can send this message, even with a changed client. Check what it lets them do."),
    "command-from-text": ("A console command is built from text",
                          "If a player controls part of the text, they may be able to add their own commands."),
    "sql-from-text": ("A database query is built from text", "Text that players control should go through sql.SQLStr."),
    "codeql": ("CodeQL alert", "Found by GitHub code scanning. See the Security tab."),
    # code
    "lua-warning": ("Lua warnings", "Found by glualint."),
    "python-mistake": ("Python mistakes", "Found by pyflakes."),
    "same-hook-twice": ("The same hook name is added twice",
                        "The second one replaces the first, so one of them may never run."),
    "same-function-twice": ("The same function is written twice", "The second one replaces the first."),
    "missing-file": ("A file the code asks for is missing", "The game will show an error, a missing texture or no sound."),
}


def lua_files():
    return sorted([*ROOT.glob("lua/**/*.lua"), *ROOT.glob("gamemodes/**/*.lua")])


def relative(path):
    return path.relative_to(ROOT).as_posix()


def read_lines(path):
    """Lines of a Lua file with the comments blanked out, so line numbers stay right."""
    text = path.read_text(encoding="utf-8", errors="replace")
    text = re.sub(r"--\[(=*)\[.*?\]\1\]|/\*.*?\*/", lambda m: "\n" * m.group().count("\n"), text, flags=re.S)
    return [re.sub(r"(^|\s)(--|//).*", "", line) for line in text.split("\n")]


def block_after(lines, start):
    """The lines of a `name(..., function(...)` call, up to its closing `end)`."""
    indent = len(lines[start]) - len(lines[start].lstrip())
    for stop in range(start + 1, min(start + 400, len(lines))):
        stripped = lines[stop].lstrip()
        if stripped.startswith("end)") and len(lines[stop]) - len(stripped) <= indent:
            return lines[start:stop + 1]
    return lines[start:start + 40]


PERMISSION = re.compile(r"IsAdmin|IsSuperAdmin|IsListenServerHost|SinglePlayer|CanChange|CanUse|Allowed|Permission|Authori[sz]ed|IsOwner|IsServerOwner|OnDuty|DistToSqr|ImprisonedPlayers|GetWantedState", re.I)
POWERFUL = re.compile(r"RunConsoleCommand|game\.CleanUpMap|:Kick\(|:Ban\(|SetWanted|ForceNPCStars|ents\.Create|:Give\(|:Remove\(|SetPos\(|SetHealth\(|AddMoney|SetMoney|:SetInt\(|:SetString\(")


def security_findings():
    for path in lua_files():
        name = relative(path)
        client_only = path.name.startswith("cl_") or "client" in path.parts
        lines = read_lines(path)
        for number, line in enumerate(lines, 1):
            found = []
            if re.search(r"\b(RunString|RunStringEx|CompileString)\s*\(", line):
                found.append("runs-text-as-code")
            if re.search(r"\b(http\.Fetch|http\.Post|HTTP)\s*\(", line):
                found.append("web-request")
            if re.search(r"discord(app)?\.com/api/webhooks/", line):
                found.append("webhook")
            if re.search(r"(game\.ConsoleCommand|:ConCommand)\s*\(.*\.\.", line):
                found.append("command-from-text")
            if re.search(r"sql\.Query\w*\s*\(.*\.\.", line) and "SQLStr" not in line:
                found.append("sql-from-text")
            if not client_only and re.search(r"\bnet\.Receive\s*\(", line):
                body = "\n".join(block_after(lines, number - 1))
                takes_player = re.search(r"function\s*\(\s*\w*\s*,\s*\w+", body)
                if takes_player and POWERFUL.search(body) and not PERMISSION.search(body):
                    found.append("net-without-check")
            for rule in found:
                yield Finding(rule, name, number, line.strip())
    yield from codeql_findings()


def codeql_findings():
    repo = os.environ.get("GITHUB_REPOSITORY")
    if not repo:
        return
    result = subprocess.run(["gh", "api", "--paginate", f"repos/{repo}/code-scanning/alerts?state=open&per_page=100"],
                            capture_output=True, text=True)
    if result.returncode:
        print("Could not read the code scanning alerts:", result.stderr.strip())
        return
    for alert in json.loads(result.stdout or "[]"):
        place = alert["most_recent_instance"]["location"]
        yield Finding("codeql", place["path"], place["start_line"], f"alert {alert['number']}: {alert['rule']['id']}")


def duplicate_findings():
    hooks = collections.defaultdict(list)
    for path in lua_files():
        name = relative(path)
        functions = collections.defaultdict(list)
        lines = read_lines(path)
        whole = "\n".join(lines)
        for number, line in enumerate(lines, 1):
            hook = re.search(r"""\bhook\.Add\(\s*["'](\w+)["']\s*,\s*["']([^"']+)["']\s*,""", line)
            if hook:
                hooks[hook.groups()].append(Finding("same-hook-twice", name, number, line.strip()))
            function = re.match(r"function\s+([\w.:]+)\s*\(", line)
            if function:
                functions[function.group(1)].append(Finding("same-function-twice", name, number, line.strip()))
        for function_name, found in functions.items():
            # saving the old one first and then replacing it is done on purpose
            if not re.search(rf"\blocal\s+\w+\s*=\s*{re.escape(function_name)}(?![\w.:])", whole):
                yield from found[1:]
    for found in hooks.values():
        yield from found[1:]


def missing_file_findings():
    have = {p.relative_to(ROOT).as_posix().lower() for folder in ("materials", "models", "sound")
            for p in ROOT.glob(f"{folder}/**/*") if p.is_file()}
    # these spawn menu pictures are drawn by the game while it runs, so there is no file
    drawn = (ROOT / "lua/autorun/client/cl_tbmg_live_icons.lua").read_text(encoding="utf-8", errors="replace").lower()
    wanted = re.compile(r"""["']((?:models|materials|sound)?/?[\w\-/]*(?:tbmg|npc_grigori_brother|mcpd)[\w\-/]*\.(?:mdl|wav|mp3|vmt|png))["']""", re.I)
    for path in lua_files():
        for number, line in enumerate(read_lines(path), 1):
            for asked in wanted.findall(line):
                key = asked.lower()
                places = [key, "materials/" + key, "sound/" + key]
                if key.startswith("entities/") and re.search(rf"\b{re.escape(pathlib.PurePosixPath(key).stem)}\b", drawn):
                    continue
                if not any(place in have for place in places):
                    yield Finding("missing-file", relative(path), number, asked)


def lua_warning_findings():
    tool = os.environ.get("GLUALINT")
    if not tool:
        print("glualint is not set up here, skipping Lua warnings.")
        return
    config = ROOT / ".github" / "scripts" / "glualint.json"
    result = subprocess.run([tool, "--config", str(config), "lua", "gamemodes"], cwd=ROOT, capture_output=True, text=True)
    for output in (result.stdout + result.stderr).splitlines():
        match = re.match(r"(.+?\.lua): \[(Warning|Error)\] line (\d+), column \d+(?: - line \d+, column \d+)?: (.+)", output)
        if match:
            name, _, number, message = match.groups()
            if message.startswith("Don't use self"):
                continue        # only a naming habit, the code works
            name = name.replace("\\", "/").removeprefix("./")
            source = (ROOT / name).read_text(encoding="utf-8", errors="replace").split("\n")
            line = source[int(number) - 1].strip() if int(number) <= len(source) else ""
            yield Finding("lua-warning", name, int(number), f"{message}  |  {line}")


def python_findings():
    result = subprocess.run([sys.executable, "-m", "pyflakes", "tools", ".github/scripts"], cwd=ROOT, capture_output=True, text=True)
    if "No module named pyflakes" in result.stderr:
        print("pyflakes is not installed here, skipping Python.")
        return
    serious = re.compile(r"undefined name|referenced before assignment|redefinition of|duplicate argument|dictionary key .* repeated|syntax", re.I)
    for output in (result.stdout + result.stderr).splitlines():
        match = re.match(r"(.+?\.py):(\d+):(?:\d+:?)? (.+)", output)
        if match and serious.search(match.group(3)) and "import *" not in match.group(3):
            yield Finding("python-mistake", match.group(1).replace("\\", "/"), int(match.group(2)), match.group(3))


def code_findings():
    yield from duplicate_findings()
    yield from missing_file_findings()
    yield from lua_warning_findings()
    yield from python_findings()


def fingerprint(finding):
    text = finding.text if finding.rule == "codeql" else " ".join(finding.text.split())
    return hashlib.sha1(f"{finding.rule}|{finding.path}|{text}".encode()).hexdigest()[:16]


def already_reported(label):
    result = subprocess.run(["gh", "issue", "list", "--label", label, "--state", "all", "--limit", "1000", "--json", "body"],
                            capture_output=True, text=True, check=True)
    return {mark for issue in json.loads(result.stdout) for mark in re.findall(r"<!-- finding:(\w+) -->", issue["body"])}


def issue_body(kind, rule, path, found):
    repo = os.environ.get("GITHUB_REPOSITORY", "")
    sha = os.environ.get("GITHUB_SHA", "main")
    lines = [RULES[rule][1], "", f"File: `{path}`", ""]
    for finding in found:
        link = f"https://github.com/{repo}/blob/{sha}/{path}#L{finding.line}"
        lines.append(f"- [ ] [line {finding.line}]({link}) <!-- finding:{fingerprint(finding)} -->")
        # security reports are public, so they point at the line and leave the code out
        if kind == "code":
            lines += ["", "  ```", "  " + finding.text.replace("```", "'''")[:300], "  ```"]
    lines += ["", "A machine found this, so it may be wrong. Nothing was changed.",
              "If it is not a real problem, close this issue and it will not be reported again."]
    return "\n".join(lines)


def main():
    kind = sys.argv[1]
    dry_run = "--dry-run" in sys.argv
    findings = list(security_findings() if kind == "security" else code_findings())
    label = f"{kind}-check"
    known = set() if dry_run else already_reported(label)

    groups = collections.defaultdict(dict)
    for finding in findings:
        mark = fingerprint(finding)
        if mark not in known:
            groups[(finding.rule, finding.path)].setdefault(mark, finding)

    counts = collections.Counter(f.rule for f in findings)
    print(f"{len(findings)} findings: {dict(counts)}")
    print(f"{len(groups)} issues would be needed for new ones.")

    if dry_run:
        for (rule, path), found in sorted(groups.items()):
            for finding in list(found.values())[:5]:
                print(f"  {rule}  {path}:{finding.line}  {finding.text[:150] if kind == 'code' else ''}")
        return

    colour = "d93f0b" if kind == "security" else "fbca04"
    subprocess.run(["gh", "label", "create", label, "--force", "--color", colour,
                    "--description", f"Opened by the {kind} check"], check=True)
    for (rule, path), found in sorted(groups.items())[:MAX_NEW_ISSUES]:
        title = f"{'Security' if kind == 'security' else 'Code'} check: {RULES[rule][0]} in {pathlib.PurePosixPath(path).name}"
        body = issue_body(kind, rule, path, list(found.values())[:MAX_LINES_PER_ISSUE])
        subprocess.run(["gh", "issue", "create", "--title", title, "--label", label, "--body-file", "-"],
                       input=body, text=True, check=True)
    if len(groups) > MAX_NEW_ISSUES:
        print(f"{len(groups) - MAX_NEW_ISSUES} more will be opened on the next run.")


if __name__ == "__main__":
    main()
