@echo off
setlocal
title Session Loot installer

rem Finds your real Documents folder (it may be redirected to OneDrive) and the ESO AddOns folder.
for /f "usebackq delims=" %%D in (`powershell -NoProfile -Command "[Environment]::GetFolderPath('MyDocuments')"`) do set "DOCS=%%D"
set "TARGET=%DOCS%\Elder Scrolls Online\live\AddOns"

if not exist "%DOCS%\Elder Scrolls Online\live" (
    echo Could not find "%DOCS%\Elder Scrolls Online\live".
    echo Start Elder Scrolls Online once so the folder is created, then run this file again.
    echo.
    pause
    exit /b 1
)
if not exist "%TARGET%" mkdir "%TARGET%"

echo Installing Session Loot to:
echo   %TARGET%\SessionLoot
echo.
robocopy "%~dp0." "%TARGET%\SessionLoot" /E /XD tests /XF Install.bat /NFL /NDL /NJH /NJS /NP >nul
rem robocopy exit codes below 8 mean success.
if errorlevel 8 (
    echo Install failed. Close ESO and try again.
    echo.
    pause
    exit /b 1
)

echo Done.
echo.
echo In game: enable "Session Loot" in the Add-Ons menu, or type /reloadui if you are already playing.
echo Optional: install Tamriel Trade Centre for item prices.
echo.
pause
endlocal
