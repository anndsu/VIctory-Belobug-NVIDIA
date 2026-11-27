@echo off
title GTA VI - Belobug NVIDIA [RTX 3060 12GB - DLSS via OptiScaler]
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\play-rtx3060.ps1" -Upscaler dlss
pause
