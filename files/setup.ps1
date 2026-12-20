# Installs, updates or removes the WTTG3 Site Tracker mod.
# It only adds files next to the game's exe. It never changes the game's own files.
param(
    [ValidateSet('Install', 'Update', 'Uninstall')][string]$Action = 'Install',
    [string]$GameFolder
)
$ErrorActionPreference = 'Stop'

$GameName = 'Welcome to the Game III'
$ExeName = 'WTTGSD-Win64-Shipping.exe'
$BinPath = 'WTTGSD\Binaries\Win64'
$ModPath = 'ue4ss\Mods\WTTG3SiteTracker'
$SignaturePath = 'ue4ss\UE4SS_Signatures\StaticConstructObject.lua'
# Lists what this setup added, so the uninstaller removes nothing else.
$ListPath = 'ue4ss\site-tracker-setup.txt'

function Stop-Setup([string]$Message) {
    Write-Host ''
    Write-Host $Message -ForegroundColor Red
    exit 1
}

function Test-GameFolder([string]$Folder) {
    return $Folder -and (Test-Path -LiteralPath (Join-Path $Folder "$BinPath\$ExeName"))
}

# Looks through every Steam library on this PC.
function Find-SteamGame {
    $steam = foreach ($key in 'HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam') {
        $values = Get-ItemProperty $key -ErrorAction Ignore
        if ($values.SteamPath) { $values.SteamPath }
        if ($values.InstallPath) { $values.InstallPath }
    }
    $libraries = @($steam)
    foreach ($folder in $steam) {
        $file = Join-Path $folder 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $file) {
            $text = [IO.File]::ReadAllText($file)
            foreach ($match in [regex]::Matches($text, '"path"\s+"([^"]+)"')) {
                $libraries += $match.Groups[1].Value.Replace('\\', '\')
            }
        }
    }
    foreach ($library in $libraries | Where-Object { $_ }) {
        $common = "$library\steamapps\common".Replace('/', '\')
        if (-not (Test-Path -LiteralPath $common)) { continue }
        foreach ($folder in Get-ChildItem -LiteralPath $common -Directory) {
            if (Test-GameFolder $folder.FullName) { return $folder.FullName }
        }
    }
}

function Get-GameFolder {
    if ($GameFolder) {
        if (Test-GameFolder $GameFolder) { return $GameFolder }
        Stop-Setup "The game wasn't found in: $GameFolder"
    }
    $found = Find-SteamGame
    if ($found) { return $found }

    Write-Host "I couldn't find the game automatically."
    Write-Host 'In Steam: right-click the game > Manage > Browse local files, then copy that folder path.'
    while ($true) {
        $answer = (Read-Host 'Paste the game folder here, or press Enter to cancel').Trim().Trim('"')
        if (-not $answer) { Stop-Setup 'Cancelled. Nothing was changed.' }
        if (Test-GameFolder $answer) { return $answer }
        Write-Host "The game isn't in that folder. It should contain a folder named WTTGSD." -ForegroundColor Yellow
    }
}

# The compatibility patch finds one function by its bytes. If they don't
# appear exactly once in this exe, the mod can't work with this version.
function Test-GameVersion([string]$Exe, [string]$SignatureFile) {
    $script = [IO.File]::ReadAllText($SignatureFile)
    $signature = [regex]::Match($script, 'return "([0-9A-F? ]+)"').Groups[1].Value
    if (-not $signature) { Stop-Setup 'The setup files are damaged. Please download the ZIP again.' }
    $parts = foreach ($byte in $signature -split ' ') {
        if ($byte -eq '??') { '[\s\S]' } else { "\x$byte" }
    }
    $bytes = [Text.Encoding]::GetEncoding(28591).GetString([IO.File]::ReadAllBytes($Exe))
    return [regex]::Matches($bytes, ($parts -join ''), 'CultureInvariant').Count -eq 1
}

# Reads the version number from the mod's main.lua, if it's there.
function Get-ModVersion([string]$Mod) {
    $main = Join-Path $Mod 'Scripts\main.lua'
    if (Test-Path -LiteralPath $main) {
        return [regex]::Match([IO.File]::ReadAllText($main), 'local VERSION = "([^"]+)"').Groups[1].Value
    }
}

# Copies a folder and returns the relative paths of the files it added.
function Copy-NewFiles([string]$From, [string]$To, [string[]]$Keep = @()) {
    $root = (Resolve-Path -LiteralPath $From).ProviderPath.TrimEnd('\')
    foreach ($file in Get-ChildItem -LiteralPath $root -Recurse -File) {
        $relative = $file.FullName.Substring($root.Length + 1)
        $target = Join-Path $To $relative
        if (($Keep -contains $relative) -and (Test-Path -LiteralPath $target)) { continue }
        [IO.Directory]::CreateDirectory((Split-Path $target)) | Out-Null
        [IO.File]::Copy($file.FullName, $target, $true)
        $relative
    }
}

# Game files that replace the game's own, such as Tucker's music. They go in the
# game's Paks\~mods folder, which the game loads by itself.
function Get-PaksFolder([string]$Bin) {
    return Join-Path (Split-Path (Split-Path $Bin)) 'Content\Paks\~mods'
}

function Install-Paks([string]$Bin) {
    $source = Join-Path $PSScriptRoot 'paks'
    if (-not (Test-Path -LiteralPath $source)) { return }
    $target = Get-PaksFolder $Bin
    [IO.Directory]::CreateDirectory($target) | Out-Null
    foreach ($file in Get-ChildItem -LiteralPath $source -File) {
        [IO.File]::Copy($file.FullName, (Join-Path $target $file.Name), $true)
    }
    Write-Host "Installed Tucker's music."
}

# Removes only the files this setup brings, by name.
function Uninstall-Paks([string]$Bin) {
    $source = Join-Path $PSScriptRoot 'paks'
    $target = Get-PaksFolder $Bin
    if (-not (Test-Path -LiteralPath $source) -or -not (Test-Path -LiteralPath $target)) { return }
    $removed = 0
    foreach ($file in Get-ChildItem -LiteralPath $source -File) {
        $installed = Join-Path $target $file.Name
        if (Test-Path -LiteralPath $installed) {
            Remove-Item -LiteralPath $installed -Force
            $removed++
        }
    }
    if (-not (Get-ChildItem -LiteralPath $target -Force)) { Remove-Item -LiteralPath $target -Force }
    if ($removed -gt 0) { Write-Host "Removed Tucker's music." }
}

function Install-Mod([string]$Bin) {
    $files = $PSScriptRoot
    $list = Join-Path $Bin $ListPath
    $hasList = Test-Path -LiteralPath $list
    $alreadyAdded = @(if ($hasList) { [IO.File]::ReadAllLines($list) })
    $hasLoader = Test-Path -LiteralPath (Join-Path $Bin 'ue4ss\UE4SS.dll')
    $hasProxy = Test-Path -LiteralPath (Join-Path $Bin 'dwmapi.dll')

    if (Test-Path -LiteralPath (Join-Path $Bin 'UE4SS.dll')) {
        Stop-Setup "An older UE4SS setup is already installed. Remove it first. Nothing was changed."
    }
    if ($hasProxy -and -not $hasLoader) {
        Stop-Setup "Another mod already uses dwmapi.dll in the game folder. Nothing was changed."
    }

    Write-Host 'Checking your game version...'
    if (-not (Test-GameVersion (Join-Path $Bin $ExeName) (Join-Path $files 'patch\StaticConstructObject.lua'))) {
        Stop-Setup "This version of the game isn't supported by the mod yet. Nothing was changed."
    }

    $added = @()
    if ($hasLoader -and -not $hasList) {
        Write-Host 'UE4SS is already installed, so I am keeping your version.'
        Write-Host 'If the mod does not load, your UE4SS may be too old for it.' -ForegroundColor Yellow
    } else {
        Write-Host 'Installing UE4SS (the mod loader)...'
        $added += Copy-NewFiles (Join-Path $files 'ue4ss-loader') $Bin @('ue4ss\UE4SS-settings.ini', 'ue4ss\Mods\mods.txt')
    }

    $signature = Join-Path $Bin $SignaturePath
    if ((Test-Path -LiteralPath $signature) -and $alreadyAdded -notcontains $SignaturePath) {
        Write-Host 'A compatibility patch is already installed, so I am keeping it.'
    } else {
        Write-Host 'Installing the WTTG3 compatibility patch...'
        [IO.Directory]::CreateDirectory((Split-Path $signature)) | Out-Null
        [IO.File]::Copy((Join-Path $files 'patch\StaticConstructObject.lua'), $signature, $true)
        $added += $SignaturePath
    }

    Install-Paks $Bin
    Write-Host 'Installing the Site Tracker mod...'
    $source = Join-Path $files 'mod\WTTG3SiteTracker'
    $target = Join-Path $Bin $ModPath
    $oldVersion = Get-ModVersion $target
    $newVersion = Get-ModVersion $source
    $null = Copy-NewFiles $source $target @('Scripts\config.lua')

    $added += $alreadyAdded
    [IO.File]::WriteAllLines($list, [string[]]($added | Where-Object { $_ } | Sort-Object -Unique))

    Write-Host ''
    if (-not $oldVersion) {
        Write-Host "Installed version $newVersion."
    } elseif ($oldVersion -eq $newVersion) {
        Write-Host "You already had the newest version, $newVersion. Its files were refreshed."
    } else {
        Write-Host "Updated from version $oldVersion to $newVersion. Your settings were kept."
    }
    Write-Host 'Done! Start the game, load a run, sit at the computer and press F8.' -ForegroundColor Green
}

function Uninstall-Mod([string]$Bin) {
    Uninstall-Paks $Bin
    $mod = Join-Path $Bin $ModPath
    if (Test-Path -LiteralPath $mod) {
        Remove-Item -LiteralPath $mod -Recurse -Force
        Write-Host 'Removed the Site Tracker mod.'
    } else {
        Write-Host "The Site Tracker mod isn't installed."
    }

    $list = Join-Path $Bin $ListPath
    if (-not (Test-Path -LiteralPath $list)) {
        Write-Host 'UE4SS was not installed by this setup, so I left it alone.'
        return
    }
    $added = @([IO.File]::ReadAllLines($list) | Where-Object { $_ -and $_ -notmatch '\.\.|:' })

    # Other mods need UE4SS, so keep it if any were added later.
    $ownMods = $added | Where-Object { $_ -like 'ue4ss\Mods\*\*' } | ForEach-Object { ($_ -split '\\')[2] }
    $otherMods = Get-ChildItem -LiteralPath (Join-Path $Bin 'ue4ss\Mods') -Directory -ErrorAction Ignore |
        Where-Object { $ownMods -notcontains $_.Name }
    if ($otherMods) {
        Write-Host "Kept UE4SS, because you have other mods: $($otherMods.Name -join ', ')"
        return
    }

    foreach ($relative in $added + @($ListPath, 'ue4ss\UE4SS.log')) {
        $file = Join-Path $Bin $relative
        if (Test-Path -LiteralPath $file -PathType Leaf) { Remove-Item -LiteralPath $file -Force }
    }
    $loader = Join-Path $Bin 'ue4ss'
    if (Test-Path -LiteralPath $loader) {
        # Deepest folders first, and only if they are empty.
        $folders = @(Get-ChildItem -LiteralPath $loader -Recurse -Directory | Sort-Object { $_.FullName.Length } -Descending)
        foreach ($folder in @($folders.FullName) + $loader) {
            if ($folder -and -not (Get-ChildItem -LiteralPath $folder -Force)) { Remove-Item -LiteralPath $folder -Force }
        }
    }
    Write-Host 'Removed UE4SS and the compatibility patch.'
    if (Test-Path -LiteralPath $loader) {
        Write-Host "Some files created later were left in: $loader"
    }
}

Write-Host "WTTG3 Site Tracker - $Action" -ForegroundColor Cyan
if (Get-Process -Name 'WTTGSD-Win64-Shipping' -ErrorAction Ignore) {
    Stop-Setup "Please save and close $GameName first, then run this again."
}

$folder = Get-GameFolder
Write-Host "Game folder: $folder"
$bin = Join-Path $folder $BinPath
try {
    if ($Action -eq 'Uninstall') { Uninstall-Mod $bin } else { Install-Mod $bin }
} catch [UnauthorizedAccessException] {
    Stop-Setup "Windows blocked access to the game folder. Right-click $Action.bat and choose 'Run as administrator'."
} catch {
    Stop-Setup "Something went wrong: $($_.Exception.Message)"
}
