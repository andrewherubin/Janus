@echo off
setlocal
wscript.exe //B //Nologo "%~dp0launch.vbs" %*
exit /b %ERRORLEVEL%
