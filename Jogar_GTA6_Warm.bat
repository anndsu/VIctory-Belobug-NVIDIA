@echo off
title GTA VI - Belobug NVIDIA [Pre-aquecer Shaders + Jogar]
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\play-rtx3060.ps1" -Warm
pause
