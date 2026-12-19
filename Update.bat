@echo off
rem Downloads the newest WTTG3 Site Tracker from GitHub and installs it.
rem Git isn't needed, and this file works on its own from any folder.
setlocal
title WTTG3 Site Tracker - Update
set "REPO=cruceanucristian3004/wttg3-mod"
set "WORK=%TEMP%\WTTG3SiteTrackerUpdate"

echo Downloading the newest version from github.com/%REPO% ...
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
    "$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue';" ^
    "try {" ^
    "  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072;" ^
    "  if (Test-Path -LiteralPath $env:WORK) { Remove-Item -LiteralPath $env:WORK -Recurse -Force };" ^
    "  New-Item -ItemType Directory -Path $env:WORK | Out-Null;" ^
    "  $zip = Join-Path $env:WORK 'mod.zip';" ^
    "  Invoke-WebRequest -UseBasicParsing -Uri ('https://github.com/' + $env:REPO + '/archive/refs/heads/main.zip') -OutFile $zip;" ^
    "  Add-Type -AssemblyName System.IO.Compression.FileSystem;" ^
    "  [IO.Compression.ZipFile]::ExtractToDirectory($zip, $env:WORK);" ^
    "  Get-ChildItem -LiteralPath $env:WORK -Directory | Select-Object -First 1 | Rename-Item -NewName 'new';" ^
    "} catch { Write-Host $_.Exception.Message -ForegroundColor Red; exit 1 }"
if errorlevel 1 goto failed
if not exist "%WORK%\new\files\setup.ps1" goto failed

powershell -NoProfile -ExecutionPolicy Bypass -File "%WORK%\new\files\setup.ps1" -Action Update %*
set "RESULT=%ERRORLEVEL%"
rmdir /s /q "%WORK%" 2>nul
pause
exit /b %RESULT%

:failed
echo.
echo The download didn't work, so nothing was changed.
echo Check your internet connection and try again.
if exist "%WORK%" rmdir /s /q "%WORK%"
pause
exit /b 1