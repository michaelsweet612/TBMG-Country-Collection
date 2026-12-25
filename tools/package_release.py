"""Builds the two zips that go on every release.

usage: python tools/package_release.py [output folder]

npc_grigori_brother.zip              THE FULL MOD. All game files plus README, CHANGELOG, LICENSE and INSTALL.txt
                                     sit directly at the zip root (no inner npc_grigori_brother/ wrapper) so Windows
                                     "Extract All..." creates a single npc_grigori_brother/ folder instead of
                                     double-nesting npc_grigori_brother/npc_grigori_brother/.
npc_grigori_brother_gmpublisher.zip  FOR UPLOADING TO THE WORKSHOP. Separate zip with only game files, checked
                                     against what a GMA allows: a GMA addon rejects anything else, README and
                                     CHANGELOG included.

GitHub's own "Source code" download is neither of these (named after the repository, carries tools and docs).
"""
import os
import re
import subprocess
import sys
import zipfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KEEP = ("lua", "maps", "materials", "models", "sound", "gamemodes", "resource", "particles", "scenes", "scripts")
EXTRA = ("README.md", "CHANGELOG.md", "LICENSE")          # in the full mod only
ALLOWED = re.compile(r"^(addon\.json|lua/.*\.lua|maps/[^/]*\.(bsp|nav|ain)|maps/thumb/[^/]*\.png|materials/.*\.(vmt|vtf|png|jpg)"
                     r"|models/.*\.(mdl|vtx|phy|ani|vvd)|sound/.*\.(wav|mp3|ogg)|gamemodes/[^/]+/[^/]+\.txt"
                     r"|resource/.*|particles/.*\.pcf|scenes/.*\.vcd|scripts/.*)$")
INSTALL = """TBMG's Country Collection: how to install

1. Close Garry's Mod.
2. Right-click npc_grigori_brother.zip -> Extract All... and extract into garrysmod/addons/npc_grigori_brother/
   (Windows Extract All creates the npc_grigori_brother folder automatically; the zip has no extra inner folder).
   Steam > Garry's Mod > Properties > Installed Files > Browse, then open garrysmod, then addons.
3. Check that garrysmod/addons/npc_grigori_brother/lua and .../maps exist directly inside npc_grigori_brother.
4. Start the game. Everything is in the spawn menu under TbMg's Country Collection.
   The maps are tbmg_main_city and tbmg_main_city_optimized.

Do not use GitHub's "Download ZIP" or "Source code" files: the game will not load them.
"""


def game_files():
    out = subprocess.run(["git", "ls-files", "-z"], cwd=REPO, capture_output=True, check=True).stdout.decode().split("\0")
    return [f for f in out if f and (f == "addon.json" or f.split("/")[0] in KEEP)]


def build(path, folder, files, extra=(), notes=None):
    prefix = (folder.rstrip("/") + "/") if folder else ""
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for f in list(files) + list(extra):
            z.write(os.path.join(REPO, f), prefix + f)
        if notes:
            z.writestr(prefix + "INSTALL.txt", notes)
    print(path, len(files) + len(extra), "files,", os.path.getsize(path) // 1048576, "MB")


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else REPO
    files = game_files()
    bad = [f for f in files if not ALLOWED.match(f)]
    if bad:
        raise SystemExit("These can't go in a GMA addon:\n  " + "\n  ".join(bad))
    build(os.path.join(out, "npc_grigori_brother.zip"), "", files,
          [e for e in EXTRA if os.path.isfile(os.path.join(REPO, e))], INSTALL)
    build(os.path.join(out, "npc_grigori_brother_gmpublisher.zip"), "npc_grigori_brother_gmpublisher", files)


if __name__ == "__main__":
    main()
