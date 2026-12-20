# Makes the Update.bat for your friends, with a read-only GitHub key in it.
# Copy the key on GitHub first, then run this script. The key is never shown.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$root = Split-Path $PSScriptRoot

$key = "$(Get-Clipboard -Raw)".Trim()
if ($key -notmatch '^github_pat_[A-Za-z0-9_]+$') {
    Write-Host 'There is no GitHub key on the clipboard.' -ForegroundColor Red
    Write-Host 'Copy it on GitHub (it starts with github_pat_), then run this again.'
    exit 1
}

$template = [IO.File]::ReadAllText((Join-Path $root 'Update.bat'))
$repo = [regex]::Match($template, 'set "REPO=([^"]+)"').Groups[1].Value
if (-not $repo -or ($template -split 'set "KEY="', 0, 'SimpleMatch').Count -ne 3) {
    throw 'Update.bat has changed, so this script no longer fits it.'
}

Write-Host "Checking that the key can read $repo ..."
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
$headers = @{ Authorization = "Bearer $key" }
try {
    $info = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo" -Headers $headers
    $null = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/contents/Update.bat" -Headers $headers
} catch {
    Write-Host "GitHub refused the key: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host 'Check that it has access to this repository, with Contents set to Read-only.'
    exit 1
}

$folder = Join-Path $root 'friends'
[IO.Directory]::CreateDirectory($folder) | Out-Null
$file = Join-Path $folder 'Update.bat'
# Only the first KEY line gets the key. The second one clears it again.
$at = $template.IndexOf('set "KEY="')
$text = $template.Substring(0, $at) + 'set "KEY=' + $key + '"' + $template.Substring($at + 'set "KEY="'.Length)
[IO.File]::WriteAllText($file, $text, (New-Object Text.UTF8Encoding($false)))
Set-Clipboard -Value ' '

Write-Host ''
Write-Host 'Done! Send this file to your friends, and only to them:' -ForegroundColor Green
Write-Host "  $file"
if (-not $info.private) { Write-Host 'The repository is public, so they would not even need a key.' -ForegroundColor Yellow }
