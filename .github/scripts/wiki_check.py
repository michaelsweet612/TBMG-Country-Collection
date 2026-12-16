"""Check the wiki pages for problems.

    python .github/scripts/wiki_check.py                 # the pages in docs/wiki
    python .github/scripts/wiki_check.py path/to/wiki    # any other folder of pages
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
PAGE_LIMIT = 5000          # GitHub's limit for the files in a wiki


def check(folder):
    problems = []
    pages = sorted(folder.glob("*.md"))
    names = {p.stem for p in pages}
    if not pages:
        return ["there are no pages"]
    if len(pages) > PAGE_LIMIT:
        problems.append(f"{len(pages)} pages, more than the {PAGE_LIMIT} a wiki can hold")

    seen = {}
    for page in pages:
        if not re.fullmatch(r"[A-Za-z0-9_-]+\.md", page.name):
            problems.append(f"{page.name}: the file name has spaces or odd characters")
        other = seen.setdefault(page.name.lower(), page.name)
        if other != page.name:
            problems.append(f"{page.name}: same name as {other} apart from capitals")

        text = page.read_text(encoding="utf-8", errors="replace")
        if len(text.strip()) < 20 and page.stem != "_Footer":
            problems.append(f"{page.name}: the page is nearly empty")
        for number, line in enumerate(text.splitlines(), 1):
            if "—" in line or "–" in line:
                problems.append(f"{page.name}:{number}: has a long dash")
        for target in re.findall(r"\]\(([A-Za-z0-9_-]+)\)", text):
            if target not in names:
                problems.append(f"{page.name}: links to {target}, which does not exist")
    return problems


def check_against_code(folder):
    """Prices and setting names written in the wiki should still match the code."""
    problems = []
    code = "".join(p.read_text(encoding="utf-8", errors="replace") for p in ROOT.glob("lua/**/*.lua"))

    prices = folder / "Shop-Price-List.md"
    if prices.exists():
        real = {(name, int(price)) for name, price in re.findall(r'name\s*=\s*"([^"]+)",\s*price\s*=\s*(\d+)', code)}
        real_names = {name for name, _ in real}
        for name, price in re.findall(r"^\| ([^|]+?) \| \$([\d,]+) \|$", prices.read_text(encoding="utf-8"), re.M):
            if name in real_names and (name, int(price.replace(",", ""))) not in real:
                problems.append(f"Shop-Price-List.md: the price of {name} no longer matches the code")

    settings = folder / "Settings-Reference.md"
    if settings.exists():
        for name in re.findall(r"^\| `(\w+)` \|", settings.read_text(encoding="utf-8"), re.M):
            if f'"{name}"' not in code and not (name.startswith("tbmg_bg_") and f'"{name[8:]}"' in code):
                problems.append(f"Settings-Reference.md: {name} is no longer in the code")
    return problems


if __name__ == "__main__":
    folder = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "docs" / "wiki"
    found = check(folder) + check_against_code(folder)
    for problem in found[:200]:
        print(problem)
    print(f"Checked {len(list(folder.glob('*.md')))} pages. Problems: {len(found)}")
    sys.exit(1 if found else 0)
