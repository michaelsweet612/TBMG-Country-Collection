# Changelog

What changed in each release.

## v1.3.21

- **Added:**
  - **The Hungry Housewife (`ent_tbmg_hungry_housewife`)**: Full 22-bone, 277.5u-tall articulated 3D giant lady NPC with sculpted legs and red heels, crimson 1950s belted dress with 6 waist buttons, wide lapel collar, ruffled cuffs, bouffant hair, emerald eyes, sultry crimson eyelids, articulated jaw/tongue/throat, giant walking stride with footsteps and screen shake, Hand Sweep grab -> Hand Hold (struggle) -> Mouth Hold (struggle) -> Swallow (respects `tbmg_global_eating`), and Giant Fist Slam shockwave. Built via `tools/housewife/build_housewife.py` and wired into spawnmenu, killicons, live studio icons, MCPD police, civilian panic, and Civil War rosters.
  - **Milkymilk 3D Physics Prop & Custom Door Physics Props**: 8 compiled physics props (`milkymilk`, `vault_door`, `scp_blast_door`, `cell_door`, `mansion_gate`, `police_gate`, `sheriff_gate`, `curtain_panel`) with custom `.phy` collisions and VTF/VMT materials via `tools/props/build_props.py`.
  - **Dedicated `Props` Spawnlist Category**: Added `lua/autorun/client/cl_tbmg_props_spawnlist.lua` registering a dedicated `Props` spawnmenu category with a custom 16×16 Milkymilk logo (`materials/icon16/tbmg_props.png`) featuring Milkymilk, all custom doors/gates, and TBMG street/map props.
  - **GTA 5-Style Car Radio (`C:\Users\Michael\Music`)**: Added `sv_tbmg_car_radio.lua`, `cl_tbmg_car_radio.lua`, `sh_tbmg_radio_catalog.lua`, and 42 transcoded MP3 tracks across 4 channels on a GTA 5 radial wheel: **TBMG FM** (29 music tracks + automatic commercial breaks from 11 advertisements every 2–5 songs), **TBMG Interview** (dedicated live broadcast clock for *The Bureaucratic Madness of TBMG Country*), **TBMG 6 News** (dedicated news channel), and **Radio Off**. Scroll wheel only switches radio while inside a car; tap `E` goes back a channel, hold `E` (0.35s) exits the car, `R` goes forward a channel, and `LMB`/`RMB` control horn/siren/flashers. Includes incremental updater `tools/radio/sync_music.py` + `tools/radio/Update_TBMG_Radio.ps1` and live in-game `tbmg_radio_reload`.
  - **Unified Car Ignition Fixes**: Added `TBMG_TRAFFIC.SetVehicleIgnition` and vanilla driveable vehicle ignition hooks so every spawned or exited car stays OFF (engine, sound, and headlights off) and only turns ON when a player gets inside. Also fixed player-driven headlights on cruisers, SWAT vans, and semis, and made `ent_mcpd_suspect_car` drivable.
- **Changed:**
  - Moved TBMG vehicle siren/flasher/taxi-menu trigger from `R` (`IN_RELOAD`) to Right Click (`IN_ATTACK2`) so `R` is dedicated to advancing car radio channels without accidentally triggering sirens or horns.

## v1.3.20

- **Added:**
  - Blobless partial clones (`filter: blob:none`) with targeted `sparse-checkout` across `Check`, `Code report`, `Security report`, and `Workflow lint`, plus `materials/**`, `models/**`, and `sound/**` path triggers and `--no-cache-dir` in `Code report`.
  - Grouped monthly `github-actions` updates (`open-pull-requests-limit: 3`, `ci` commit prefix) in `.github/dependabot.yml`.
  - Scoped cancellation alerting in `.github/scripts/pr_ci_watchdog.py` to `release` workflows only.
  - Migrated all 15 `.github/scripts/audit_*.py` scripts onto `.github/scripts/_audit_common.py` so every audit shares the in-process Lua file discovery and comment-stripping cache.
- **Removed:**
  - ~3,833 lines of duplicated boilerplate across the 15 `audit_*.py` scripts.
  - Full-repository binary asset checkouts (~150–335 MB of maps, textures, models, sounds, and wiki docs) from `Check`, `Code report`, `Security report`, and `Workflow lint`.
  - Watchdog auto-restarts and failure alerts on concurrency-cancelled PR runs (`RESTARTABLE_CONCLUSIONS`, `inspect_open_prs`, `inspect_workflow_runs`).
  - Ungrouped per-action Dependabot PRs and redundant pip disk caching on ephemeral runners.
- **Why removed:**
  - Eliminating 15 copies of identical audit infrastructure makes the suite easier to maintain and cuts single-process audit runtime by ~37% via shared caching. Skipping unneeded assets slashes CI checkout time and bandwidth, grouping Dependabot updates prevents redundant CI runs, and ignoring cancelled PR runs stops the watchdog from restarting intentionally superseded PR checks.

## v1.3.19

- **Added:**
  - Consolidated all 15 bug-hunting audits into a single `Audits` workflow (`.github/workflows/audits.yml`) backed by `.github/scripts/run_audits.py` and shared cached Lua helpers in `.github/scripts/_audit_common.py`, plus one combined `audit-reports` artifact.
  - Shared `.github/actions/glualint` composite action with SHA-256 verification and `--retry 3` download retries.
  - `Workflow lint` (`.github/workflows/actionlint.yml`) running pinned `actionlint` + ShellCheck on workflow changes, and safe `${DRY_RUN:+"$DRY_RUN"}` quoting across audit and report workflows.
  - Per-PR/per-branch concurrency cancellation across `Check`, `Audits`, `Code report`, `Security report`, `Wiki check`, and `Workflow lint`, plus tighter job timeouts.
  - Blobless partial clones (`filter: blob:none`) with `sparse-checkout`, shallow wiki cloning, deleted-page sync, and safe `workflow_dispatch` fallback in `Publish wiki` and `Wiki check`.
  - Manual `workflow_dispatch` tag-based zip rebuilds in `Release zip` (`.github/workflows/release-zip.yml`), checking out the exact release tag with per-tag concurrency.
  - Updated `PR & CI Watchdog` to watch `Audits` and `Workflow lint`, trigger only on real failure conclusions (`failure`, `timed_out`, `startup_failure`, `action_required`), and use sparse checkout.
- **Removed:**
  - 15 separate `audit-*.yml` workflow files and 15 per-audit artifact uploads.
  - Duplicated inline `glualint` download blocks from `check.yml` and `code-report.yml`.
  - Shared fixed-name concurrency groups on `code-report.yml` and `security-report.yml`, and watchdog triggers on `cancelled`/`skipped` runs and unrelated PRs.
  - Full-repository binary asset checkouts from workflows that only inspect scripts or wiki Markdown.
- **Why removed:**
  - Running 15 separate workflows spawned 15 runners and woke the watchdog 15 times per push for ~20 seconds of total Python execution. Fixed concurrency names allowed PR practice runs to evict queued `main` issue-filing runs, unquoted `$DRY_RUN` broke ShellCheck, and full checkouts downloaded ~150–335 MB of `.bsp`/`.vtf`/`.mdl`/`.wav` assets unnecessarily.

## v1.3.7

- Every release now carries two zips: `npc_grigori_brother.zip` (the full mod, drop into `garrysmod/addons`, with README, changelog and an `INSTALL.txt`) and `npc_grigori_brother_gmpublisher.zip` (game files only, for GM Publisher and the Workshop). Both are built by `tools/package_release.py`, which stops if a file a GMA addon can't hold gets in.
- The release workflow now uses that script, so the two zips are attached automatically.
- Replaced the single zip, which was the Workshop kind of package but was being handed to players as the mod.
- README download steps rewritten around the two zips.

## v1.3.6 Emergency update

- Added `npc_grigori_brother.zip` back to the release. Releases v1.3.1 to v1.3.5 shipped without it, so the only download was GitHub's "Source code" zip, a folder called `TBMG-Country-Collection-main` with the wrong name and layout. The game ignores it, so nothing showed up: no NPCs, no maps. This zip holds everything new since v1.3.0 (baked officer uniforms, net sync, stop signs, the stop sign fixes and the check command) in the folder the game wants.
- Added `tools/package_release.py`, which builds that zip the same way every time.
- Added a README warning about which download to use.
- Nothing removed.

## v1.3.5

- Fixed the STOP sign posts and plate backs appearing red instead of grey metal: after flipping the sign texture in v1.3.4, the steel UV `(0.5, 0.9)` landed inside the red octagon. Moved the post and back-plate UVs in `stopsign.vvd` (and `signs.py`) to `(0.5, 0.1)` so they sample the grey steel band while keeping the STOP and yellow faces intact.
- Nothing removed.

## v1.3.4

- Fixed the STOP signs: the sheet was read upside down, so the red plate showed grey steel and a flipped yellow plate, and "STOP" was upside down. The texture is flipped to match the model, so every sign in the map reads correctly without recompiling the map.
- Removed nothing.

## v1.3.3

- Added a `tbmg_stopsigns` console command that tells you which map you are on, whether the STOP sign model is installed, and how far the nearest of the map's 47 STOP signs is. `tbmg_stopsigns_goto` takes you next to it (superadmin or singleplayer).
- Nothing removed. The signs are already compiled into `tbmg_main_city.bsp` (47 of them, on the side streets and the highway slip roads; the big avenues use traffic lights instead). They are missing only on `tbmg_main_city_optimized`, the older city, or on an outdated copy of the map file, so the check points that out instead of leaving you guessing.

## v1.3.0

- Vehicle wheels turn and steer. A camera inside a vehicle sees out instead of showing the inside.
- Lighter "Optimized NPC Vehicles" for the optimized map.
- Traffic lights built into the map with Half-Life 2's signal, only on the main avenues. Crossings at the streets.
- A day and night switch in the hidden room.
- A tunnel under a huge mountain, and the TBMG Supermarket on the other side.
- Stairs that double back and take far less room. Much less furniture. The hot dog shop is now a stand with one button.
- The guardrails are gone. Concrete barriers instead, red and white with arrows on the highway bends.
- STOP signs with a "cross traffic does not stop" plate, and traffic stops at them.
- Highway turnarounds for authorized vehicles, speed signs moved to the roadside, wider clearer creek.
- The mansion mirrors are gone. Basements no longer show through the walls.

## v1.2.1 Emergency update

- The map names were the wrong way round. `tbmg_main_city` is the new map, and `tbmg_main_city_optimized` is the lighter older one.

## v1.2.0

- The big map update: a new city map with a countryside, sewers, a bank vault, a police station, a haunted mansion and more. Long hills and lighter furniture to make it run better.

## v1.1.1

- The Dodge Charger is now the Duke Stallion, including the pink police one.
- The release zip has only the game files, so it is ready for GM Publisher.

## v1.1.0

The big one since 1.0.0: our own city, roads the cars can actually follow, and lighter vehicles.

### The new maps
- `tbmg_city` and `tbmg_city_night`, in their own TbMg Country Maps section.
- A big city with a highway round it, a canyon with green wastewater, speed limit signs and a skyline far off.
- Walk into the police station, hospital, bank, market, hot dog shop and hotel. The hotel has rooms upstairs, and one of them is trashed.

### Driving
- Cars find the roads by themselves, stay on the right and turn at random.
- 200 km/h on the highway, for traffic and for you. Semi drivers turn aggressive while they are on it.
- Traffic lights that change when cars queue up the other way.
- MCPD pull over drivers who speed, run a red light or cut in. They leave you alone unless you brake check them.
- Vehicles are much lighter now: one piece, black windows, third person only.
- Headlights come on when it gets dark, and there is a new speedometer. Press C for the controls.

### Also new
- The $50 Grenade and the Fireworks Launcher.
- Armor vests with a second armor bar.
- Blue MCPD uniforms with badges and rank stripes, and real looking handcuffs.
- Beanbag shotgun and taser aim down their sights, and the SWAT rifle reloads faster.
- Bug an officer too much and they stop warning you.
- Kill icons in red, street lights you can place, and civilian vehicles in their own spawn menu section.

The new maps are large, so turn traffic down if your game slows. Not everything has been tried in a real game yet. If something breaks, open an issue.


## v1.0.0

First proper release of TbMg's Country Collection.

Everything the addon does is in here: the MCPD police (wanted stars, SWAT, riot control, tasers and beanbags), traffic and vehicles, civilians and gangs, emergency services, and the creatures, including Angel and Juniper the dragon.

### New in this one
- Juniper the dragon has a new model, a real dragon mouth, and a proper lick. She swallows you back down if you can't get out of her throat.
- The inside of her stomach looks a lot more like the real thing now.
- The tour through her insides is one very long winding intestine from the mouth to the way out. No dead ends.
- SWAT taser you and move in to cuff you instead of showing a surrender pop up.
- Riot control line, with cars and civilians keeping clear of it.
- The taser aims with right click and has a proper sight. The SWAT rifle lands where the crosshair is.
- New Background systems switches in the C menu so you can turn off whatever the mod does on its own.
- Less lag from SWAT and riot officers when they spawn.

Not everything has been tested on a multiplayer server yet. If something breaks, open an issue.

