@echo off
title GTA VI - Belobug NVIDIA [Modo Seguro]
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\play-rtx3060.ps1" -Safe
pause
