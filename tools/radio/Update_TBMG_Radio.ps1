# 1-Click TBMG Car Radio Updater
# Drop new advertisements, songs, news broadcasts, or interviews into:
#   C:\Users\Michael\Music\TbMG advertisement
#   C:\Users\Michael\Music\TBMG Music
#   C:\Users\Michael\Music\News stations in TBMG
#   C:\Users\Michael\Music\Interviews in tbmg
# Then run this script to convert & push them straight into Garry's Mod!
# In-game, run `tbmg_radio_reload` in console to pick up new tracks immediately.

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
python "$ScriptDir\sync_music.py" --sync-gmod
Write-Host ""
Write-Host "TBMG Radio synced! If Garry's Mod is already open, run 'tbmg_radio_reload' in console." -ForegroundColor Green
