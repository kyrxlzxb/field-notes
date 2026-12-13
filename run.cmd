@echo off
setlocal
title field-notes
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0run.ps1"
set "run_exit=%errorlevel%"
pause
exit /b %run_exit%
