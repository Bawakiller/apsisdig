# PROGRESS.md — Tugas Besar Aplikasi Sistem Digital (`ACK3DAB3`)

**Proyek:** Perancangan Portable Core INT8 Classifier Berbasis FSM  
**Repositori:** https://github.com/Bawakiller/apsisdig.git  
**Terakhir Diperbarui:** 2026-12-06  

---

## 1. Status Progress Terhadap Rubrik (Slide 8 & 10–12)

| Komponen Rubrik (Bobot) | Status | Ringkasan Bukti / Hasil Saat Ini |
| :--- | :---: | :--- |
| **1. Specification & RTL Design (20%)** | **Selesai** | `src/int8_classifier_core.sv` portable (5-state FSM `enum`, pemisahan Control Path & Datapath, bebas *latch*, bebas PLL/pin/SRAM/primitif vendor). Verilator `-Wall` = **0 error / 0 warning**. |
| **2. Functional Verification (15%)** | **Simulasi Lulus; Tinggal Screenshot** | `golden_model.py` (40 vektor) + `tb_int8_classifier_core.sv` diuji dengan Icarus Verilog: **271/271 checks PASS**, **0 FAIL**, cakupan **5/5 state & 6/6 transisi FSM**, `waves.vcd` tersedia (**75.860 bytes**). Tinggal buka GTKWave langsung dari terminal Anda untuk ambil screenshot. |
| **3. FPGA Testing / Non-Board (15%)** | **Siap (Non-Board)** | `fpga/int8_classifier_fpga_wrapper.sv` terpisah dari core (Verilator `-Wall` = **0 error / 0 warning**, Icarus compile = **0 error**). Estimasi resource FPGA (`yosys synth_xilinx`) sudah diperoleh. *(Opsional: tambahkan testbench singkat wrapper / atau catatan non-board + estimasi $F_{\max}$).* |
| **4. LibreLane Run & Log Analysis (25%)** | **Selesai (`sky130A` Clean Signoff!)** | Hasil run Colab tersimpan di `LibreLane results/librelane/runs/colab_sky130/`: **0 Magic DRC**, **0 KLayout DRC**, **0 Netgen LVS** (*Circuits match uniquely*), **0 Antenna**, Setup/Hold **MET** di 9 corner, gambar layout GDS tersedia (`final/render/int8_classifier_core.png` & `layout_preview.png`). |
| **5. FPGA vs ASIC Comparison (10%)** | **Data Lengkap; Tinggal Susun Tabel & Analisis** | Angka FPGA (`43 FF`, `68 LUT`, `7 CARRY4`) dan ASIC (`sky130A`: `411 stdcells`, `9278.7 um^2`, `134.73 MHz`, `0.454–0.531 mW`) sudah lengkap. |
| **6. Documentation & Presentation (15%)** | **Tinggal Penulisan Laporan & Slide** | Kerangka Bab I–VII & daftar gambar/tabel wajib tersedia di `docs/kerangka_laporan_bab1_7.md`. |

---

## 2. Rekap Hasil Terukur — Simulasi & Lint (Lokal)

- **Golden Model (`python tb/golden_model.py`):** 40 vektor (`Class 0=14`, `Class 1=15`, `Class 2=11`), mencakup batas `99/100/101`, `499/500/501`, `0`, `-1152`, `+1143`.
- **Verilator Lint (`--lint-only -Wall`):** Core = **exit 0**, FPGA Wrapper = **exit 0**, Testbench = **exit 0**.
- **Simulasi Icarus Verilog (`vvp`):** `Vectors=40 | Checks Passed=271 | Failed=0 | OVERALL RESULT: PASS`, seluruh 5 state & 6 transisi FSM tercakup, output `waves.vcd` (**75.860 bytes**, **5956 ns**).
- **Estimasi Resource FPGA (`yosys synth_xilinx`):**
  - Core saja: **43 FF** (`42 FDCE + 1 FDPE`), **68 LUT**, **7 CARRY4** (~`54` LCs), `0 BRAM`, `0 DSP`.
  - Wrapper + Core: **107 FF**, **127 LUT**, **17 CARRY4**, `1 BUFG`, `12 IBUF`, `17 OBUF`.

---

## 3. Rekap Hasil Terukur — LibreLane ASIC (`sky130A`, Colab)

Sumber: `LibreLane results/librelane/runs/colab_sky130/`

| Kategori | Metrik | Nilai Terukur |
| :--- | :--- | :--- |
| **Yosys Synthesis** | Cells hasil sintesis awal | **246 cells** (`2885.27 um^2`): **40 FF** (`39 dfrtp_2 + 1 dfstp_2`, `36.43%` area), `15` inverter, `191` multi-input comb, **0 latch** |
| **OpenROAD PnR** | Total Standard Cells pasca-PnR | **411 cells** (`3816.16 um^2`, bertambah oleh `16` clock buffer CTS + `56` timing repair buffer termasuk `17` hold buffer) |
| **OpenROAD PnR** | Total Instance Fisik (+Tap/Fill) | **1163 instances** (`+93 tap_cell`, `+752 fill_cell`) |
| **OpenROAD PnR** | Die Area / BBox | **9278.70 um^2** (`91.115 x 101.835 um`) |
| **OpenROAD PnR** | Core Area & Utilization | **6313.56 um^2** — Utilisasi **60.44%** (`0.604439` di `metrics.json`) |
| **Routing** | Total Wirelength & Vias | **7044 um** (`2236` single-cut vias), `0` routing DRC errors |
| **OpenSTA (Worst)** | Target Clock Period | **10.0 ns** (`100 MHz`) |
| **OpenSTA (Worst)** | Setup Worst Slack (`max_ss_100C_1v60`) | **+2.5780 ns** (`TNS = 0.0`, 0 setup violation; reg-to-reg worst = `+4.7857 ns`) |
| **OpenSTA (Worst)** | Estimasi $F_{\max}$ (I/O-constrained) | **134.73 MHz** (typical `nom_tt_025C_1v80`: setup slack `+5.1959 ns` $\rightarrow$ ~`208.2 MHz`) |
| **OpenSTA (Worst)** | Hold Worst Slack (`min_ff_n40C_1v95`) | **+0.1063 ns** (`TNS = 0.0`, 0 hold violation) |
| **OpenSTA** | Max Cap / Max Slew | `0` cap violations; `32` slew warnings hanya di slow corner `ss_100C_1v60` (`0` di `tt` & `ff`) |
| **OpenSTA Critical Path** | Startpoint $\rightarrow$ Endpoint | `data_in[7]` (bit tanda INT8) $\rightarrow$ `_442_` (`acc_reg` MSB, `dfrtp_2`) melalui `clkdlybuf4s25_1` + adder carry (`or2_2 -> a311oi_1 -> a21oi_2 -> o21bai_2 -> a31o_2 -> a2bb2o_2`) |
| **Power (`nom_tt_025C_1v80`)** | Total Power (Internal / Switching / Leakage) | **0.4537 mW** (Clock **57.9%**, Sequential **35.8%**, Combinational **6.3%**; worst corner di `SUMMARY_REPORT.txt`: **0.5308 mW**) |
| **Signoff** | Magic DRC / KLayout DRC / Netgen LVS / Antenna | **0 Magic DRC**, **0 KLayout DRC**, **0 LVS** (`322` devices, `332` nets *match uniquely*), **0 Antenna** |
| **GDS Output** | File GDSII & Preview | `final/gds/int8_classifier_core.gds` (`~0.94 MB`), `final/render/int8_classifier_core.png`, `layout_preview.png` |

---

## 4. Apa Lagi yang Perlu Dikerjakan? (Checklist Menuju Final)

1. **Ambil Screenshot GTKWave (Wajib untuk Bab VI):**
   - Karena GTKWave GUI tidak bisa tampil saat dijalankan dari proses background agent, jalankan langsung dari **terminal PowerShell/VS Code Anda sendiri** di root repo:
     ```powershell
     $env:PATH = "$env:LOCALAPPDATA\Programs\oss-cad-suite\bin;$env:LOCALAPPDATA\Programs\oss-cad-suite\lib;$env:PATH"
     gtkwave waves.vcd
     ```
   - Ambil 2 screenshot: `0–235 ns` (transaksi normal) dan `225–385 ns` / `5680–5956 ns` (kasus tepi: `valid_in` bubble, ReLU negatif, mid-reset, restart dari `DONE`).
2. **Rapikan / Push Hasil LibreLane ke GitHub (jika ingin tersimpan di repo):**
   - `LibreLane results` (total ~14,84 MB, file terbesar `2,2 MB`) bisa di-commit & push ke GitHub (atau pindahkan file final/log penting ke `librelane/results_colab_sky130/` agar sesuai struktur Slide 22).
3. **Opsional Tambahan Nilai (Jika Ada Waktu — Slide 18 & 10):**
   - *Simulasi Wrapper FPGA (`tb_fpga_wrapper.sv`):* Karena non-board, membuat 1 testbench mini khusus `int8_classifier_fpga_wrapper` (dengan `DEBOUNCE_CYCLES=4`) membuktikan jalur tombol+debouncer+7-segment juga teruji bersama core.
   - *Bonus Cross-PDK (`gf180mcuD`):* Di Colab tinggal ganti `PDK_NAME = "gf180mcuD"` pada Langkah 4 jika ingin nilai ekstra *Cross-PDK Comparison* (Slide 18).
4. **Tulis Laporan Akhir Bab I–VII & Slide Presentasi (W14–16):**
   - Ikuti format Slide 23–25 di `docs/kerangka_laporan_bab1_7.md` (Times New Roman 12pt, 1.5 spasi, margin 4-3-3-3 cm, *Courier New* 10pt untuk kode HDL, min. 30 halaman tidak termasuk lampiran, plus *AI-Use Statement*).
   - Masukkan gambar `final/render/int8_classifier_core.png` (atau screenshot KLayout dari `int8_classifier_core.gds`) + tabel analisis Yosys/OpenSTA/OpenROAD + tabel perbandingan **FPGA vs ASIC** ke Bab VI.
   - Latihan presentasi per anggota tim (RTL Designer, Verification Engineer, Physical Designer) sesuai Slide 8 & 11.
