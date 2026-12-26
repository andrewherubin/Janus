@echo off
setlocal
call "%~dp0launch.cmd" %*
exit /b %ERRORLEVEL%
