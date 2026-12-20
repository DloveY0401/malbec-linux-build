@echo off
chcp 65001 >nul
cd /d "%~dp0"
git remote remove origin >nul 2>nul
git remote add origin https://github.com/DloveY0401/malbec-linux-build.git
echo 正在推送，如果弹出 GitHub 登录请完成登录...
git push --force origin main
if errorlevel 1 (
  echo.
  echo 推送失败。请确认已登录 GitHub，或改用网页手动更新 3 个文件。
) else (
  echo.
  echo 推送成功，去 GitHub Actions 页面查看新的一次 "Build malbec Linux kernel + verify KMI" 运行。
)
pause
