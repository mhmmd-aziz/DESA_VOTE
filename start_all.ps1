Write-Host "========================================================" -ForegroundColor Cyan
Write-Host "       Geuchik Election System - Startup Script" -ForegroundColor Cyan
Write-Host "========================================================" -ForegroundColor Cyan
Write-Host ""

# 1. Start Hardhat
Write-Host "[1/4] Starting Hardhat Local Node..." -ForegroundColor Yellow
Start-Process powershell -ArgumentList "-NoExit", "-Command", "`$host.UI.RawUI.WindowTitle = 'Hardhat Node'; cd blockchain; npx hardhat node"

Start-Sleep -Seconds 5

# 2. Deploy ElectionAudit & sync backend/.env
Write-Host "[2/4] Deploying ElectionAudit smart contract ke Hardhat..." -ForegroundColor Yellow
Push-Location blockchain
npm run deploy:local
Pop-Location

# 3. Migrate DB & Start Backend
Write-Host "[3/4] Running Alembic Migration & Starting FastAPI Backend..." -ForegroundColor Yellow
$PythonCmd = if (Test-Path "D:\ML\miniconda3\envs\mlenv\python.exe") { "D:\ML\miniconda3\envs\mlenv\python.exe" } else { "python" }
Push-Location backend
& $PythonCmd -m alembic upgrade head
Pop-Location
Start-Process powershell -ArgumentList "-NoExit", "-Command", "`$host.UI.RawUI.WindowTitle = 'FastAPI Backend'; cd backend; & '$PythonCmd' -m uvicorn app.main:app --reload --host 0.0.0.0 --port 8000"

Start-Sleep -Seconds 2

# 4. Start Frontend (bind --host agar link kandidat bisa diakses dari HP di Wi-Fi yang sama)
Write-Host "[4/4] Starting React Admin Web..." -ForegroundColor Yellow
Start-Process powershell -ArgumentList "-NoExit", "-Command", "`$host.UI.RawUI.WindowTitle = 'React Admin Web'; cd admin; npm run dev -- --host"

# 5. Auto-setup ADB reverse jika HP dicolok USB
$AdbCmd = if (Test-Path "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe") {
    "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
} else { "adb" }
try {
    & $AdbCmd reverse tcp:8000 tcp:8000 2>$null | Out-Null
} catch {}

Write-Host ""
Write-Host "========================================================" -ForegroundColor Green
Write-Host "All services have been launched in separate windows!" -ForegroundColor Green
Write-Host "========================================================" -ForegroundColor Green
Write-Host ""
Write-Host "- Backend API Docs : http://127.0.0.1:8000/docs"
Write-Host "- React Admin Web  : http://localhost:5173"
Write-Host "- Hardhat Node     : http://127.0.0.1:8545"
Write-Host "- USB Reverse Port : 8000 (HP otomatis akses 127.0.0.1)"
Write-Host ""
Write-Host "========================================================" -ForegroundColor Magenta
Write-Host "[Info] Untuk menjalankan Flutter Mobile App, jalankan ini" -ForegroundColor Magenta
Write-Host "di terminal yang terhubung ke emulator/HP Anda:" -ForegroundColor Magenta
Write-Host "cd mobile; flutter run" -ForegroundColor Magenta
Write-Host "========================================================" -ForegroundColor Magenta
Write-Host ""
