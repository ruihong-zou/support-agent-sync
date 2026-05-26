@echo off
set "TOOL_DIR=%~dp0"
cd /d "%TOOL_DIR%.."
wscript.exe "%TOOL_DIR%launch_hidden.vbs"
exit /b
