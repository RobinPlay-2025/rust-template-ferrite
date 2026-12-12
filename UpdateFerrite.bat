@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0UpdateFerrite.ps1" %*
exit /b %errorlevel%
