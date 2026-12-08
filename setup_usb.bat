@echo off
TITLE Forward Port USB Geuchik Election
color 0A

echo ========================================================
echo        Setup USB Reverse Proxy (HP ke Laptop/PC)
echo ========================================================
echo.

set ADB_CMD=adb
if exist "%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe" (
    set ADB_CMD="%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"
)

echo [1/2] Mendeteksi perangkat Android via kabel USB...
%ADB_CMD% devices

echo.
echo [2/2] Mengaktifkan forward port 8000 via USB...
%ADB_CMD% reverse tcp:8000 tcp:8000

if %ERRORLEVEL% equ 0 (
    echo.
    echo ========================================================
    echo [SUKSES] Port 8000 berhasil dihubungkan ke HP via USB!
    echo ========================================================
    echo.
    echo HP Anda sekarang dapat mengakses backend di:
    echo   http://127.0.0.1:8000
    echo.
    echo KEUNGGULAN:
    echo Anda bebas berpindah Wi-Fi atau tanpa koneksi internet,
    echo aplikasi di HP akan TETAP TERHUBUNG stabil tanpa perlu
    echo ganti IP secara manual lagi!
    echo ========================================================
) else (
    echo.
    echo [PERINGATAN] Gagal menjalankan adb reverse.
    echo Pastikan:
    echo 1. HP sudah tercolok kabel USB ke laptop.
    echo 2. Fitur 'USB Debugging' sudah aktif di Opsi Pengembang HP Anda.
    echo 3. Pilih 'Izinkan USB Debugging' pada layar HP jika muncul popup.
)

echo.
pause
