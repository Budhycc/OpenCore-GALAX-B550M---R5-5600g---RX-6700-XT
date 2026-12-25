# Audit Mesin & Konfigurasi OpenCore (Target: macOS Sequoia 15)

Dokumen ini berisi hasil pembacaan langsung perangkat keras, tabel ACPI/SMBIOS, topologi PCIe/USB, penyimpanan, serta konfigurasi **OpenCore 1.0.8 RELEASE** yang telah disusun khusus untuk **macOS Sequoia (15.x / Darwin 24.x)** pada mesin ini.

---

## 1. Ringkasan Spesifikasi Mesin

| Komponen | Detail Terdeteksi | Catatan OpenCore |
| :--- | :--- | :--- |
| **CPU** | AMD Ryzen 5 5600G with Radeon Graphics (Socket AM4, Family 25 / `19h` Zen 3 Cezanne, Model 80 / `0x50`, Stepping 0, CPUID `0x00A50F00`) | 6 Core / 12 Thread (Base 3.9 GHz, Max 4.45 GHz; L1 384 KB, L2 3 MB, L3 16 MB). Memerlukan **AMD Vanilla Kernel Patches** (`cpuid_cores_per_package` = **6** / `06`) + `ProvideCurrentCpuInfo = True`. |
| **Motherboard** | GALAX B550M (`Ver1.0`, System Manufacturer: `GALAXY`, Product: `GALAX B550M`, Version: `G10g`) | Chipset AMD B550 Promontory. Wajib **`SSDT-CPUR.aml`** dan penyesuaian ACPI LPC bridge ke `SBRG` (bukan `LPCB`). |
| **BIOS / UEFI** | American Megatrends Inc. (`AMI`), Versi `5.17`, Tanggal `2022/01/04` (ROM 16 MB, SMBIOS 3.3) | **UEFI Secure Boot saat ini AKTIF (`UEFISecureBootEnabled = 1`)** — **wajib dimatikan** di BIOS sebelum boot OpenCore. |
| **RAM** | 16 GB DDR4-3200 Dual Channel (`2 × 8192 MB`, `1.20V`, Part `GD2.1827CC.005`) | Terpasang di `DIMM 1` (`P0 CHANNEL A` & `P0 CHANNEL B`), `DIMM 0` di kedua channel kosong (maks 128 GB / 4 slot). |
| **GPU Utama (dGPU)** | AMD Radeon RX 6700 XT (Navi 22, `VEN_1002&DEV_73DF&SUBSYS_2310148C&REV_C5`, VBIOS `113-001-X01`, 12 GB VRAM, PCIe 4.0 x16) | **Tidak didukung native tanpa patch.** Wajib menggunakan **`NootRX.kext`** dan **dilarang memakai `WhateverGreen.kext`**. |
| **iGPU (Vega APU)** | Nonaktif sebagai Display (`PCI\VEN_1022&DEV_145A` berstatus *Non-Essential Instrumentation* di `GP17/VGA_`) | Bagus untuk macOS — biarkan iGPU nonaktif dan gunakan output display hanya dari RX 6700 XT. |
| **Monitor** | LG FHD (`DISPLAY\GSM5C66`, native `1920×1080`, EDID 2024) | Terhubung ke AMD Radeon RX 6700 XT. |
| **Audio Onboard** | Controller: AMD HD Audio (`VEN_1022&DEV_15E3&SUBSYS_1C6C1220`), Codec aktual: **Realtek ALC662** (`VEN_10EC&DEV_0662&REV_1003`) | **Penting:** SMBIOS Type 41 BIOS menulis string `"Realtek ALC1220"`, tetapi codec aktual pada bus `HDAUDIO` adalah **Realtek ALC662** (`DEV_0662`). Gunakan `AppleALC.kext` dengan `alcid` khusus **ALC662**. |
| **Audio GPU** | AMD HD Audio (`VEN_1002&DEV_AB28`, codec `VEN_1002&DEV_AA01` rev `1008`) + Audio CPU (`1002:1637` / `AA01` rev `1007`) | Audio HDMI/DP dari RX 6700 XT berjalan lewat `NootRX.kext` / `AppleALC.kext`. |
| **Ethernet (LAN)** | Realtek PCIe GbE Family Controller (`VEN_10EC&DEV_8168&SUBSYS_012310EC&REV_15`) | Chipset **RTL8111/8168** — gunakan **`RealtekRTL8111.kext`** (bukan `RTL812xLucy`). |
| **Wi-Fi** | Intel(R) Dual Band Wireless-AC 7265 (`VEN_8086&DEV_095A&SUBSYS_50108086&REV_61`) | Gunakan **`AirportItlwm.kext` (`laobamac/itlwm v2.4.0-alpha` Sequoia)** untuk Wi-Fi native tanpa `HeliPort`, atau `itlwm.kext` + `HeliPort` sebagai fallback. |
| **Bluetooth** | Intel(R) Wireless Bluetooth(R) (`USB\VID_8087&PID_0A2A&REV_0001`) | Terhubung via USB internal `PTXH` Port 7 (`PO7_`). Gunakan **`IntelBluetoothFirmware.kext`** + **`IntelBTPatcher.kext`** + **`BlueToolFixup.kext`**. |
| **NVMe SSD** | PNY CS1031 500GB SSD (FW `CS103C00`), Controller Phison PS5013-E13T (`VEN_1987&DEV_5013&REV_01`, PCIe 3.0 x4) | Berisi Windows (`C:\`, GPT, **ESP 100 MiB**). Gunakan **`NVMeFix.kext`**. |
| **SATA Controller** | AMD SATA AHCI Controller (`VEN_1022&DEV_43EB&SUBSYS_10621B21`) | Terhubung 4 drive SATA (lihat bagian Penyimpanan di bawah). |
| **TPM 2.0 & VBS** | AMD fTPM 2.0 (`ACPI\MSFT0101\1` di `\_SB.TPM_`); VBS/HVCI nonaktif (`0`) | Tidak menghalangi macOS; cukup pastikan `Secure Boot` dimatikan di BIOS. |

---

## 2. Peta Perangkat PCIe, ACPI Path, & `DeviceProperties`

Path berikut diambil langsung dari `LocationPaths` Windows PnP pada mesin ini dan bisa dipakai langsung sebagai acuan `DeviceProperties` di `config.plist` atau pengecekan `gfxutil` / `IORegistryExplorer`:

| Perangkat | PCI Hardware ID | PCIe Path (`LocationPaths`) | ACPI Path |
| :--- | :--- | :--- | :--- |
| **RX 6700 XT (GPU)** | `VEN_1002&DEV_73DF&SUBSYS_2310148C&REV_C5` | `PciRoot(0x0)/Pci(0x1,0x1)/Pci(0x0,0x0)/Pci(0x0,0x0)/Pci(0x0,0x0)` | `\_SB.PCI0.GPP0.SWUS.SWDS.VGA_` |
| **RX 6700 XT Audio** | `VEN_1002&DEV_AB28&SUBSYS_AB281002&REV_00` | `PciRoot(0x0)/Pci(0x1,0x1)/Pci(0x0,0x0)/Pci(0x0,0x0)/Pci(0x0,0x1)` | `\_SB.PCI0.GPP0.SWUS.SWDS.HDAU` |
| **NVMe (PNY CS1031)** | `VEN_1987&DEV_5013&SUBSYS_50131987&REV_01` | `PciRoot(0x0)/Pci(0x2,0x2)/Pci(0x0,0x0)` | `\_SB.PCI0.GPP4.NVME` |
| **USB xHCI Chipset** | `VEN_1022&DEV_43EE&SUBSYS_11421B21&REV_00` | `PciRoot(0x0)/Pci(0x2,0x1)/Pci(0x0,0x0)` | `\_SB.PCI0.GPP3.PTXH` |
| **SATA AHCI Chipset** | `VEN_1022&DEV_43EB&SUBSYS_10621B21&REV_00` | `PciRoot(0x0)/Pci(0x2,0x1)/Pci(0x0,0x1)` | `\_SB.PCI0.GPP3.PT01` |
| **Wi-Fi (Intel AC 7265)** | `VEN_8086&DEV_095A&SUBSYS_50108086&REV_61` | `PciRoot(0x0)/Pci(0x2,0x1)/Pci(0x0,0x2)/Pci(0x0,0x0)/Pci(0x0,0x0)` | `\_SB.PCI0.GPP3.PT02.PT20.DEV0` |
| **LAN (Realtek 8168)** | `VEN_10EC&DEV_8168&SUBSYS_012310EC&REV_15` | `PciRoot(0x0)/Pci(0x2,0x1)/Pci(0x0,0x2)/Pci(0x1,0x0)/Pci(0x0,0x0)` | `\_SB.PCI0.GPP3.PT02.PT21` (Dev `0000`) |
| **Audio Onboard (ALC662)** | `VEN_1022&DEV_15E3&SUBSYS_1C6C1220&REV_00` | `PciRoot(0x0)/Pci(0x8,0x1)/Pci(0x0,0x6)` | `\_SB.PCI0.GP17.AZAL` |
| **USB xHCI CPU #1** | `VEN_1022&DEV_1639&SUBSYS_79141022&REV_00` | `PciRoot(0x0)/Pci(0x8,0x1)/Pci(0x0,0x3)` | `\_SB.PCI0.GP17.XHC0` |
| **USB xHCI CPU #2** | `VEN_1022&DEV_1639&SUBSYS_79141022&REV_00` | `PciRoot(0x0)/Pci(0x8,0x1)/Pci(0x0,0x4)` | `\_SB.PCI0.GP17.XHC1` |
| **LPC / ISA Bridge** | `VEN_1022&DEV_790E&SUBSYS_790E1022&REV_51` | `PciRoot(0x0)/Pci(0x14,0x3)` | `\_SB.PCI0.SBRG` |
| **AMD SMBus** | `VEN_1022&DEV_790B&SUBSYS_790B1022&REV_51` | `PciRoot(0x0)/Pci(0x14,0x0)` | `\_SB.PCI0.D01C` |

---

## 3. Penyimpanan & Partisi Saat Ini

| Disk / Bus | Model Drive | Tipe & Skema | Drive Windows (Label) | Kapasitas | Rekomendasi untuk macOS |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Disk 4** (NVMe) | `PNY CS1031 500GB SSD` | NVMe PCIe 3.0 x4, **GPT** | `C:\` (`Windows`) | ~498.89 GB | Drive utama Windows. **ESP hanya berukuran 100 MiB** (cukup untuk menyimpan folder `EFI/OC`, tetapi **kurang** dari syarat Disk Utility macOS ≥ 200 MiB jika ingin instal macOS di disk yang sama tanpa resize/partisi ulang). |
| **Disk 0** (SATA 0) | `RX7 2.5 256GB` | SATA SSD, **GPT** | `G:\` (`RX7 Sata`) | ~256.06 GB | **Kandidat terbaik** jika ingin drive terpisah khusus macOS (format ulang GPT dengan ESP ≥ 200 MiB + APFS jika data sudah dipindahkan). |
| **Disk 1** (SATA 1) | `OOS1500G128M` | SATA HDD, **MBR** | `F:\` (`Other Stuff`) | ~1500.30 GB | Drive data (skema MBR, tidak cocok untuk instalasi macOS UEFI). |
| **Disk 2** (SATA 2) | `ST250DM000-1BD141` | SATA HDD, **GPT** | `D:\` (`Data`) | ~250.04 GB | Drive data SATA. |
| **Disk 3** (SATA 3) | `TOSHIBA MK2555GSX H` | SATA 2.5" HDD, **GPT** | `E:\` (`Near Death (SLOW)`) | ~250.06 GB | **Jangan digunakan untuk OS / OpenCore** (sesuai label, lambat/berisiko rusak). |

---

## 4. Temuan Penting ACPI (`DSDT` & `SSDT`) & USB Mapping

### A. Temuan ACPI Mesin (`HKLM\HARDWARE\ACPI`)
1. **LPC Bridge bernama `SBRG`, bukan `LPCB`:**
   Di DSDT board ini (`ALASKA / A M I`), device ISA/LPC berada di `\_SB.PCI0.SBRG`. File prebuilt `OpenCore-1.0.8-RELEASE\Docs\AcpiSamples\Binaries\SSDT-EC-USBX.aml` bawaan OpenCore menargetkan `\_SB.PCI0.LPCB` (yang **tidak ada** di board ini). Sebaiknya buat `SSDT-EC` / `SSDT-EC-USBX` melalui **SSDTTime** dari dump DSDT mesin ini atau ubah scope-nya ke `\_SB.PCI0.SBRG`.
2. **Tidak ada Embedded Controller (`PNP0C09`) fisik:**
   Tidak ditemukan perangkat `EC0`/`H_EC` ber-HID `PNP0C09` pada DSDT/SSDT, sehingga cukup menyuntikkan fake `Device (EC)` (`_HID = "ACID0001"`) + `Device (USBX)`.
3. **CPU didefinisikan di `SSD2` (`CPUSSDT`) sebagai `\_SB.PLTF` (`ACPI0010`):**
   Terdiri dari `C000` sampai `C00B` (`ACPI0007`) untuk 12 thread. Karena chipsetnya **B550**, **`SSDT-CPUR.aml`** wajib disertakan agar macOS tidak kernel panic / stuck terkait definisi CPU pada B550/A520.
4. **RTC & AWAC (`RTC0` tanpa `AWAC`):**
   - Tidak ada perangkat `AWAC` (`ACPI000E`), sehingga **`SSDT-AWAC` tidak diperlukan**.
   - `RTC0` (`PNP0B00`) berada di `\_SB.PCI0.SBRG.RTC0` tanpa metode `_STA`, dengan rentang I/O `0x70-0x71` (length `2`) dan `IRQ 8` yang hanya aktif saat `HPEN == 0`. Jika boot macOS macet pada fase PCI Configuration / RTC atau audio/USB bermasalah IRQ, pertimbangkan `SSDT-HPET.aml` (hasil **SSDTTime**) dan/atau penyesuaian rentang `RTC0` ke `SBRG`.
5. **Audio Onboard bernama `AZAL`:**
   Controller audio `1022:15E3` berada di `\_SB.PCI0.GP17.AZAL` (bukan `HDEF`). Jika `AppleALC.kext` tidak mendeteksi codec dengan `alcid`, tambahkan patch rename ACPI `AZAL` → `HDEF` (`Find: 415A414C`, `Replace: 48444546`).

### B. USB Controllers & Perangkat Terhubung Saat Scan
Mesin ini memiliki **3 USB 3.10 xHCI Controller** terpisah (`PTXH` pada chipset B550, serta `XHC0` dan `XHC1` pada CPU Ryzen 5600G):

- **`PTXH` (`PCI\VEN_1022&DEV_43EE`, `\_SB.PCI0.GPP3.PTXH`)** — port terdeteksi aktif:
  - `POT5` (`Port 5`): `USB\VID_3537&PID_2106` (USB Input Device)
  - `PO7_` (`Port 7`): `USB\VID_8087&PID_0A2A` (**Intel Wireless Bluetooth** — **WAJIB diset tipe `Internal (255)`** saat mapping di `USBToolBox`!)
  - `PO11` (`Port 11`): `USB\VID_046D&PID_C084` (Logitech G102 Prodigy Gaming Mouse)
  - `PO12` (`Port 12`): `USB\VID_1C4F&PID_0084` (USB Keyboard)
  - `PO13` (`Port 13`): `USB\VID_1A2C&PID_1507` (ARGB LED Controller — header internal, set `Internal (255)` atau nonaktifkan)
- **`XHC0` (`PCI\VEN_1022&DEV_1639`, `\_SB.PCI0.GP17.XHC0`)** — tidak ada perangkat tercolok saat scan.
- **`XHC1` (`PCI\VEN_1022&DEV_1639`, `\_SB.PCI0.GP17.XHC1`)** — tidak ada perangkat tercolok saat scan.

> Gunakan `USB TOOL BOX.zip` (`Windows.exe`) di Windows sambil mencolokkan flashdisk USB 2.0 dan USB 3.0 ke setiap port fisik casing & belakang motherboard agar semua port aktif terpetakan menjadi `UTBMap.kext` + `USBToolBox.kext` (pakai `USBToolBox.kext` dari `USBToolBox-1.2.0-RELEASE.zip`, tanpa `UTBDefault.kext`).

---

## 5. Struktur Folder Kerja & Berkas yang Diunduh

Folder kerja telah diekstrak, dirapikan, dan dilengkapi paket yang sebelumnya kurang:

```text
d:\OpenCore R5 5600g + RX 6700 XT\
├── EFI\                         ← Folder EFI utama OpenCore 1.0.8 RELEASE (42.77 MB, siap pakai)
│   ├── BOOT\BOOTx64.efi
│   └── OC\
│       ├── config.plist         ← Sudah disusun khusus mesin ini & lolos ocvalidate.exe (0 error)
│       ├── OpenCore.efi
│       ├── ACPI\                ← SSDT-CPUR.aml, SSDT-EC.aml, SSDT-USBX.aml, SSDT-HPET.aml
│       ├── Drivers\             ← OpenRuntime, HfsPlus, OpenCanopy, AudioDxe, ResetNvramEntry
│       ├── Kexts\               ← 16 kext (Lilu, VirtualSMC, NootRX, RestrictEvents, AppleALC, dll.)
│       ├── Resources\           ← Audio, Font, Image (GoldenGate), Label dari OcBinaryData
│       └── Tools\OpenShell.efi
├── com.apple.recovery.boot\     ← BaseSystem.dmg (884 MB) + BaseSystem.chunklist (dipindah ke root agar sejajar EFI)
├── Extracted\                   ← Hasil ekstrak rapi (ACPI dump/DSL, AMD_Vanilla, Drivers, Kexts RELEASE)
├── Reference_OpenCore\          ← OpenCore-1.0.8-RELEASE & OpenCore-1.0.8-DEBUG (Docs, Utilities, Sample.plist)
├── Tools\
│   ├── USBToolBox\dist\Windows.exe  ← Jalankan di Windows untuk membuat UTBMap.kext khusus mesin ini
│   ├── SSDTTime\                    ← Lengkap dengan iasl.exe (20251212), iasl-legacy.exe, dan Results\
│   └── macOS_Apps\                  ← AMD Power Gadget.app & HeliPort.dmg (untuk dipakai di macOS)
└── _Archive_Zips_&_Unused\
    ├── Original_Zips\           ← Semua arsip .zip asli + unduhan baru + varian -DEBUG
    └── Unused_Or_Conflicting\   ← WhateverGreen-1.7.1 (bentrok NootRX), RTL812xLucy, VoodooI2C, VoodooPS2
```

### Berkas yang Baru Diunduh dari Internet & Dihasilkan
- **`VirtualSMC.kext` (`v1.3.8 RELEASE`)** — Diunduh dari GitHub `acidanthera/VirtualSMC` (fondasi SMC wajib).
- **`NootRX.kext` (`v1.0.0 RELEASE`, build `2026-10-10`, UUID `4561BF3A-72F4-3A0A-A8AA-0A8E52896432`)** — Diunduh dari `ChefKissInc/NootRX` (`nightly.link`) untuk akselerasi grafis RX 6700 XT / Navi 22; build nightly `2026-11-21` dipisahkan ke `_Archive_Zips_&_Unused\Unused_Or_Conflicting` karena memiliki regresi kernel panic `kernelmanagerd` (`type = 14 page fault`) pada Sequoia `15.8.x`, dan `WhateverGreen` tetap dipisahkan karena bentrok dengan `NootRX`.
- **`RestrictEvents.kext` (`v1.1.6 RELEASE`)** — Diunduh dari GitHub `acidanthera/RestrictEvents` (untuk SMBIOS `MacPro7,1` & penyesuaian info CPU/memori).
- **`SSDT-CPUR.aml` & `.dsl`** — Diunduh dari Dortania `Getting-Started-With-ACPI` (wajib untuk chipset AMD B550, cocok dengan `SSD2` `\_SB.PLTF.C000..C00B`).
- **`SSDT-EC.aml`, `SSDT-USBX.aml`, `SSDT-HPET.aml`, & `patches_OC.plist`** — Dibuat langsung dari dump ACPI (`DSDT.aml` + `SSD*.aml`) mesin ini menggunakan **`SSDTTime`** + `iasl.exe` `20251212`:
  - `SSDT-EC.aml` menargetkan `\_SB.PCI0.SBRG` (karena board tidak memakai `LPCB`).
  - `SSDT-HPET.aml` + 5 patch ACPI (`HPET _STA -> XSTA`, `HPET _CRS -> XCRS`, `PIC IRQ 2`, `TMR IRQ 0`, `RTC0 IRQ 8`) mengatasi konflik IRQ `0/2/8` yang terdeteksi pada `DSDT.aml` mesin ini.
- **`AMD_Vanilla` `patches.plist`** — Diunduh dari `AMD-OSX/AMD_Vanilla` dan 4 patch `cpuid_cores_per_package` sudah diubah menjadi **`6` (`06`)** core fisik untuk Ryzen 5 5600G.
- **`OcBinaryData` (`Resources/`)** — Diunduh dari `acidanthera/OcBinaryData` untuk tema GUI `OpenCanopy` (`Acidanthera\GoldenGate`).
- **`AirportItlwm.kext` (`laobamac/itlwm v2.4.0-alpha`, Sequoia target, commit `7204c69`)** — Diunduh dari `laobamac/itlwm` agar Intel AC 7265 (`0x095a8086`) bekerja secara native lewat antarmuka WCL/Wi-Fi macOS Sequoia `15.2+` (Darwin `24.2.0–24.99.99`) **tanpa** OCLP Root Patch, `IOSkywalkFamily` block, `IO80211FamilyLegacy`, atau `AMFIPass`.
- **`HeliPort.dmg`** — Diunduh dari `OpenIntelWireless/HeliPort` (aplikasi pendamping opsional jika suatu saat memakai mode fallback `itlwm.kext`).

- **`EFI\OC\Kexts\` (Urutan Load Khusus macOS Sequoia):**
  1. `Lilu.kext` (`1.7.2`)
  2. `VirtualSMC.kext` (`1.3.8`)
  3. `NootRX.kext` (`1.0.0`, mendukung `KernelVersion::Sequoia` & RX 6700 XT `0x73DF`; otomatis melewati patch AGDP di `MacPro7,1`)
  4. `RestrictEvents.kext` (`1.1.6`)
  5. `AppleALC.kext` (`1.9.8`, untuk Realtek ALC662)
  6. `AppleMCEReporterDisabler.kext` (`1.2`)
  7. `RealtekRTL8111.kext` (`3.0.0`, built SDK `macosx15.2`)
  8. `itlwm.kext` (`2.3.0`, **`Enabled = False`** sebagai cadangan/fallback; **dilarang** diaktifkan bersamaan dengan `AirportItlwm.kext`) & **`AirportItlwm.kext`** (`laobamac v2.4.0-alpha` Sequoia, **`Enabled = True`**, `MinKernel = 24.2.0`, `MaxKernel = 24.99.99`)
  9. `BlueToolFixup.kext` (`2.7.2`, built SDK `macosx15.5`, **dimuat sebelum** `IntelBluetoothFirmware` agar Bluetooth stabil di Sequoia)
  10. `IntelBluetoothFirmware.kext` (`2.4.0`)
  11. `IntelBTPatcher.kext` (`2.4.0`)
  12. `NVMeFix.kext` (`1.1.3`)
  13. `USBToolBox.kext` (`1.2.0`)
  14. `UTBDefault.kext` *(sementara sampai `UTBMap.kext` dibuat)*
  15. `AMDRyzenCPUPowerManagement.kext` & `SMCAMDProcessor.kext` *(`Enabled = False` selama instalasi, bisa diaktifkan setelah Sequoia terpasang)*
- **`com.apple.recovery.boot\`:** Terverifikasi melalui `macrecovery.py verify_image` dan cocok byte-per-byte (`884.317.790 byte`) dengan **macOS Sequoia (`AP=696-28424` / `Mac-7BA5B2D9E42DDD94`)**.
- **USB Mapping (`UTBDefault.kext` → `UTBMap.kext`):** `UTBDefault.kext` dipasang sementara agar port USB tetap berjalan saat installer. Setelah siap, jalankan `Tools\USBToolBox\dist\Windows.exe` di Windows sambil mengetes seluruh port USB 2.0/3.0, set port Bluetooth internal (`PO7_`, `8087:0A2A`) ke tipe **Internal (`255`)**, lalu ganti `UTBDefault.kext` dengan `UTBMap.kext` di `EFI\OC\Kexts\` dan `config.plist`.

---

## 6. Pengaturan `config.plist`, BIOS (`GALAX B550M`), & Langkah Akhir Sebelum Boot

### A. Pengaturan BIOS (`GALAX B550M` v5.17)
- **Secure Boot:** **Disabled** *(saat ini masih aktif di Windows!)*
- **Fast Boot:** **Disabled**
- **CSM (Compatibility Support Module):** **Disabled** (UEFI Only)
- **SATA Mode:** **AHCI**
- **Above 4G Decoding:** **Enabled**
- **Re-Size BAR / Smart Access Memory:** **Disabled** (atau jika **Enabled**, ubah `Booter -> Quirks -> ResizeAppleGpuBars` di `config.plist` menjadi `0`)
- **IOMMU:** **Disabled** (disarankan untuk stabilitas DMA/macOS)
- **Integrated Graphics (iGPU 5600G):** Biarkan **Disabled / PEG** (sudah nonaktif saat ini)

### B. Ringkasan Konfigurasi Khusus macOS Sequoia di `EFI\OC\config.plist`
- **SMBIOS:** **`MacPro7,1`** (Di repo ini `SystemSerialNumber`, `MLB`, `SystemUUID`, dan `ROM` pada `EFI\OC\config.plist` sengaja diisi nilai placeholder netral `Sample.plist` agar aman di-commit ke Git; generate serial unik Anda sendiri via `Reference_OpenCore\OpenCore-1.0.8-RELEASE\Utilities\macserial\macserial.exe -m MacPro7,1 -n 1` sebelum menyalin ke EFI/USB yang dipakai boot).
- **`Booter -> Quirks` (B550):** `DevirtualiseMmio = False`, `EnableWriteUnprotector = False`, `RebuildAppleMemoryMap = True`, `SetupVirtualMap = False`, `SyncRuntimePermissions = True`, `ResizeAppleGpuBars = -1`.
- **`Kernel -> Emulate`, `Quirks`, & `Patch`:** `DummyPowerManagement = True`, `ProvideCurrentCpuInfo = True`, `XhciPortLimit = False`, `ExtendBTFeatureFlags = True`, `PanicNoKextDump = True`, `PowerTimeoutKernelPanic = True`, plus **15 patch aktif AMD Vanilla untuk Darwin 24.x (Sequoia)** (termasuk patch `leaf7` 15.0+ dan `PAT` 15.0+, dengan `6` core aktif).
- **`Misc -> Security` & `Boot`:** `PickerMode = External` (`Acidanthera\GoldenGate`), `ScanPolicy = 0`, `SecureBootModel = Disabled` *(wajib agar instalasi & update Sequoia tidak tertolak)*, `Vault = Optional`, `HideAuxiliary = True`.
- **`NVRAM` (Khusus Sequoia — Bluetooth & `RestrictEvents`):**
  - `7C436110-AB2A-4BBB-A880-FE41995C9F82`:
    - `boot-args = "-v keepsyms=1 debug=0x100 alcid=11 revcpu=1 revpatch=cpuname,pci,sbvmm"` *(mengaktifkan nama CPU kustom, menghilangkan warning PCI/RAM `MacPro7,1`, serta memulihkan OTA Software Update di Sequoia saat `SecureBootModel = Disabled`)*.
    - `bluetoothExternalDongleFailed = 00` (`AA==`) dan `bluetoothInternalControllerInfo = 00...00` (14 byte `AAAAAAAAAAAAAAAAAAA=`), juga dimasukkan di `NVRAM -> Delete` agar Bluetooth Intel tidak macet di Sequoia.
    - `prev-lang:kbd = en-US:0`. *(Jika audio ALC662 belum keluar di `alcid=11`, coba nilai lain: `5`, `7`, `12`, `13`, `15`, `16`, `17`, `18`, `19`, `66`; jika tetap belum terdeteksi, aktifkan patch `AZAL -> HDEF` yang sudah disiapkan di `ACPI -> Patch`).*
  - `4D1FDA02-38C7-4A6A-9CC6-4BCCA8B30102`:
    - `revcpuname = "AMD Ryzen 5 5600G"` *(dan terdaftar di `NVRAM -> Delete`)*.
- **Validasi:** Sudah dicek dengan `ocvalidate.exe` (OpenCore 1.0.8) → **0 issue / 0 error**.
- **Pembuatan USB Installer:** Format flashdisk ke FAT32 (skema GPT), lalu salin folder **`EFI\`** dan **`com.apple.recovery.boot\`** langsung ke root flashdisk tersebut. Pada boot pertama, pilih **Reset NVRAM** (tekan Spasi di boot picker) sebelum masuk ke installer macOS Sequoia.

---

## 7. Catatan Temuan Boot USB & Daftar Fix Post-Install

> [!NOTE]
> Catatan hasil uji langsung pada USB `H:\` agar konfigurasi kerja selama instalasi terdokumentasi dan daftar perbaikan lanjutan siap dikerjakan setelah macOS Sequoia selesai terpasang.

### A. Konfigurasi yang Terbukti Berhasil Masuk ke macOS Sequoia Recovery GUI
- **Keterbatasan BIOS `GALAX B550M` (`5.17`, `2022/01/04`):** Opsi `Above 4G Decoding` dan `Re-Size BAR Support` tidak tersedia di BIOS (`DSDT` menunjukkan `MAB = 0`, `MAL = 0`), sehingga `boot-args` menggunakan `npci=0x3000`.
- **`Booter -> Quirks` (berhasil melewati `#[EB|LOG:EXITBS:START]`):**
  - `EnableWriteUnprotector = True`
  - `RebuildAppleMemoryMap = False`
  - `SyncRuntimePermissions = False`
  - `SetupVirtualMap = False`
  - `DevirtualiseMmio = False`
- **Optimasi Kecepatan & GUI Installer (USB `H:\`):**
  - Menggunakan biner **OpenCore 1.0.8 `RELEASE`**, `Misc -> Debug -> Target = 0` (`DisplayLevel = 0`), `DmgLoading = Any` (memangkas jeda hashing ~3,3 menit saat memuat `BaseSystem.dmg`), serta `OpenCanopy.efi` + `Resources` (`Font`, `Image`, `Label` tanpa `AudioDxe.efi`).
- **Kext Selama Fase Installer & Status Post-Install:**
  - `AppleALC.kext`, `itlwm.kext`, `BlueToolFixup.kext`, `IntelBluetoothFirmware.kext`, dan `IntelBTPatcher.kext` dinonaktifkan sementara selama fase Recovery `BaseSystem.dmg` (`RealtekRTL8111.kext` tetap aktif untuk LAN, dan `AirportItlwm.kext` aktif untuk Wi-Fi native).
  - **`NootRX.kext` (`Enabled = True`, build `2026-10-10` pasca-instalasi di `H:\`):** Sempat diset `Enabled = False` khusus selama Recovery `BaseSystem.dmg`, dan **sudah diaktifkan kembali (`Enabled = True`)** di `H:\EFI\OC\config.plist` setelah macOS Sequoia `15.8.5 (24H350)` selesai terpasang. Build `2026-11-21` sebelumnya memicu kernel panic `kernelmanagerd` (`type = 14=page fault`, uptime ~30s), sehingga diganti ke build stabil `2026-10-10` (`UUID 4561BF3A-72F4-3A0A-A8AA-0A8E52896432`).
  - **`AirportItlwm.kext` (`laobamac v2.4.0-alpha` Sequoia, `Enabled = True`, `MinKernel = 24.2.0`, `MaxKernel = 24.99.99`):** Dipasang dan diaktifkan di repo maupun USB `H:\` (`itlwm.kext` tetap `Enabled = False`). Mendukung Wi-Fi native di menu bar & System Settings (WPA2-PSK & WPA2/WPA3 transition) pada Sequoia `15.2+` tanpa OCLP Root Patch, tanpa `AMFIPass`, tanpa `IOSkywalkFamily` block, dan SIP tetap aktif (`csr-active-config = 00000000`). **Catatan uji:** jika Recovery `BaseSystem.dmg` (`24.4.0`) tersendat/freeze atau Wi-Fi belum muncul di Recovery, matikan `AirportItlwm.kext` sementara selama instalasi (pakai LAN `RealtekRTL8111.kext`) lalu aktifkan lagi di macOS desktop. Catatan keterbatasan `AC 7265` & build `v2.4.0-alpha`: tidak mendukung AirDrop/AWDL/Instant Hotspot, tidak mendukung WPA3-only / PMF wajib / sebagian router WPA1+WPA2 mixed TKIP, serta iMessage/FaceTime bisa memerlukan fallback OCLP Root Patch jika tidak jalan tanpa patch.

### B. Masalah yang Dicatat & Rencana Fix Setelah Masuk Desktop (Post-Install)
1. **Port USB 2.0 Motherboard Belum Berfungsi (Pending Fix):**
   - **Kondisi saat ini:** Hanya port **USB 3 pada motherboard** (`XHC0`/`XHC1` langsung dari CPU Ryzen 5 5600G) yang berfungsi di macOS Recovery; port **USB 2.0 motherboard** (termasuk `PTXH` `1022:43EE`) belum berfungsi baik saat memakai `UTBDefault`/`UTBMap` maupun mode native tanpa kext USB (`USBToolBox` & `UTBMap` sementara diset `Enabled = False`).
   - **Tindakan nanti (di macOS desktop):** Periksa `PTXH` (`1022:43EE`), `XHC0`, dan `XHC1` langsung via **IORegistryExplorer** / `Hackintool` / `USBMap` (cek matching `IOPCIPrimaryMatch` `0x43ee1022` / `IOPathMatch`, companion USB 2.0 & USB 3.0, ACPI `PTXH`/`RHUB`, dan set port Bluetooth internal `PO7` `8087:0A2A` ke tipe `255` Internal).
2. **Aktifkan Kembali Kext Pasca-Instalasi:**
   - **`NootRX.kext`:** Sudah diaktifkan kembali (`Enabled = True`) di USB `H:\` setelah Sequoia terpasang ke SSD agar akselerasi grafis penuh RX 6700 XT aktif (menggantikan mode UEFI GOP/VESA).
   - **`AppleALC.kext`**, **`BlueToolFixup.kext` + `IntelBluetoothFirmware.kext` + `IntelBTPatcher.kext`:** Masih `Enabled = False` di `H:\` — aktifkan kembali setelah GPU terverifikasi normal untuk mengaktifkan audio Realtek ALC662 dan Bluetooth (`AirportItlwm.kext` sudah aktif untuk Wi-Fi native; jika di sistem AMD ini `AirportItlwm.kext` gagal inisialisasi di desktop seperti isu AMD tertentu, fallback ke `itlwm.kext` + `HeliPort.dmg` atau metode OCLP `IOSkywalkFamily` + `IO80211FamilyLegacy` + `AMFIPass`).
3. **Sinkronisasi Repo Lokal:**
   - Setelah seluruh perangkat (USB 2.0/3.0, RX 6700 XT, LAN/Wi-Fi/BT, audio) terverifikasi stabil di macOS terpasang, sinkronkan perubahan `config.plist` (`Booter -> Quirks`, `npci`, kext, USB map) ke [EFI\OC\config.plist](file:///D:/OpenCore%20R5%205600g%20+%20RX%206700%20XT/EFI/OC/config.plist) di repo dengan tetap mempertahankan **SMBIOS placeholder netral** agar berbeda dari SMBIOS USB/EFI produksi.

