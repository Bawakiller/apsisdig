# Panduan Hardening RTL-to-GDSII dengan LibreLane

Dokumen ini berisi langkah eksekusi aliran **RTL-to-GDSII** untuk modul portable `int8_classifier_core` menggunakan **LibreLane** (penerus OpenLane 2), beserta checklist verifikasi **DRC**, **LVS**, **KLayout**, dan analisis log **Yosys**, **OpenSTA**, serta **OpenROAD**.

> **Catatan Penting Portabilitas:**
> Target hardening ASIC adalah **hanya** `src/int8_classifier_core.sv` (bukan `fpga/int8_classifier_fpga_wrapper.sv`). Core tidak mengandung pin fisik, PLL, SRAM macro, maupun primitif vendor sehingga siap di-harden ke open PDK (`sky130A`, `gf180mcuD`, atau `ihp-sg13g2`).

---

## 1. Penyesuaian `config.json` Sebelum Run

Periksa dan sesuaikan parameter di [config.json](file:///g:/COLLEGE/gravity/apsisdig/librelane/config.json) dengan versi LibreLane dan PDK yang terpasang di environment Anda:

| Parameter | Nilai Default | Keterangan Penyesuaian |
| :--- | :--- | :--- |
| `DESIGN_NAME` | `"int8_classifier_core"` | Harus sama persis dengan nama modul top-level di `src/int8_classifier_core.sv`. |
| `VERILOG_FILES` | `["dir::../src/int8_classifier_core.sv"]` | `dir::` relatif terhadap lokasi `config.json`. Jika versi tool Anda hanya mendukung Verilog-2005 pada Yosys default, pastikan plugin `yosys-slang` / `read_slang` aktif (bawaan LibreLane modern). |
| `CLOCK_PORT` | `"clk"` | Port clock pada `int8_classifier_core`. |
| `CLOCK_PERIOD` | `10.0` (100 MHz) | Naikkan (mis. `20.0` untuk 50 MHz pada `gf180mcu`) atau turunkan setelah melihat hasil slack OpenSTA. |
| `FP_CORE_UTIL` | `45` | Persentase utilisasi standar cell terhadap luas core. Turunkan ke `35`–`40` jika terjadi *routing congestion* atau DRC spacing error. |
| `PL_TARGET_DENSITY_PCT` | `55` | Untuk LibreLane/OpenLane versi tertentu yang memakai skala `0.0–1.0` (`PL_TARGET_DENSITY`), sesuaikan nama kunci jika muncul warning schema config. |
| Blok `pdk::*` | `sky130*`, `gf180mcu*`, `ihp-sg13g2*` | Override otomatis berdasarkan `--pdk` yang dipilih saat CLI dijalankan. |

---

## 2. Perintah Eksekusi LibreLane

Pastikan environment LibreLane + Nix / container / `ciel` PDK sudah aktif, lalu jalankan dari root repositori:

```bash
# Contoh menggunakan sky130A (ganti --pdk sesuai PDK lokal: gf180mcuD / ihp-sg13g2)
librelane --pdk sky130A librelane/config.json

# Jika ingin menentukan tag run agar mudah dilacak di laporan:
librelane --pdk sky130A --run-tag run_v1_sky130 librelane/config.json

# Opsi membuka hasil layout interaktif setelah selesai (jika GUI tersedia):
librelane --pdk sky130A --last-run --flow OpenInKLayout librelane/config.json
```

> **Catatan versi PDK & CLI:**
> - Jika menggunakan `ihp-sg13g2` atau `gf180mcuD`, pastikan variabel lingkungan `PDK_ROOT` mengarah ke direktori PDK yang valid (mis. dikelola oleh `ciel` / `volare`).
> - Bila memakai OpenLane 2 versi lama sebelum rebranding LibreLane, perintah CLI-nya adalah `openlane --pdk sky130A librelane/config.json`.

---

## 3. Checklist Pembacaan Log & Laporan Penting

Setelah run selesai, seluruh artefak berada di `librelane/runs/<RUN_TAG>/`. Catat metrik berikut untuk dimasukkan ke laporan Bab V/VI:

### A. Yosys (Sintesis Logika) — `06-yosys-synthesis/`
- [ ] **Zero Latch Inference:** Pastikan tidak ada pesan `Warning: Latch inferred` atau sel `$dlatch` pada laporan statistik (`reports/stat.rpt`).
- [ ] **FSM Extraction & Encoding:** Periksa apakah state register `state_reg` ter-sintesis menjadi flip-flop (`$_DFF_*` / `sky130_fd_sc_hd__df*`) secara utuh tanpa optimasi tak terduga.
- [ ] **Cell Count & Chip Area:** Catat total *standard cells*, jumlah flip-flop, dan estimasi *combinational/sequential area*.
- [ ] **Error/Warning Check:** Pastikan `SYNTH_CHECKS` bersih (tidak ada *undriven net* atau *multi-driven net*).

### B. OpenROAD (Floorplan, Placement, CTS, Routing) — `*-openroad-*/`
- [ ] **Die & Core Area:** Catat ukuran die (`DIEAREA`) dan core (`COREAREA`) dalam $\mu\text{m}^2$, serta *core utilization* aktual setelah placement.
- [ ] **Clock Tree Synthesis (CTS):** Periksa *clock skew* (target sekecil mungkin, mis. $< 0.1\text{ ns}$), *max latency*, dan jumlah clock buffer yang disisipkan.
- [ ] **Detailed Routing (TritonRoute):** Pastikan **0 routing violations / 0 DRC shorts/opens** pada akhir tahap *detailed routing* dan *antenna check* bersih (atau diatasi via antenna diode).
- [ ] **Power / IR Drop (jika dijalankan):** Catat estimasi total power (leakage, internal, switching) pada corner nominal.

### C. OpenSTA (Static Timing Analysis) — `*-openroad-stapostpnr/`
- [ ] **Worst Negative Slack (WNS) & Total Negative Slack (TNS):** Pastikan `WNS >= 0.00 ns` dan `TNS == 0.00 ns` pada semua corner (typical, slow/ss, fast/ff) untuk setup dan hold!
- [ ] **Setup Slack & Hold Slack:** Catat nilai *worst setup slack* dan *worst hold slack* dari `nom_*` maupun *multi-corner* (`min`/`max`).
- [ ] **Critical Path:** Identifikasi path terpanjang (biasanya dari `acc_reg` melalui logika komparasi/penjumlahan atau `relu_reg` ke `class_reg`) dan hitung $f_{\max} = \frac{1}{T_{\text{clk}} - \text{WNS}_{\text{setup}}}$.
- [ ] **Max Slew / Max Capacitance:** Pastikan 0 pelanggaran *transition time* (`max_slew`) dan *capacitance* (`max_cap`).

### D. Signoff DRC & LVS + Visualisasi KLayout — `*-magic-drc/`, `*-netgen-lvs/`, `final/`
- [ ] **DRC (Design Rule Check - Magic / KLayout):** Target wajib **0 DRC errors**. Periksa `reports/drc.rpt` (atau `magic.drc`).
- [ ] **LVS (Layout vs Schematic - Netgen):** Target wajib **0 LVS errors / Circuits match uniquely** antara netlist hasil ekstraksi layout (`*.spice`) dan netlist Verilog pasca-PnR (`final/nl/*.nl.v`).
- [ ] **Inspeksi Visual di KLayout:**
  1. Buka GDSII final: `klayout librelane/runs/<RUN_TAG>/final/gds/int8_classifier_core.gds` (beserta file `.lyp` layer properties dari PDK).
  2. Verifikasi visual: *power ring/rails* (`met1`/`met4`/`met5`), distribusi *standard cells*, penempatan *tap/decap cells*, kerapatan *metal routing*, serta pin I/O di sekeliling batas core.
  3. Ambil screenshot layout keseluruhan dan zoom-in bagian *standard cell* / *clock tree* untuk dilampirkan di Bab VI laporan.
