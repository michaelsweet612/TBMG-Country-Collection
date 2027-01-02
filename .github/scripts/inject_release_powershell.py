"""Ensures every GitHub Release includes the PowerShell one-line updater block.

Usage:
    python3 .github/scripts/inject_release_powershell.py [--tag TAG] [--dry-run]

When triggered on a new (or edited) GitHub Release, checks whether the release
notes already contain the Quick Update Everything (PowerShell One-Liner) block.
- If the block is missing, inserts it at the top of the release notes.
- If a managed block (delimited by HTML comment markers) exists and is out of
  date, updates it in place.
- If the block is already up to date (or manually present in an older release),
  exits cleanly without editing to guarantee idempotency.
"""
import argparse
import os
import re
import subprocess
import sys
import tempfile

START_MARKER = "<!-- tbmg-powershell-updater:start -->"
END_MARKER = "<!-- tbmg-powershell-updater:end -->"
DEFAULT_REPO = "michaelsweet612/TBMG-Country-Collection"


def build_updater_block(repo):
    cmd = (
        "$ErrorActionPreference='Stop'; "
        "[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; "
        "if(Get-Process gmod -ErrorAction SilentlyContinue){"
        "Write-Warning 'Close Garrys Mod first, then re-run this command.'; return}; "
        "$libs=@('C:\\Program Files (x86)\\Steam','C:\\Program Files\\Steam'); "
        "$vdf='C:\\Program Files (x86)\\Steam\\steamapps\\libraryfolders.vdf'; "
        "if(Test-Path $vdf){$libs+=([regex]::Matches((Get-Content $vdf -Raw),"
        "'\"path\"\\s+\"([^\"]+)\"')|%{$_.Groups[1].Value -replace '\\\\\\\\','\\'})}; "
        "$addons=$libs|Select-Object -Unique|ForEach-Object{"
        "Join-Path $_ 'steamapps\\common\\GarrysMod\\garrysmod\\addons'}|"
        "Where-Object{Test-Path $_}|Select-Object -First 1; "
        "if(-not $addons){throw 'Could not find GarrysMod\\garrysmod\\addons automatically.'}; "
        f"$rel=Invoke-RestMethod 'https://api.github.com/repos/{repo}/releases/latest' "
        "-Headers @{'User-Agent'='TBMG-Updater'}; "
        "$asset=$rel.assets|Where-Object{$_.name -eq 'npc_grigori_brother.zip'}|Select-Object -First 1; "
        "if(-not $asset){throw 'npc_grigori_brother.zip not found on latest release.'}; "
        "$zip=Join-Path $env:TEMP 'npc_grigori_brother_latest.zip'; "
        "$dst=Join-Path $addons 'npc_grigori_brother'; "
        "Write-Host \"Downloading $($rel.tag_name)...\" -ForegroundColor Cyan; "
        "Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip -UseBasicParsing; "
        "if(Test-Path $dst){Remove-Item $dst -Recurse -Force}; "
        "New-Item -ItemType Directory -Path $dst -Force|Out-Null; "
        "Write-Host \"Extracting to $dst...\" -ForegroundColor Cyan; "
        "Expand-Archive -Path $zip -DestinationPath $dst -Force; "
        "Remove-Item $zip -Force; "
        "Write-Host \"Updated TBMG Country Collection to $($rel.tag_name)!\" -ForegroundColor Green"
    )
    return (
        f"{START_MARKER}\n"
        "### Quick Update Everything (PowerShell One-Liner)\n"
        "Close Garry's Mod, open **PowerShell**, and paste this command to automatically "
        "download the latest release and update `garrysmod\\addons\\npc_grigori_brother` "
        "(auto-detects your Steam library across drives):\n\n"
        "```powershell\n"
        f"{cmd}\n"
        "```\n"
        f"{END_MARKER}"
    )


def inject_block(body, block):
    normalized = (body or "").replace("\r\n", "\n")

    # 1. If managed markers exist, replace in place (idempotent if already matching).
    pattern = re.compile(
        re.escape(START_MARKER) + r".*?" + re.escape(END_MARKER),
        re.DOTALL,
    )
    if pattern.search(normalized):
        return pattern.sub(lambda _m: block, normalized, count=1)

    # 2. If an older release already has a manual PowerShell updater block, leave it alone.
    if (
        "Quick Update Everything (PowerShell One-Liner)" in normalized
        or "npc_grigori_brother_latest.zip" in normalized
    ):
        return normalized

    # 3. Insert right after a leading "## What's New ..." heading if present, else at top.
    stripped = normalized.lstrip("\n")
    if not stripped:
        return block + "\n"

    heading_match = re.match(r"^(##\s+What's New[^\n]*\n+)", stripped)
    if heading_match:
        prefix = heading_match.group(1).rstrip("\n")
        rest = stripped[heading_match.end():].lstrip("\n")
        return f"{prefix}\n\n{block}\n\n{rest}"

    return f"{block}\n\n{stripped}"


def run_gh(args):
    return subprocess.run(["gh", *args], check=True, text=True, capture_output=True)


def resolve_tag(explicit_tag):
    tag = (explicit_tag or "").strip()
    if tag:
        return tag
    res = run_gh(["release", "view", "--json", "tagName", "--jq", ".tagName"])
    resolved = res.stdout.strip()
    if not resolved:
        raise RuntimeError("Could not determine latest release tag.")
    return resolved


def write_summary(lines):
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if not summary_path:
        return
    with open(summary_path, "a", encoding="utf-8") as fh:
        fh.write("\n".join(lines) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", default=os.environ.get("RELEASE_TAG", ""), help="Release tag (blank = latest)")
    parser.add_argument("--repo", default=os.environ.get("GITHUB_REPOSITORY", DEFAULT_REPO), help="owner/repo")
    parser.add_argument("--dry-run", action="store_true", help="Check and print status without editing the release")
    args = parser.parse_args()

    repo = args.repo.strip() or DEFAULT_REPO
    tag = resolve_tag(args.tag)
    current_body = run_gh(["release", "view", tag, "--json", "body", "--jq", ".body"]).stdout
    block = build_updater_block(repo)
    updated_body = inject_block(current_body, block)

    if updated_body == current_body.replace("\r\n", "\n"):
        msg = f"[release-powershell-updater] Release {tag} already has the PowerShell updater command; no changes needed."
        print(msg)
        write_summary(["### Release PowerShell Updater", f"- **Release:** `{tag}`", "- **Status:** Already present (no changes needed)."])
        return 0

    if args.dry_run:
        print(f"[release-powershell-updater] DRY RUN: would inject PowerShell updater into release {tag}.")
        return 0

    with tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".md", delete=False) as tmp:
        tmp.write(updated_body)
        tmp_path = tmp.name

    try:
        run_gh(["release", "edit", tag, "--notes-file", tmp_path])
    finally:
        if os.path.exists(tmp_path):
            os.remove(tmp_path)

    print(f"[release-powershell-updater] Injected PowerShell updater command into release {tag}.")
    write_summary(["### Release PowerShell Updater", f"- **Release:** `{tag}`", "- **Status:** Added Quick Update Everything (PowerShell One-Liner) section."])
    return 0


if __name__ == "__main__":
    sys.exit(main())
