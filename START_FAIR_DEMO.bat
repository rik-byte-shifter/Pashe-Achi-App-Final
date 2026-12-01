@echo off
title Pashe Achi - Fair Demo Server
cd /d "%~dp0"
powershell -ExecutionPolicy Bypass -File "%~dp0backend\scripts\start_demo.ps1"
pause
