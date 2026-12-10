@echo off
setlocal
cd /d "%~dp0"

if /i "%~1"=="render" (
    python "%~dp0render_terminal.py" --watch
    exit /b
)
set "PATH=%APPDATA%\Python\Python314\Scripts;%PATH%"

set "SWIPL_EXE="
where swipl-win.exe >nul 2>nul && set "SWIPL_EXE=swipl-win.exe"
if not defined SWIPL_EXE if exist "%LOCALAPPDATA%\Programs\swipl\bin\swipl-win.exe" set "SWIPL_EXE=%LOCALAPPDATA%\Programs\swipl\bin\swipl-win.exe"
if not defined SWIPL_EXE if exist "%ProgramFiles%\swipl\bin\swipl-win.exe" set "SWIPL_EXE=%ProgramFiles%\swipl\bin\swipl-win.exe"
if not defined SWIPL_EXE (
    where swipl >nul 2>nul && set "SWIPL_EXE=swipl"
)
if not defined SWIPL_EXE if exist "%LOCALAPPDATA%\Programs\swipl\bin\swipl.exe" set "SWIPL_EXE=%LOCALAPPDATA%\Programs\swipl\bin\swipl.exe"
if not defined SWIPL_EXE if exist "%ProgramFiles%\swipl\bin\swipl.exe" set "SWIPL_EXE=%ProgramFiles%\swipl\bin\swipl.exe"

if not defined SWIPL_EXE (
    echo [ERROR] SWI-Prolog swipl.exe not found!
    echo Please install SWI-Prolog from https://www.swi-prolog.org/Download.html
    pause
    exit /b 1
)

echo Starting Gugu Penguin: HomeOS Heist ...
"%SWIPL_EXE%" -q -s "%~dp0gugu_penguin.pl" -g start
