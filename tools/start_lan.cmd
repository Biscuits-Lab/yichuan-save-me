@echo off
setlocal
cd /d "%~dp0"
"%~dp0runtime\python.exe" "%~dp0serve_lan_web.py" --open
if errorlevel 1 pause
