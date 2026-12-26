@echo off
title Fix Dual-Boot Windows UTC Clock

net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Meminta izin Administrator...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

echo Mengatur Windows agar membaca jam BIOS ^(RTC^) sebagai UTC...
reg add "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\TimeZoneInformation" /v RealTimeIsUniversal /t REG_DWORD /d 1 /f
if %errorlevel% neq 0 (
    echo.
    echo [GAGAL] Tidak bisa mengubah Registry Windows.
    pause
    exit /b 1
)

echo.
echo Mencoba sinkronisasi jam Windows ^(w32time^)...
net start w32time >nul 2>&1
w32tm /resync /force >nul 2>&1
if %errorlevel% equ 0 (
    echo Sinkronisasi waktu berhasil.
) else (
    echo Sinkronisasi otomatis dilewati ^(pastikan internet aktif atau klik Sync now di Pengaturan Date and time^).
)

echo.
echo [SELESAI] RealTimeIsUniversal=1 berhasil diterapkan.
echo Restart Windows 1x jika jam di taskbar belum langsung menyesuaikan.
pause
