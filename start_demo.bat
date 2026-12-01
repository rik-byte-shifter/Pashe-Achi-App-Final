@echo off
rem Double-click to start the Pashe Achi backend, web app and admin dashboard with a public URL.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0backend\scripts\start_demo.ps1" %*
pause
