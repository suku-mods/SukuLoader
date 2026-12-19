# Installs SukuLoader: writes override.cfg next to the game, which makes
# the game load mods/mod_loader.gd. Run install-windows.bat from the game folder.
$game = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not (Test-Path (Join-Path $game 'TouhouSukusukuRacing.exe'))) {
    Write-Host 'TouhouSukusukuRacing.exe is not in this folder.'
    Write-Host 'Extract the zip into the game folder (Steam: right-click the game > Manage > Browse local files).'
    exit 1
}
$cfg = Join-Path $game 'override.cfg'
if ((Test-Path $cfg) -and -not ((Get-Content -Raw $cfg) -match 'sukusuku-mods|SukuLoader')) {
    Write-Host 'override.cfg already exists and is not from SukuLoader; not touching it.'
    exit 1
}
$loader = ($game -replace '\\', '/') + '/mods/mod_loader.gd'
$text = "; Written by SukuLoader installer`n; Delete this file to play without mods.`n`n[autoload]`n`nSukusukuModLoader=`"*$loader`"`n"
[IO.File]::WriteAllText($cfg, $text)
Write-Host "SukuLoader installed. Start the game; the main menu has a Mods button."
