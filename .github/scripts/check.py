"""Quick checks for mistakes that have broken the addon before.

Run from the top of the repo:  python .github/scripts/check.py
"""
import json
import pathlib
import py_compile
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
problems = []


def lua_files():
    return sorted([*ROOT.glob("lua/**/*.lua"), *ROOT.glob("gamemodes/**/*.lua")])


def without_comments(text):
    text = re.sub(r"--\[(=*)\[.*?\]\1\]|/\*.*?\*/", lambda m: "\n" * m.group().count("\n"), text, flags=re.S)
    return re.sub(r"(--|//).*", "", text)


def is_client(path):
    return path.name == "cl_init.lua" or "client" in path.parts or path.name.startswith("cl_")


networked = set()
started = {}
for path in lua_files():
    name = path.relative_to(ROOT).as_posix()
    code = without_comments(path.read_text(encoding="utf-8", errors="replace"))
    networked.update(re.findall(r"""util\.AddNetworkString\(\s*["']([^"']+)["']""", code))
    for message in re.findall(r"""net\.Start\(\s*["']([^"']+)["']\s*[,)]""", code):
        started.setdefault(message, name)
    if is_client(path):
        for number, line in enumerate(code.splitlines(), 1):
            if ":Health()" in line:
                problems.append(f"{name}:{number}: client code should not call :Health()")

for message, name in sorted(started.items()):
    if message not in networked:
        problems.append(f"{name}: net message '{message}' is never added with util.AddNetworkString")

try:
    json.loads((ROOT / "addon.json").read_text(encoding="utf-8"))
except ValueError as error:
    problems.append(f"addon.json: {error}")

for path in sorted(ROOT.glob("tools/**/*.py")):
    try:
        py_compile.compile(str(path), doraise=True)
    except py_compile.PyCompileError as error:
        problems.append(f"{path.relative_to(ROOT).as_posix()}: {error.msg.strip()}")

for problem in problems:
    print(problem)
print(f"Checked {len(lua_files())} Lua files. Problems: {len(problems)}")
sys.exit(1 if problems else 0)
