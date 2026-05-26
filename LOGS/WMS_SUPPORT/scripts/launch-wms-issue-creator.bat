@echo off
setlocal

set "SCRIPT_DIR=%~dp0"
set "GUI_SCRIPT=%SCRIPT_DIR%new-wms-issue-gui.ps1"

powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%GUI_SCRIPT%"
if errorlevel 1 (
  echo.
  echo WMS issue creator failed to start.
  pause
)

endlocal
