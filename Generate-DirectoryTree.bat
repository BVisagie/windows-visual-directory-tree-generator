@echo off
setlocal EnableExtensions

rem Thin launcher for the PowerShell core.
rem Double-click this file, or run it from cmd.exe / PowerShell.

set "SCRIPT_DIR=%~dp0"
set "PS1=%SCRIPT_DIR%src\Generate-DirectoryTree.ps1"

if not exist "%PS1%" (
    echo [ERROR] Could not find "%PS1%"
    echo Make sure you keep the src\ folder next to this launcher.
    pause
    exit /b 1
)

rem Prefer PowerShell 7+ when available; otherwise Windows PowerShell 5.1.
set "PS_EXE="
where pwsh >nul 2>&1
if not errorlevel 1 (
    set "PS_EXE=pwsh.exe"
) else (
    where powershell >nul 2>&1
    if not errorlevel 1 (
        set "PS_EXE=powershell.exe"
    )
)

if not defined PS_EXE (
    echo [ERROR] PowerShell was not found on PATH.
    echo This tool requires Windows PowerShell 5.1+ or PowerShell 7+.
    pause
    exit /b 1
)

rem -NoProfile keeps startup fast and predictable.
rem -ExecutionPolicy Bypass applies only to this process (does not change system policy).
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%PS1%" %*
set "EXIT_CODE=%ERRORLEVEL%"

if not "%EXIT_CODE%"=="0" (
    echo.
    echo [ERROR] The tool exited with code %EXIT_CODE%.
    pause
)

endlocal & exit /b %EXIT_CODE%
