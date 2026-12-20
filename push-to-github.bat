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

set "REPO_URL=https://github.com/DloveY0401/malbec-linux-build.git"
echo Using git: %GIT%

rem github.com is not reachable directly here; find a working local proxy.
set "PROXY="
for %%P in (http://127.0.0.1:7890 http://127.0.0.1:7897 http://127.0.0.1:10809 http://127.0.0.1:1080 http://127.0.0.1:8080) do (
  if not defined PROXY (
    echo Testing proxy %%P ...
    "%GIT%" -c http.proxy=%%P -c https.proxy=%%P ls-remote "%REPO_URL%" HEAD >nul 2>nul
    if not errorlevel 1 set "PROXY=%%P"
  )
)
if not defined PROXY (
  echo.
  echo [ERROR] Cannot reach github.com. Start your proxy tool ^(Clash etc.^) and run again.
  echo.
  pause
  exit /b 1
)

echo Using proxy: %PROXY%
set "HTTP_PROXY=%PROXY%"
set "HTTPS_PROXY=%PROXY%"

"%GIT%" remote remove origin >nul 2>nul
"%GIT%" remote add origin "%REPO_URL%"

echo.
echo Pushing to GitHub ... if a login window pops up, sign in to GitHub.
echo.
"%GIT%" -c http.proxy=%PROXY% -c https.proxy=%PROXY% push --force origin main
if errorlevel 1 (
  echo.
  echo [FAILED] Push did not succeed. Check GitHub login / proxy and run this file again.
  echo.
  pause
  exit /b 1
)

echo.
echo [OK] Push succeeded. Opening the GitHub Actions page ...
start "" "https://github.com/DloveY0401/malbec-linux-build/actions"
echo.
pause
