@echo off
TITLE Geuchik Election System Launcher
color 0B

echo ========================================================
echo        Geuchik Election System - Startup Script
echo ========================================================
echo.

:: 1. Start Hardhat Local Blockchain Node
echo [1/4] Starting Hardhat Local Node...
if not exist "blockchain\node_modules" (
    start "Hardhat Node" cmd /k "cd blockchain && npm install && npx hardhat node"
) else (
    start "Hardhat Node" cmd /k "cd blockchain && npx hardhat node"
)

:: Wait for Hardhat node to listen on 8545, then deploy ElectionAudit & sync .env
timeout /t 5 /nobreak >nul
echo [2/4] Deploying Smart Contract ElectionAudit ke Hardhat Lokal...
pushd blockchain
call npm run deploy:local
popd

:: 3. Run DB migrations and Start FastAPI Backend
echo [3/4] Running Database Migration & Starting FastAPI Backend...
set PYTHON_CMD=python
if exist "D:\ML\miniconda3\envs\mlenv\python.exe" set PYTHON_CMD="D:\ML\miniconda3\envs\mlenv\python.exe"
pushd backend
call %PYTHON_CMD% -m alembic upgrade head
popd
start "FastAPI Backend" cmd /k "cd backend && %PYTHON_CMD% -m uvicorn app.main:app --reload --host 0.0.0.0 --port 8000"

:: 4. Start React Admin Dashboard
timeout /t 2 /nobreak >nul
echo [4/4] Starting React Admin Web...
if not exist "admin\node_modules" (
    start "React Admin Web" cmd /k "cd admin && npm install && npm run dev -- --host"
) else (
    start "React Admin Web" cmd /k "cd admin && npm run dev -- --host"
)

:: 5. Auto-Setup USB Reverse Proxy jika ada HP tercolok via kabel
set ADB_CMD=adb
if exist "%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe" set ADB_CMD="%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"
%ADB_CMD% reverse tcp:8000 tcp:8000 >nul 2>&1

echo.
echo ========================================================
echo All services have been launched in separate windows!
echo ========================================================
echo.
echo - Backend API Docs : http://127.0.0.1:8000/docs
echo - React Admin Web  : http://localhost:5173
echo - Hardhat Node     : http://127.0.0.1:8545
echo - USB Reverse Port : 8000 (HP otomatis akses 127.0.0.1)
echo.
echo ========================================================
echo [Info] Untuk menjalankan Flutter Mobile App di HP:
echo cd mobile
echo flutter run
echo ========================================================
echo.
pause
