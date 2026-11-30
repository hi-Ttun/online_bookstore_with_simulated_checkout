@echo off
echo Dang tat backend, frontend va Docker...
taskkill /FI "WINDOWTITLE eq BACKEND 8080*" /T /F >nul 2>&1
taskkill /FI "WINDOWTITLE eq FRONTEND 5173*" /T /F >nul 2>&1
cd /d "%~dp0..\..\backend"
docker compose down
echo Da tat. Du lieu van duoc giu cho lan sau.
pause
