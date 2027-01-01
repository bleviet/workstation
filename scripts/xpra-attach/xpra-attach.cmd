@echo off
rem xpra-attach for Windows' own ssh (PowerShell, VS Code Remote-SSH).
rem Must not hold ssh's output open, VS Code waits for it.
start "" /b powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0xpra-attach.ps1" %* <nul >nul 2>&1
