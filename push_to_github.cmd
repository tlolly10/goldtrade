@echo off
cd /d "%~dp0"
"%LOCALAPPDATA%\Programs\MinGit\cmd\git.exe" push -u origin main
pause
