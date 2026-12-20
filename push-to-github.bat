@echo off
setlocal
cd /d "%~dp0"

rem Find git: PATH first, then the PortableGit bundled with WorkBuddy.
set "GIT="
for %%I in (git.exe) do set "GIT=%%~$PATH:I"
if not defined GIT (
  for /d %%D in ("%USERPROFILE%\.workbuddy\binaries\PortableGit\versions\*") do (
    if exist "%%~D\cmd\git.exe" set "GIT=%%~D\cmd\git.exe"
  )
)
if not defined GIT (
  echo.
  echo [ERROR] git not found. Please install Git for Windows first.
  echo.
  pause
  exit /b 1
)

echo Using git: %GIT%
"%GIT%" remote remove origin >nul 2>nul
"%GIT%" remote add origin https://github.com/DloveY0401/malbec-linux-build.git

echo.
echo Pushing to GitHub ... if a login window pops up, sign in to GitHub.
echo.
"%GIT%" push --force origin main
if errorlevel 1 (
  echo.
  echo [FAILED] Push did not succeed. Check GitHub login / network and run this file again.
  echo.
  pause
  exit /b 1
)

echo.
echo [OK] Push succeeded. Opening the GitHub Actions page ...
start "" "https://github.com/DloveY0401/malbec-linux-build/actions"
echo.
pause
