@echo off
setlocal EnableExtensions

rem Thin launcher for the PowerShell 7+ core.
rem Double-click this file, or run it from cmd.exe / PowerShell.
rem
rem Preflight only: locate pwsh and verify major version >= 7.
rem The main script is NOT loaded until this check passes.

set "SCRIPT_DIR=%~dp0"
set "PS1=%SCRIPT_DIR%src\Generate-DirectoryTree.ps1"
set "MIN_MAJOR=7"
set "PS_DOWNLOAD_URL=https://aka.ms/powershell"
set "PS_WINDOWS_INSTALL_URL=https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows"

if not exist "%PS1%" (
    echo.
    echo [ERROR] Could not find "%PS1%"
    echo Make sure you keep the src\ folder next to this launcher.
    echo.
    pause
    exit /b 1
)

where pwsh >nul 2>&1
if errorlevel 1 (
    echo.
    echo ============================================================
    echo  PowerShell %MIN_MAJOR%+ is required
    echo ============================================================
    echo.
    echo  This tool needs PowerShell %MIN_MAJOR% or newer ^(pwsh.exe^).
    echo  Windows PowerShell 5.1 ^(powershell.exe^) is not supported.
    echo.
    echo  pwsh was not found on PATH.
    echo.
    echo  Download the latest PowerShell:
    echo    %PS_DOWNLOAD_URL%
    echo.
    echo  Windows install guide:
    echo    %PS_WINDOWS_INSTALL_URL%
    echo.
    echo  After installing, close this window, open a new terminal,
    echo  and double-click Generate-DirectoryTree.bat again.
    echo.
    pause
    exit /b 1
)

rem Minimal version probe (no profile, does not load the main .ps1).
for /f "delims=" %%V in ('pwsh.exe -NoProfile -ExecutionPolicy Bypass -Command "$PSVersionTable.PSVersion.ToString()"') do set "PWSH_VERSION=%%V"
pwsh.exe -NoProfile -ExecutionPolicy Bypass -Command "if ($PSVersionTable.PSVersion.Major -lt %MIN_MAJOR%) { exit 7 }; exit 0"
set "CHECK_EXIT=%ERRORLEVEL%"

if "%CHECK_EXIT%"=="7" (
    echo.
    echo ============================================================
    echo  PowerShell %MIN_MAJOR%+ is required
    echo ============================================================
    echo.
    echo  Found pwsh %PWSH_VERSION%, but this tool needs %MIN_MAJOR%.0 or newer.
    echo.
    echo  Download the latest PowerShell:
    echo    %PS_DOWNLOAD_URL%
    echo.
    echo  Windows install guide:
    echo    %PS_WINDOWS_INSTALL_URL%
    echo.
    pause
    exit /b 1
)

if not "%CHECK_EXIT%"=="0" (
    echo.
    echo [ERROR] Could not verify the PowerShell version ^(exit %CHECK_EXIT%^).
    echo Ensure pwsh.exe starts correctly, then try again.
    echo.
    echo Download / repair install:
    echo   %PS_DOWNLOAD_URL%
    echo.
    pause
    exit /b 1
)

rem Check passed - load the full tool.
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File "%PS1%" %*
set "EXIT_CODE=%ERRORLEVEL%"

if not "%EXIT_CODE%"=="0" (
    echo.
    echo [ERROR] The tool exited with code %EXIT_CODE%.
    pause
)

endlocal & exit /b %EXIT_CODE%
