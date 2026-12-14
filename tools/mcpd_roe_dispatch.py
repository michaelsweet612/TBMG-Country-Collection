"""Officer names, ROE warnings and Dispatch excuse rolls, in Python.

The game itself is all Lua (lua/autorun/server/sv_mcpd_names.lua and
sv_mcpd_roe_commands.lua). This is the same logic for Python tools and tests.
It has no lists of its own: it reads lua/autorun/sh_tbmg_roe_config.lua, so
names, chances and lines only ever need editing there.

Run it to see some examples:  python tools/mcpd_roe_dispatch.py
"""

import os
import random
import re

CONFIG_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                           "..", "lua", "autorun", "sh_tbmg_roe_config.lua")

_TOKEN = re.compile(r'--[^\n]*|"(?:\\.|[^"\\])*"|[{}=,]|-?\d+(?:\.\d+)?|[A-Za-z_]\w*')


def load_config(path=CONFIG_PATH):
    """The TBMG_ROE table as dicts and lists."""
    with open(path, encoding="utf-8") as f:
        text = f.read()
    tokens = [t for t in _TOKEN.findall(text[text.index("TBMG_ROE = {"):]) if not t.startswith("--")]
    pos = 2  # skip "TBMG_ROE ="

    def value():
        nonlocal pos
        token = tokens[pos]
        pos += 1
        if token.startswith('"'):
            return re.sub(r"\\(.)", r"\1", token[1:-1])
        if token != "{":
            return float(token) if "." in token else int(token)
        items, keys = [], {}
        while tokens[pos] != "}":
            if tokens[pos + 1] == "=":
                key = tokens[pos]
                pos += 2
                keys[key] = value()
            else:
                items.append(value())
            if tokens[pos] == ",":
                pos += 1
        pos += 1
        return keys if keys else items

    return value()


CONFIG = load_config()


def _fill(line, officer_name, warnings):
    return line.replace("{officer_name}", officer_name).replace("{warnings}", str(warnings))


def generate_name(taken=(), rng=random, config=CONFIG):
    """A nametag, avoiding the names in `taken` when it can."""
    name = ""
    for _ in range(21):
        if rng.randint(1, 100) <= config["RareChance"]:
            name = rng.choice(config["RareNames"])
        else:
            surnames = config["Surnames"]
            last = rng.choices([s["name"] for s in surnames], [s["weight"] for s in surnames])[0]
            name = rng.choice(config["Prefixes"]) + " " + last
            if rng.randint(1, 100) <= config["SuffixChance"]:
                name += " " + rng.choice(config["Suffixes"])
        if name not in taken:
            break
    return name


class Officer:
    def __init__(self, taken=(), rng=random):
        self.name = generate_name(taken, rng)


class WarningTracker:
    """One player's warnings. `fired` and `wanted_stars` change at the last one."""

    def __init__(self, rng=random, config=CONFIG):
        self.rng, self.config = rng, config
        self.reset()

    def reset(self):
        self.warnings, self.wanted_stars, self.fired = 0, 0, False
        self._next_hit, self._last_excuse, self._repeats = 0.0, None, 0

    def _warn(self, amount=1):
        self.warnings = min(self.config["MaxWarnings"], self.warnings + amount)
        if self.warnings >= self.config["MaxWarnings"]:
            self.fired, self.wanted_stars = True, 5

    def hit_officer(self, officer, now):
        """A hit that didn't kill. Returns Dispatch's line, or None during the cooldown."""
        if self.fired or now < self._next_hit:
            return None
        self._next_hit = now + self.config["OfficerHitCooldown"]
        self._warn()
        return _fill(self.rng.choice(self.config["OfficerHit"]), officer.name, self.warnings)

    def kill_officer(self, officer):
        self._warn(self.config["MaxWarnings"])
        return _fill(self.rng.choice(self.config["OfficerKilled"]), officer.name, self.warnings)

    def excuse_chance(self, index):
        """(% chance, times in a row already used) for excuse number `index`, counting from 0."""
        repeats = self._repeats if index == self._last_excuse else 0
        chance = self.config["Excuses"][index]["chance"] - repeats * self.config["RepeatPenalty"]
        return max(self.config["MinChance"], chance), repeats

    def submit_excuse(self, index):
        """Returns (passed, Dispatch's line)."""
        chance, repeats = self.excuse_chance(index)
        self._last_excuse, self._repeats = index, repeats + 1
        if self.rng.randint(1, 100) <= chance:
            return True, self.config["Excuses"][index].get("clear") or self.rng.choice(self.config["Cleared"])
        self._warn()
        lines = self.config["FailedRepeat"] if repeats else self.config["Failed"]
        return False, _fill(self.rng.choice(lines), "", self.warnings)


if __name__ == "__main__":
    print("Officers:", ", ".join(Officer().name for _ in range(5)))
    tracker, officer = WarningTracker(), Officer()
    print(tracker.hit_officer(officer, 0.0))
    for i in (6, 6):
        passed, line = tracker.submit_excuse(i)
        print(CONFIG["Excuses"][i]["text"], "->", "cleared:" if passed else "warning:", line)
    print(tracker.kill_officer(officer))
