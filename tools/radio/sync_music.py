"""Sync & transcode C:\\Users\\Michael\\Music radio folders into Garry's Mod MP3 assets + Lua catalog!

Folders mapped:
  - C:\\Users\\Michael\\Music\\TBMG Music            -> sound/tbmg/radio/music/      (96k stereo MP3)
  - C:\\Users\\Michael\\Music\\TbMG advertisement    -> sound/tbmg/radio/ads/        (64k mono MP3)
  - C:\\Users\\Michael\\Music\\News stations in TBMG -> sound/tbmg/radio/news/       (64k mono MP3)
  - C:\\Users\\Michael\\Music\\Interviews in tbmg    -> sound/tbmg/radio/interview/  (48k mono MP3)

Also writes `lua/autorun/sh_tbmg_radio_catalog.lua` mapping sanitized MP3 paths to
exact pretty display titles and durations, and supports `--sync-gmod` to push updates
straight into the live Garry's Mod addon directory!

Usage:
    python tools/radio/sync_music.py
    python tools/radio/sync_music.py --sync-gmod
"""
import argparse
import concurrent.futures
import json
import os
import re
import shutil
import subprocess
import sys

import imageio_ffmpeg

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
DEFAULT_SRC = r"C:\Users\Michael\Music"
GMOD_ADDON = r"C:\Program Files (x86)\Steam\steamapps\common\GarrysMod\garrysmod\addons\npc_grigori_brother"
AUDIO_EXTS = {".mp3", ".wav", ".ogg", ".m4a", ".opus", ".flac", ".aac", ".wma", ".webm"}

BUCKETS = [
    ("music",     "TBMG Music",            "96k", 2),
    ("ads",       "TbMG advertisement",    "64k", 1),
    ("news",      "News stations in TBMG", "64k", 1),
    ("interview", "Interviews in tbmg",    "48k", 1),
]


def slugify(stem):
    """Turn any Unicode song title into a clean lowercase ASCII GMA-safe filename stem."""
    s = stem.lower()
    s = re.sub(r"[^a-z0-9]+", "_", s).strip("_")
    if not s:
        s = "track"
    return s[:72].rstrip("_")


def clean_title(stem):
    """Make a clean human-readable display title for the GTA 5 radio HUD."""
    t = stem.replace("_", " ")
    t = re.sub(r"\s+", " ", t).strip()
    return t


def probe_duration(ffmpeg, path):
    """Read track duration in seconds from ffmpeg stderr (no ffprobe binary needed)."""
    r = subprocess.run([ffmpeg, "-i", path], capture_output=True, text=True, encoding="utf-8", errors="ignore")
    m = re.search(r"Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)", r.stderr)
    if not m:
        return 0.0
    return int(m.group(1)) * 3600.0 + int(m.group(2)) * 60.0 + float(m.group(3))


def lua_escape(s):
    return s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ").replace("\r", "")


def encode_one(ffmpeg, src_path, dst_path, bitrate, channels):
    os.makedirs(os.path.dirname(dst_path), exist_ok=True)
    tmp_path = dst_path + ".tmp.mp3"
    cmd = [
        ffmpeg, "-y", "-hide_banner", "-loglevel", "error",
        "-i", src_path,
        "-vn",
        "-ar", "44100",
        "-ac", str(channels),
        "-c:a", "libmp3lame",
        "-b:a", bitrate,
        "-map_metadata", "-1",
        tmp_path,
    ]
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="ignore")
    if r.returncode != 0 or not os.path.isfile(tmp_path):
        if os.path.exists(tmp_path):
            os.remove(tmp_path)
        raise RuntimeError(f"ffmpeg failed on {src_path}: {r.stderr.strip()}")
    os.replace(tmp_path, dst_path)
    return probe_duration(ffmpeg, dst_path)


def sync_radio(src_root, sync_gmod=False, force=False):
    ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
    manifest_path = os.path.join(HERE, "radio_manifest.json")
    old_manifest = {}
    if os.path.isfile(manifest_path):
        try:
            with open(manifest_path, "r", encoding="utf-8") as f:
                old_manifest = json.load(f)
        except Exception:
            old_manifest = {}

    new_manifest = {}
    catalog = {b[0]: [] for b in BUCKETS}
    jobs = []

    for bucket, folder_name, bitrate, channels in BUCKETS:
        src_dir = os.path.join(src_root, folder_name)
        dst_dir = os.path.join(REPO, "sound", "tbmg", "radio", bucket)
        os.makedirs(dst_dir, exist_ok=True)
        if not os.path.isdir(src_dir):
            print(f"[WARN] Missing source folder: {src_dir}")
            continue

        used_slugs = set()
        expected_files = set()
        entries = sorted(
            f for f in os.listdir(src_dir)
            if os.path.isfile(os.path.join(src_dir, f))
            and os.path.splitext(f)[1].lower() in AUDIO_EXTS
        )

        for fname in entries:
            src_path = os.path.join(src_dir, fname)
            stem = os.path.splitext(fname)[0]
            base_slug = slugify(stem)
            slug = base_slug
            idx = 2
            while slug in used_slugs:
                slug = f"{base_slug}_{idx}"
                idx += 1
            used_slugs.add(slug)

            out_name = slug + ".mp3"
            expected_files.add(out_name)
            dst_path = os.path.join(dst_dir, out_name)
            rel_key = f"{bucket}/{out_name}"
            st = os.stat(src_path)
            sig = f"{st.st_size}:{int(st.st_mtime)}:{bitrate}:{channels}"
            prev = old_manifest.get(rel_key)
            title = clean_title(stem)

            if not force and prev and prev.get("sig") == sig and os.path.isfile(dst_path):
                dur = float(prev.get("duration", 0.0))
                if dur <= 0.1:
                    dur = probe_duration(ffmpeg, dst_path)
                new_manifest[rel_key] = {"sig": sig, "title": title, "duration": round(dur, 2)}
                catalog[bucket].append((out_name, title, round(dur, 2)))
            else:
                jobs.append((bucket, out_name, src_path, dst_path, bitrate, channels, rel_key, sig, title))

        # Prune stale MP3s removed from C:\Users\Michael\Music
        for existing in list(os.listdir(dst_dir)):
            if existing.endswith(".mp3") and existing not in expected_files:
                os.remove(os.path.join(dst_dir, existing))
                print(f"[PRUNE] Removed stale {bucket}/{existing}")

    if jobs:
        print(f"Encoding {len(jobs)} audio tracks using ffmpeg ({ffmpeg})...")
        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
            futs = {
                ex.submit(encode_one, ffmpeg, src_p, dst_p, br, ch): (bucket, out_n, rel_k, sig, title)
                for (bucket, out_n, src_p, dst_p, br, ch, rel_k, sig, title) in jobs
            }
            for fut in concurrent.futures.as_completed(futs):
                bucket, out_n, rel_k, sig, title = futs[fut]
                dur = fut.result()
                new_manifest[rel_k] = {"sig": sig, "title": title, "duration": round(dur, 2)}
                catalog[bucket].append((out_n, title, round(dur, 2)))
                print(f"  [OK] {rel_k} ({dur:.1f}s) -> {title}")

    # Sort deterministically by filename
    for bucket in catalog:
        catalog[bucket].sort(key=lambda x: x[0])

    with open(manifest_path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(new_manifest, f, indent=2, sort_keys=True)

    # Write Lua shared catalog (`lua/autorun/sh_tbmg_radio_catalog.lua`)
    lua_lines = [
        "-- Auto-generated by tools/radio/sync_music.py — re-run anytime you update C:\\Users\\Michael\\Music!",
        "if SERVER then AddCSLuaFile() end",
        "",
        "TBMG_RADIO_CATALOG = {",
    ]
    for bucket, _, _, _ in BUCKETS:
        lua_lines.append(f"    {bucket} = {{")
        for out_n, title, dur in catalog[bucket]:
            lua_lines.append(
                f'        {{ file = "sound/tbmg/radio/{bucket}/{out_n}", title = "{lua_escape(title)}", duration = {dur:.2f} }},'
            )
        lua_lines.append("    },")
    lua_lines.append("}")
    lua_path = os.path.join(REPO, "lua", "autorun", "sh_tbmg_radio_catalog.lua")
    with open(lua_path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lua_lines) + "\n")

    # Summary sizes
    tot_bytes = 0
    for bucket, _, _, _ in BUCKETS:
        d = os.path.join(REPO, "sound", "tbmg", "radio", bucket)
        sz = sum(os.path.getsize(os.path.join(d, f)) for f in os.listdir(d) if f.endswith(".mp3"))
        tot_bytes += sz
        print(f"Bucket {bucket:9s}: {len(catalog[bucket]):2d} tracks, {sz / (1024 * 1024):.2f} MB")
    print(f"TOTAL radio audio: {tot_bytes / (1024 * 1024):.2f} MB -> catalog written to {lua_path}")

    if sync_gmod and os.path.isdir(GMOD_ADDON):
        dst_radio = os.path.join(GMOD_ADDON, "sound", "tbmg", "radio")
        src_radio = os.path.join(REPO, "sound", "tbmg", "radio")
        shutil.copytree(src_radio, dst_radio, dirs_exist_ok=True)
        # Prune stale files in GMod addon radio folders too
        for bucket, _, _, _ in BUCKETS:
            s_b = os.path.join(src_radio, bucket)
            d_b = os.path.join(dst_radio, bucket)
            if os.path.isdir(d_b):
                keep = set(os.listdir(s_b))
                for f in os.listdir(d_b):
                    if f not in keep:
                        os.remove(os.path.join(d_b, f))
        dst_lua = os.path.join(GMOD_ADDON, "lua", "autorun", "sh_tbmg_radio_catalog.lua")
        os.makedirs(os.path.dirname(dst_lua), exist_ok=True)
        shutil.copyfile(lua_path, dst_lua)
        print(f"Synced radio audio + catalog directly to GMod addon: {GMOD_ADDON}")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default=DEFAULT_SRC, help="Music root directory (default: C:\\Users\\Michael\\Music)")
    ap.add_argument("--sync-gmod", action="store_true", help="Also sync encoded MP3s & Lua catalog straight to live GMod addon")
    ap.add_argument("--force", action="store_true", help="Re-encode all tracks even if unchanged")
    args = ap.parse_args()
    sync_radio(args.src, sync_gmod=args.sync_gmod, force=args.force)
