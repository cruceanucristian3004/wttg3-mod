@echo off
title WTTG3 Site Tracker - Install
if not exist "%~dp0files\setup.ps1" (
    echo Please extract the whole ZIP first: right-click it and choose "Extract All".
    echo Then run Install.bat from the extracted folder.
    pause
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0files\setup.ps1" -Action Install
pause
