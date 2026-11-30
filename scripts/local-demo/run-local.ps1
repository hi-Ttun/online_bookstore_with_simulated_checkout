# Chay demo Online Bookstore (Nhom 11) tren may: PostgreSQL + Pub/Sub emulator (Docker) + backend that + frontend.
# Cach dung: bam dup scripts\local-demo\run-local.bat trong repo (can Docker Desktop, JDK 21, Node 20+).
$ErrorActionPreference = "Continue"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$be   = Join-Path $root "backend"
$fe   = Join-Path $root "frontend"

function Step($m) { Write-Host ""; Write-Host "===== $m =====" -ForegroundColor Cyan }
function Fail($m) { Write-Host $m -ForegroundColor Red; Read-Host "Bam Enter de dong"; exit 1 }

Step "1/6 Kiem tra Docker"
docker info *> $null
if ($LASTEXITCODE -ne 0) { Fail "Docker chua chay. Mo Docker Desktop, cho 'Engine running' roi chay lai." }

Step "2/6 Dung code trong repo hien tai"
Write-Host $root

Step "3/6 Bat PostgreSQL + Pub/Sub emulator"
Set-Location $be
docker compose up -d
if ($LASTEXITCODE -ne 0) { Fail "docker compose loi." }
Write-Host "Cho PostgreSQL san sang..."
for ($i = 0; $i -lt 60; $i++) {
  $id = docker compose ps -q postgres
  $s = docker inspect -f "{{.State.Health.Status}}" $id 2>$null
  if ($s -eq "healthy") { break }
  Start-Sleep -Seconds 2
}

Step "4/6 Chay backend (cua so moi, DUNG DONG cua so do)"
$backendUp = $false
try { Invoke-WebRequest -UseBasicParsing http://localhost:8080/healthz -TimeoutSec 3 | Out-Null; $backendUp = $true } catch {}
if (-not $backendUp) {
  Start-Process powershell -ArgumentList "-NoExit", "-Command", "`$host.UI.RawUI.WindowTitle='BACKEND 8080'; Set-Location '$be'; .\mvnw.cmd spring-boot:run"
  Write-Host "Cho backend khoi dong (lan dau 3-10 phut vi phai tai thu vien)..."
  for ($i = 0; $i -lt 180; $i++) {
    try { Invoke-WebRequest -UseBasicParsing http://localhost:8080/healthz -TimeoutSec 3 | Out-Null; $backendUp = $true; break } catch { Start-Sleep -Seconds 5 }
  }
  if (-not $backendUp) { Fail "Backend chua len sau 15 phut. Xem loi trong cua so BACKEND 8080." }
}
Write-Host "Backend OK: http://localhost:8080" -ForegroundColor Green

Step "5/6 Nap 50 sach mau (chi khi DB con trong)"
$cnt = (docker compose exec -T postgres psql -U bookstore -d bookstore -tAc "select count(*) from product") | Out-String
if ($cnt.Trim() -eq "0") {
  docker compose exec -T postgres psql -U bookstore -d bookstore -q -f /seed/seed.sql
  Write-Host "Da nap 50 sach." -ForegroundColor Green
} else {
  Write-Host "DB da co $($cnt.Trim()) sach, bo qua (khong xoa don hang dang co)."
}

Step "6/6 Chay frontend (cua so moi)"
if (-not (Test-Path (Join-Path $fe "node_modules"))) {
  Set-Location $fe
  npm install --no-audit --no-fund
}
Start-Process powershell -ArgumentList "-NoExit", "-Command", "`$host.UI.RawUI.WindowTitle='FRONTEND 5173'; Set-Location '$fe'; npm run dev"
Start-Sleep -Seconds 8
Start-Process "http://localhost:5173"

Write-Host ""
Write-Host "XONG! Web: http://localhost:5173   Swagger: http://localhost:8080/swagger-ui.html" -ForegroundColor Green
Write-Host "Tat he thong: bam dup stop-local.bat"
Read-Host "Bam Enter de dong cua so nay (backend/frontend van chay)"
