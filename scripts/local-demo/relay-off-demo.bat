@echo off
REM Dien tap su co: chay backend voi OUTBOX RELAY TAT. Truoc do tat cua so BACKEND 8080 dang chay.
title BACKEND 8080 (RELAY OFF)
cd /d "%~dp0..\..\backend"
set APP_RELAY_ENABLED=false
call mvnw.cmd spring-boot:run
