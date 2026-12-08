Write-Host "========================================================" -ForegroundColor Cyan
Write-Host "       Setup USB Reverse Proxy (HP ke Laptop/PC)" -ForegroundColor Cyan
Write-Host "========================================================" -ForegroundColor Cyan
Write-Host ""

$AdbCmd = if (Test-Path "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe") {
    "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
} else { "adb" }

Write-Host "[1/2] Mendeteksi perangkat Android via kabel USB..." -ForegroundColor Yellow
& $AdbCmd devices

Write-Host ""
Write-Host "[2/2] Mengaktifkan forward port 8000 via USB..." -ForegroundColor Yellow
$result = & $AdbCmd reverse tcp:8000 tcp:8000 2>&1

if ($LASTEXITCODE -eq 0 -or $result -match "8000") {
    Write-Host ""
    Write-Host "========================================================" -ForegroundColor Green
    Write-Host "[SUKSES] Port 8000 berhasil dihubungkan ke HP via USB!" -ForegroundColor Green
    Write-Host "========================================================" -ForegroundColor Green
    Write-Host ""
    Write-Host "HP Anda sekarang dapat mengakses backend di:" -ForegroundColor White
    Write-Host "  http://127.0.0.1:8000" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "KEUNGGULAN:" -ForegroundColor White
    Write-Host "Anda bebas berganti Wi-Fi (kampus/rumah/cafe/tethering)" -ForegroundColor White
    Write-Host "atau bahkan tanpa internet, aplikasi di HP akan TETAP" -ForegroundColor White
    Write-Host "TERHUBUNG STABIL tanpa harus mengganti IP secara manual!" -ForegroundColor White
    Write-Host "========================================================" -ForegroundColor Green
} else {
    Write-Host ""
    Write-Host "[PERINGATAN] Gagal menjalankan adb reverse: $result" -ForegroundColor Red
    Write-Host "Pastikan USB Debugging aktif di HP dan izinkan akses di layar HP." -ForegroundColor Yellow
}

Write-Host ""
