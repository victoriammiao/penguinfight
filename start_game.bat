@echo off
setlocal
cd /d "%~dp0"
set "PATH=%APPDATA%\Python\Python314\Scripts;%PATH%"

set "SWIPL_EXE="
where swipl >nul 2>nul && set "SWIPL_EXE=swipl"
if not defined SWIPL_EXE if exist "%LOCALAPPDATA%\Programs\swipl\bin\swipl.exe" set "SWIPL_EXE=%LOCALAPPDATA%\Programs\swipl\bin\swipl.exe"
if not defined SWIPL_EXE if exist "%ProgramFiles%\swipl\bin\swipl.exe" set "SWIPL_EXE=%ProgramFiles%\swipl\bin\swipl.exe"

if not defined SWIPL_EXE (
    echo [ERROR] SWI-Prolog swipl.exe not found!
    echo Please install SWI-Prolog from https://www.swi-prolog.org/Download.html
    pause
    exit /b 1
)

echo Starting Gugu Penguin: HomeOS Heist on http://127.0.0.1:8080 ...
start "" http://127.0.0.1:8080/
"%SWIPL_EXE%" -q -s "%~dp0gugu_penguin.pl" -g "start_web(8080), thread_get_message(_)."
