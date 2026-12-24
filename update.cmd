@echo off
setlocal
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0update.ps1" %*
set EXIT_CODE=%ERRORLEVEL%
echo.
if not "%EXIT_CODE%"=="0" (
  echo Update failed with exit code %EXIT_CODE%.
) else (
  echo Update finished.
)
pause
exit /b %EXIT_CODE%
