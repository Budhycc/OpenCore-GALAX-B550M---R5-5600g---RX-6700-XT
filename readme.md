# OpenCore EFI — AMD Ryzen 5 5600G + Radeon RX 6700 XT (GALAX B550M)

Konfigurasi OpenCore `1.0.8` untuk menjalankan **macOS Sequoia 15.8.5 (`24H350`)** pada sistem desktop berbasis **AMD Ryzen 5 5600G** dan **AMD Radeon RX 6700 XT**.

> [!IMPORTANT]
> **Status Sleep Mode — Tidak Diuji (Cacat Hardware/Motherboard)**
> Mode *Sleep* pada konfigurasi macOS ini **tidak diuji dan tidak didukung**, karena motherboard **GALAX B550M** pada mesin ini sudah memiliki cacat/masalah pada fitur *sleep* bahkan saat dijalankan di sistem operasi Windows. Disarankan menonaktifkan *auto-sleep* di System Settings macOS dan melakukan *Shut Down* bila tidak digunakan.

---

## 1. Spesifikasi Hardware & Status Verifikasi

| Komponen | Detail | Status di macOS Sequoia 15.8.5 | Catatan Konfigurasi |
| :--- | :--- | :--- | :--- |
| **CPU** | AMD Ryzen 5 5600G (6-Core / 12-Thread, Family `19h`, `3,9 GHz` base) | Berjalan Normal | `ProvideCurrentCpuInfo = True`, `ProcessorType = 1537`, `acpi-cpu-frequency = 3900000000` (`3,9 GHz`), `revcpuname = AMD Ryzen 5 5600G` |
| **Motherboard** | GALAX B550M (BIOS `5.17`) | Berjalan Normal | `ExposeSensitiveData = 14` (`0x0E`) untuk info board di AMD Power Tool; **Sleep tidak diuji** |
| **GPU Diskret** | AMD Radeon RX 6700 XT (12 GB) | Akselerasi Penuh | `NootRX.kext v1.0.0`, `SMCRadeonSensors.kext v2.4.0`, `ResizeAppleGpuBars = -1` |
| **iGPU** | AMD Radeon Graphics (Cezanne) | Dinonaktifkan di macOS | Tidak digunakan sebagai display utama |
| **Audio Onboard** | Realtek ALC662 (`AZAL` → `HDEF`) | Berjalan Normal | `AppleALC.kext v1.9.8` + `alcid=11` + ACPI patch `AZAL -> HDEF` (*Built-in Output/Digital Output/Mic/Line Input* + HDMI audio) |
| **Wi-Fi** | Intel Dual Band Wireless-AC 7265 (`8087:0A2A` combo) | Berjalan Normal | `AirportItlwm.kext v2.4.0` (`MinKernel 24.2.0` – `MaxKernel 24.99.99`) |
| **Bluetooth** | Intel Wireless Bluetooth (`8087:0A2A`) | Berjalan Normal | `BlueToolFixup.kext v2.7.2` + `IntelBluetoothFirmware.kext v2.4.0` + `IntelBTPatcher.kext v2.4.0` + `ExtendBTFeatureFlags = True` (port internal `HS03`) |
| **Ethernet** | Realtek RTL8111 Gigabit LAN | Berjalan Normal | `RealtekRTL8111.kext v3.0.0` |
| **USB Controllers** | `PTXH` (14 port chipset) + `XHC0` & `XHC1` (CPU) | Berjalan Normal | Dipetakan via `UTBMap.kext v1.1` + `USBToolBox.kext v1.2.0` (`XhciPortLimit = False`) |
| **Sensor & Power CPU** | AMD Ryzen CPU Power & Temp / GPU Temp | Berjalan Normal | `AMDRyzenCPUPowerManagement.kext v0.7.2` + `SMCAMDProcessor.kext v1.0.1` + `SMCRadeonSensors.kext v2.4.0` (`TC0*`, `TG0*`) |
| **SSD macOS** | RX7 2.5" SATA 256 GB (`disk1`) | Berjalan Normal + TRIM Aktif | `ThirdPartyDrives = True` + NVRAM `EnableTRIM = <01000000>` (`TRIM Support: Yes`) |
| **Sleep / Wake** | Manajemen Daya Tidur | **Tidak Diuji** | Tidak dites karena cacat fitur *sleep* bawaan motherboard GALAX B550M (bermasalah juga di Windows) |

---

## 2. Peta Perangkat & USB Mapping

### Jalur ACPI & PCIe Utama
- **Audio Onboard (`HDEF`):** `PciRoot(0x0)/Pci(0x8,0x1)/Pci(0x0,0x6)` (semula `AZAL`, di-rename lewat `ACPI -> Patch`).
- **Embedded Controller & RTC/IRQ:** Menggunakan `SSDT-EC.aml` dan patch IRQ HPET/PIC/TMR/RTC0 (`SSDT-HPET.aml`) serta `SSDT-CPUR.aml` + `SSDT-USBX.aml`.

### USB Mapping (`UTBMap.kext v1.1`)
- **`PTXH` (Chipset USB 14-port):** Semua port aktif dipetakan; **Bluetooth Intel (`8087:0A2A`)** terpasang di `HS03` dengan `UsbConnector = 255` (Internal) agar fitur kontinuitas dan manajemen daya Bluetooth berjalan semestinya.
- **`XHC0` & `XHC1` (Controller CPU):** Susunan HS/SS yang tertukar sudah diperbaiki (`HS01=1`, `HS02=2`, `SS01=5`, `SS02=6`) sehingga port USB 3 belakang/depan terbaca penuh baik di kecepatan USB 2.0 maupun USB 3.x.

---

## 3. Layout Penyimpanan (`diskutil`)

| Disk | Perangkat | Skema & Partisi | Keterangan |
| :--- | :--- | :--- | :--- |
| **`disk0`** | PNY CS1031 500GB NVMe SSD | Windows (`disk0s1` 104.9 MB ESP) | Partisi EFI Windows dibiarkan utuh / tidak disentuh |
| **`disk1`** | RX7 2.5 256GB SATA SSD | `disk1s1` (255.7 GB APFS Container `disk2`) + `disk1s2` (358.6 MB FAT32 `EFI`) | Partisi boot macOS Sequoia `15.8.5 (24H350)` mandiri |
| **`disk3` – `disk5`** | HDD Sekunder (`OOS1500G128M`, `ST250DM000-1BD141`, `TOSHIBA MK2555GSX H`) | MBR / GPT | Drive data sekunder |

> [!TIP]
> **Auto-Mount EFI Dinonaktifkan di macOS (`disk1s2`)**
> Partisi EFI SSD SATA (`UUID=DF7D453F-0A86-3E83-A33D-D6159E6072A4`) tidak di-mount otomatis saat startup berkat entri `/etc/fstab`:
> `UUID=DF7D453F-0A86-3E83-A33D-D6159E6072A4 none msdos rw,noauto`

---

## 4. Struktur Folder EFI & Daftar Modul (`EFI/OC/`)

```text
EFI/
├── BOOT/
│   └── BOOTx64.efi
└── OC/
    ├── config.plist
    ├── ACPI/
    │   ├── SSDT-CPUR.aml
    │   ├── SSDT-EC.aml
    │   ├── SSDT-HPET.aml
    │   └── SSDT-USBX.aml
    ├── Drivers/
    │   ├── AudioDxe.efi          # (Disabled di repo; aktif di SSD harian)
    │   ├── HfsPlus.efi
    │   ├── OpenCanopy.efi
    │   ├── OpenRuntime.efi
    │   └── ResetNvramEntry.efi
    ├── Kexts/
    │   ├── AMDRyzenCPUPowerManagement.kext (0.7.2)
    │   ├── AirportItlwm.kext (2.4.0)
    │   ├── AppleALC.kext (1.9.8)
    │   ├── AppleMCEReporterDisabler.kext (1.2)
    │   ├── BlueToolFixup.kext (2.7.2)
    │   ├── IntelBTPatcher.kext (2.4.0)
    │   ├── IntelBluetoothFirmware.kext (2.4.0)
    │   ├── Lilu.kext (1.7.2)
    │   ├── NVMeFix.kext (1.1.3)
    │   ├── NootRX.kext (1.0.0)
    │   ├── RealtekRTL8111.kext (3.0.0)
    │   ├── RestrictEvents.kext (1.1.6)
    │   ├── SMCAMDProcessor.kext (1.0.1)
    │   ├── SMCRadeonSensors.kext (2.4.0)
    │   ├── USBToolBox.kext (1.2.0)
    │   ├── UTBDefault.kext       # (Ada di folder, TIDAK diaktifkan di config.plist)
    │   ├── UTBMap.kext (1.1)
    │   ├── VirtualSMC.kext (1.3.8)
    │   └── itlwm.kext (2.3.0)    # (Ada di folder, TIDAK diaktifkan di config.plist)
    └── Tools/
        └── OpenShell.efi
```

---

## 5. Konfigurasi Repo vs Boot Harian SSD SATA (`disk1s2`)

Untuk menjaga repository tetap aman, mudah di-debug, dan bersih dari serial SMBIOS pribadi, [EFI/OC/config.plist](EFI/OC/config.plist) di repository menyimpan konfigurasi dasar/troubleshooting, sedangkan EFI pada SSD SATA (`disk1s2`) memiliki beberapa penyesuaian harian:

| Pengaturan | Konfigurasi Repo (`EFI/OC/config.plist`) | Konfigurasi Harian SSD SATA (`disk1s2`) |
| :--- | :--- | :--- |
| **SMBIOS (`PlatformInfo -> Generic`)** | `MacPro7,1` dengan placeholder netral (`W00000000001`, `M0000000000000001`, UUID nol, `ROM = ESIzRFVm`) | `MacPro7,1` dengan serial & UUID aktif mesin |
| **Verbose & Debug Log** | Aktif (`-v`, `Misc -> Debug -> Target = 3`) | Nonaktif / quiet boot (`Target = 0`) |
| **OpenCore Picker** | `ShowPicker = True`, `ScanPolicy = 0`, `Timeout = 5` | `ShowPicker = False`, `PollAppleHotKeys = True`, `ScanPolicy = 983299` (`0x0F0103`), `EFI/BOOT/.contentVisibility = Disabled` |
| **RestrictEvents (`revpatch`)** | `revpatch=cpuname,pci,sbvmm` | `revpatch=cpuname,pci` (tanpa `sbvmm` untuk menyembunyikan update OTA Tahoe) |
| **Boot Chime (`UEFI -> Audio`)** | `AudioDxe.efi = False`, `AudioSupport = False`, `PlayChime = Disabled` | `AudioDxe.efi = True`, `AudioSupport = True`, `PlayChime = Enabled` *(belum diuji reboot)* |
| **`DmgLoading`** | `Signed` | `Any` |

### Pengaturan Inti yang Disamakan di Keduanya
- **ACPI Patches (`Enabled = True`):** `HPET _STA to XSTA`, `HPET _CRS to XCRS`, `PIC IRQ 2`, `TMR IRQ 0`, `RTC0 IRQ 8`, dan `Rename AZAL to HDEF`.
- **Booter Quirks:** `EnableWriteUnprotector = True`, `DevirtualiseMmio = False`, `RebuildAppleMemoryMap = False`, `SetupVirtualMap = False`, `SyncRuntimePermissions = False`, `ResizeAppleGpuBars = -1`.
- **Kernel Quirks:** `DummyPowerManagement = True`, `ExtendBTFeatureFlags = True`, `PanicNoKextDump = True`, `PowerTimeoutKernelPanic = True`, `ProvideCurrentCpuInfo = True`, `ThirdPartyDrives = True`, `XhciPortLimit = False`.
- **Security:** `AllowSetDefault = True`, `ExposeSensitiveData = 14` (`0x0E`), `SecureBootModel = Disabled`, `Vault = Optional`.
- **NVRAM (`4D1FDA02-...` & `7C436110-...`):** `acpi-cpu-frequency = 3900000000` (tidak masuk `NVRAM -> Delete` agar tersimpan persisten), `revcpuname = AMD Ryzen 5 5600G`, `EnableTRIM = <01000000>`, `npci=0x3000`, `alcid=11`, `revcpu=1`, `itlwm_cc=ID`, `csr-active-config = <00000000>`, `prev-lang:kbd = en-US:0`.

---

## 6. Catatan Kesiapan macOS Tahoe (`macOS 26` / `Darwin 25.x`)

- **Komponen yang sudah mendukung Darwin 25.x:** OpenCore `1.0.8`, `Lilu.kext v1.7.2`, dan patch kernel AMD Vanilla di `config.plist` (`MaxKernel = 25.99.99`).
- **Keterbatasan di Tahoe:**
  1. `AirportItlwm.kext v2.4.0` saat ini dibatasi hingga `MaxKernel = 24.99.99` (macOS Sequoia); di Tahoe perlu beralih ke `itlwm.kext` + aplikasi HeliPort.
  2. macOS Tahoe menghapus `AppleHDA.kext` bawaan, sehingga audio analog via `AppleALC.kext` memerlukan *workaround* tambahan (seperti `VoodooHDA` atau injeksi ulang `AppleHDA`) apabila ingin upgrade ke Tahoe.

---

## 7. Checklist Sebelum Memakai Config Repo
1. Generate SMBIOS `MacPro7,1` baru (`SystemSerialNumber`, `MLB`, `SystemUUID`, dan `ROM`) menggunakan GenSMBIOS sebelum boot atau sebelum login layanan Apple.
2. Validasi perubahan `config.plist` dengan `ocvalidate`.
3. Jika hendak melakukan instalasi bersih atau debugging awal, biarkan `ShowPicker = True` dan flag `-v` tetap aktif hingga sistem stabil.
