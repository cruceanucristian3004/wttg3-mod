# Copies the mod from the game folder into this repository, ready to publish.
# Your own settings (config.lua) are left out, so players get the defaults.
param(
    [string]$ModFolder = 'C:\Program Files (x86)\Steam\steamapps\common\Welcome to the Game III\WTTGSD\Binaries\Win64\ue4ss\Mods\WTTG3SiteTracker'
)
$ErrorActionPreference = 'Stop'
$target = Join-Path $PSScriptRoot '..\files\mod\WTTG3SiteTracker'
foreach ($folder in 'Scripts', 'native', 'images') {
    Get-ChildItem -LiteralPath (Join-Path $ModFolder $folder) -File |
        Where-Object { $_.Name -ne 'config.lua' } |
        Copy-Item -Destination (Join-Path $target $folder) -Force
}
Select-String -LiteralPath (Join-Path $target 'Scripts\main.lua') -Pattern 'local VERSION = "(.+)"' |
    ForEach-Object { "Copied version $($_.Matches[0].Groups[1].Value)" }