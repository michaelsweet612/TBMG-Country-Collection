# TBMG's Country Collection

This is a collection of Garry's Mod addons put together in one. Everything shows up in the spawn menu under **TbMg's Country Collection**.

Most of the details are on the [wiki](https://github.com/michaelsweet612/TBMG-Country-Collection/wiki). This page is just the short version.

## How to download it

You need Garry's Mod with Half-Life 2 mounted. Nothing else.

1. Go to the [Releases page](https://github.com/michaelsweet612/TBMG-Country-Collection/releases).
2. Under **Assets** of the newest release, download `npc_grigori_brother.zip`. That is the full mod.
3. Unzip it into `garrysmod/addons/`.
4. Start the game and open the spawn menu.

Every release has two zips under Assets:

- `npc_grigori_brother.zip`: the full mod, to play. Includes README, changelog and an `INSTALL.txt`.
- `npc_grigori_brother_gmpublisher.zip`: for uploading to the Workshop with GM Publisher. Only game files, each one checked against what a GMA addon accepts.

Do **not** use GitHub's green "Code → Download ZIP" button or the "Source code" files at the bottom of a release. They are named after the repository (`TBMG-Country-Collection-main`), include the tools and docs, and the game will not load them: no NPCs, no maps. After unzipping, the path must be `garrysmod/addons/npc_grigori_brother/lua`, `.../maps`, and so on (not one folder deeper).

Keep the folder named exactly `npc_grigori_brother`, or the addon won't find itself. If you have an old standalone `mcpd_police` addon, delete it first, they fight each other.

To update, delete the old folder and put the new one in — or run the PowerShell one-command updater below.

### Quick Update (PowerShell)

Close Garry's Mod, open **PowerShell**, and paste this command to automatically download and install the latest release into your `garrysmod/addons/npc_grigori_brother` folder (works even if Steam is on another drive):

```powershell
$ErrorActionPreference='Stop'; [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; if(Get-Process gmod -ErrorAction SilentlyContinue){Write-Warning 'Close Garrys Mod first, then re-run this command.'; return}; $libs=@('C:\Program Files (x86)\Steam','C:\Program Files\Steam'); $vdf='C:\Program Files (x86)\Steam\steamapps\libraryfolders.vdf'; if(Test-Path $vdf){$libs+=([regex]::Matches((Get-Content $vdf -Raw),'"path"\s+"([^"]+)"')|%{$_.Groups[1].Value -replace '\\\\','\'})}; $addons=$libs|Select-Object -Unique|ForEach-Object{Join-Path $_ 'steamapps\common\GarrysMod\garrysmod\addons'}|Where-Object{Test-Path $_}|Select-Object -First 1; if(-not $addons){throw 'Could not find GarrysMod\garrysmod\addons automatically.'}; $rel=Invoke-RestMethod 'https://api.github.com/repos/michaelsweet612/TBMG-Country-Collection/releases/latest' -Headers @{'User-Agent'='TBMG-Updater'}; $asset=$rel.assets|Where-Object{$_.name -eq 'npc_grigori_brother.zip'}|Select-Object -First 1; if(-not $asset){throw 'npc_grigori_brother.zip not found on latest release.'}; $zip=Join-Path $env:TEMP 'npc_grigori_brother_latest.zip'; $dst=Join-Path $addons 'npc_grigori_brother'; Write-Host "Downloading $($rel.tag_name)..." -ForegroundColor Cyan; Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip -UseBasicParsing; if(Test-Path $dst){Remove-Item $dst -Recurse -Force}; New-Item -ItemType Directory -Path $dst -Force|Out-Null; Write-Host "Extracting to $dst..." -ForegroundColor Cyan; Expand-Archive -Path $zip -DestinationPath $dst -Force; Remove-Item $zip -Force; Write-Host "Updated TBMG Country Collection to $($rel.tag_name)!" -ForegroundColor Green
```

## What's in it

### MCPD

The police. Patrol officers, SWAT, riot control, wanted stars, tasers, beanbags, handcuffs and prison. [More on the wiki.](https://github.com/michaelsweet612/TBMG-Country-Collection/wiki/MCPD)

### Civilians

People walking around town, gangs, shops, and the emergency services. [More on the wiki.](https://github.com/michaelsweet612/TBMG-Country-Collection/wiki/Civilians)

### Vehicles and traffic

Cars, vans, taxis, trucks, police vehicles, ambulances and fire trucks that drive the roads and that you can drive yourself. [More on the wiki.](https://github.com/michaelsweet612/TBMG-Country-Collection/wiki/Vehicles-and-Traffic)

### Father Brother

A top hat wearing monk with his own weapons and a lot of voice lines, in a friendly version and a hostile one. [More on the wiki.](https://github.com/michaelsweet612/TBMG-Country-Collection/wiki/Father-Brother)

### And more

Creatures, a dragon you can get eaten by, armor, and a few other things. [More on the wiki.](https://github.com/michaelsweet612/TBMG-Country-Collection/wiki/Creatures-and-More)

## Switches

There are switches in the context menu (hold C, then TBMG Settings) to turn parts of the mod on and off. [They're explained here.](https://github.com/michaelsweet612/TBMG-Country-Collection/wiki/Settings)

## Problems

Check [Troubleshooting](https://github.com/michaelsweet612/TBMG-Country-Collection/wiki/Troubleshooting) first. If it's still broken, open an issue.

## License

MIT. See [LICENSE](LICENSE).
