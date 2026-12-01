@echo off
title AI Scout Club V2 (Web App + PC Skill Bridge)
echo Starting AI Scout Local Skill Bridge (http://127.0.0.1:47821)...
start "AI Scout Local Skill Bridge" powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0local-helper\skill-bridge.ps1"
echo Starting Web App Server (http://127.0.0.1:47880)...
start "" "http://127.0.0.1:47880/"
npx --yes serve "%~dp0web" -l 47880
pause
