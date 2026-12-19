@echo off
title WTTG3 Site Tracker - Uninstall
if not exist "%~dp0files\setup.ps1" (
    echo Please extract the whole ZIP first: right-click it and choose "Extract All".
    pause
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0files\setup.ps1" -Action Uninstall
pause
