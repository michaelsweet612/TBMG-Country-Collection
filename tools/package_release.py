"""Builds npc_grigori_brother.zip, the file players download from a release.

usage: python tools/package_release.py [output folder]

The zip holds one folder called npc_grigori_brother (what the game needs) with only the game files in it
(lua, maps, materials, models, sound, gamemodes, addon.json). GitHub's own "Source code" download is NOT
this: it is named after the repository and carries the tools and docs, and the game will not load it.
"""
import os
import subprocess
import sys
import zipfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FOLDER = "npc_grigori_brother"
KEEP = ("lua", "maps", "materials", "models", "sound", "gamemodes")


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else REPO
    files = subprocess.run(["git", "ls-files", "-z"], cwd=REPO, capture_output=True, check=True).stdout.decode().split("\0")
    path = os.path.join(out, FOLDER + ".zip")
    count = 0
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for f in files:
            if f and (f == "addon.json" or f.split("/")[0] in KEEP):
                z.write(os.path.join(REPO, f), FOLDER + "/" + f)
                count += 1
    print(path, count, "files,", os.path.getsize(path) // 1048576, "MB")


if __name__ == "__main__":
    main()
