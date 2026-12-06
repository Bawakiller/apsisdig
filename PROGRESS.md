# PROGRESS.md — Tugas Besar Aplikasi Sistem Digital (`ACK3DAB3`)

**Proyek:** Perancangan Portable Core INT8 Classifier Berbasis FSM  
**Repositori:** https://github.com/Bawakiller/apsisdig.git  
**Terakhir Diperbarui:** 2026-12-06  

---

## 1. Status Progress Terhadap Rubrik (Slide 8 & 10–12)

| Komponen Rubrik (Bobot) | Status | Ringkasan Bukti / Hasil Saat Ini |
| :--- | :---: | :--- |
| **1. Specification & RTL Design (20%)** | **Selesai** | `src/int8_classifier_core.sv` portable (5-state FSM `enum`, pemisahan Control Path & Datapath, bebas *latch*, bebas PLL/pin/SRAM/primitif vendor). Verilator `-Wall` = **0 error / 0 warning**. |
| **2. Functional Verification (15%)** | **Selesai** | `golden_model.py` (40 vektor) + `tb_int8_classifier_core.sv` diuji dengan Icarus Verilog: **271/271 checks PASS**, **0 FAIL**, cakupan **5/5 state & 6/6 transisi FSM**, `waves.vcd` terbentuk (**75.860 bytes**) & **GTKWave sudah dibuka**. |
| **3. FPGA Testing / Non-Board (15%)** | **Siap (Non-Board)** | `fpga/int8_classifier_fpga_wrapper.sv` terpisah dari core (Verilator `-Wall` = **0 error / 0 warning**, Icarus compile = **0 error**). Estimasi resource FPGA (`yosys synth_xilinx`) sudah diperoleh. |
| **4. LibreLane Run & Log Analysis (25%)** | **Siap Dijalankan di Colab** | `librelane/config.json` & notebook `librelane/LibreLane_Colab_INT8_Classifier.ipynb` sudah di-push ke GitHub dan siap dijalankan di Google Colab (`sky130A`) lengkap dengan ekstraktor metrik Yosys, OpenSTA, OpenROAD, DRC/LVS, dan ZIP hasil GDS. |
| **5. FPGA vs ASIC Comparison (10%)** | **Menunggu Hasil Colab** | Data sisi FPGA (LUT/FF/CARRY4 dari Yosys) sudah ada; tinggal dipasangkan dengan hasil OpenSTA/OpenROAD dari notebook Colab. |
| **6. Documentation & Presentation (15%)** | **Kerangka Siap** | `docs/spec_dan_arsitektur.md` dan `docs/kerangka_laporan_bab1_7.md` sudah disinkronkan dengan aturan Bab I–VII & format Slide 23–25 (TNR 12pt, 1.5 spasi, margin 4-3-3-3 cm, min. 30 halaman). |

---

## 2. Hasil & Angka Terukur (Sudah Diverifikasi Lokal)

### A. Golden Model & Self-Checking Testbench
- **Generator (`python tb/golden_model.py`):**
  - Menghasilkan **40 test vector** (`tb/test_vectors.hex`): **Class 0 = 14**, **Class 1 = 15**, **Class 2 = 11** (termasuk batas tepat `99/100/101`, `499/500/501`, `0`, `-1152`, dan `+1143`).
- **Linting Verilator (`verilator_bin.exe --lint-only -Wall`):**
  - `src/int8_classifier_core.sv` $\rightarrow$ **exit 0** (0 warning, 0 error).
  - `fpga/int8_classifier_fpga_wrapper.sv` $\rightarrow$ **exit 0** (0 warning, 0 error).
  - `tb/tb_int8_classifier_core.sv` $\rightarrow$ **exit 0** (0 warning, 0 error).
- **Simulasi Icarus Verilog (`iverilog -g2012 -Wall` + `vvp sim_core.vvp`):**
  - `Vectors=40 | Checks Passed=271 | Failed=0`
  - `OVERALL RESULT: PASS`
  - `[COV] States : IDLE=1 LOAD_ACC=1 RELU=1 CLASSIFY=1 DONE=1`
  - `[COV] Trans  : IDLE->LOAD=1 LOAD->RELU=1 RELU->CLS=1 CLS->DONE=1 DONE->LOAD=1 LOAD->IDLE(rst)=1`
  - Waveform `waves.vcd` (**75.860 bytes**, durasi total **5956 ns**) berhasil dibuka di **GTKWave** (`%LOCALAPPDATA%\Programs\oss-cad-suite\bin\gtkwave.exe waves.vcd`).

### B. Panduan Cepat Sinyal & Rentang Waktu Screenshot GTKWave
Tambahkan sinyal dari `tb_int8_classifier_core` dan `dut` (*signed decimal* untuk `data_in`, `acc_reg`, `relu_reg`):
- **Sinyal Kontrol & Output:** `clk`, `rst_n`, `start`, `valid_in`, `ready_in`, `busy`, `done`, `class_out[1:0]`
- **Sinyal Internal DUT (`dut`):** `state_reg[2:0]`, `elem_cnt_reg[3:0]`, `acc_reg[15:0]`, `relu_reg[15:0]`
- **Rentang Waktu Penting (`waves.vcd`):**
  1. `0 – 230 ns` (`golden_vec_00`): Reset + `valid_in` liar di `IDLE` diabaikan, lalu siklus normal 12 clock (`IDLE -> LOAD_ACC -> RELU -> CLASSIFY -> DONE`).
  2. `225 – 385 ns` (`golden_vec_01`): Restart langsung `DONE -> LOAD_ACC`, *bubble* `valid_in = 0`, dan akumulasi minimum `-1152` di-clamp ReLU ke `0` (`class_out = 0`).
  3. `385 – 505 ns` (`golden_vec_02`): Akumulasi maksimum `+1143` $\rightarrow$ `class_out = 2`.
  4. `5680 – 5956 ns`: *Spurious* `start` saat `LOAD_ACC`, reset asinkron di tengah `LOAD_ACC` (`5780 ns: LOAD_ACC -> IDLE`), dan pemulihan transaksi bersih.

### C. Sintesis Awal & Estimasi Resource (Yosys 0.71+211)
- **Sintesis Generik (`synth -top int8_classifier_core`):**
  - Total: **231 cells** (40 Flip-Flops: `35 $_DFFE_PN0P_`, `1 $_DFFE_PN1P_`, `4 $_DFF_PN0_`; 191 gerbang kombinasional), **0 latches**.
- **Estimasi Resource FPGA Xilinx (`synth_xilinx`, non-board):**
  - **Core saja (`int8_classifier_core`):** `43` Flip-Flops (`42 FDCE + 1 FDPE`), `68` LUTs (`21 LUT2, 4 LUT3, 3 LUT4, 38 LUT5, 2 LUT6`), `7 CARRY4` (~`54` LCs), `0` BRAM, `0` DSP.
  - **Wrapper + Core (`int8_classifier_fpga_wrapper`):** `107` Flip-Flops (`106 FDCE + 1 FDPE`), `127` LUTs (`55 LUT2, 7 LUT3, 7 LUT4, 52 LUT5, 6 LUT6`), `17 CARRY4`, `1 BUFG`, `12 IBUF`, `17 OBUF`.

### D. Sinkronisasi Git & GitHub
- Remote `origin` terarah ke `https://github.com/Bawakiller/apsisdig.git`.
- File sementara (`sim_core.vvp`) telah dibersihkan, `waves.vcd` tetap tersimpan lokal (di-ignore `.gitignore`), dan seluruh pembaruan repo (`docs/kerangka_laporan_bab1_7.md`, `fpga/int8_classifier_fpga_wrapper.sv`, `tb/tb_int8_classifier_core.sv`, `librelane/LibreLane_Colab_INT8_Classifier.ipynb`, dan `PROGRESS.md`) di-commit & di-push ke branch `main`.

---

## 3. Langkah Berikutnya (Google Colab LibreLane -> Laporan Bab VI)

1. **Ambil Screenshot GTKWave:** Gunakan jendela GTKWave yang sudah terbuka untuk mengambil 2 screenshot (transaksi normal + kasus tepi), simpan gambarnya (mis. ke `docs/img/`).
2. **Jalankan LibreLane di Google Colab:**
   - Buka Google Colab (Runtime CPU Linux standar) dan buka/upload `librelane/LibreLane_Colab_INT8_Classifier.ipynb` (atau clone dari `https://github.com/Bawakiller/apsisdig.git`).
   - Jalankan Langkah 1 s.d. 6 hingga selesai.
   - Ambil screenshot output **Langkah 5** (tabel metrik & Yosys/DRC/LVS) serta **Langkah 6** (`layout_preview.png` atau buka `.gds` dari `apsisdig_librelane_results.zip` di KLayout).
3. **Penyelarasan ke Laporan Bab VI:**
   - Kirimkan output teks Langkah 5 + screenshot/file hasil Colab, lalu seluruh angka (**cell count, FF, die/core area, utilization, Setup/Hold WNS & TNS, $F_{\max}$, power, wirelength, DRC/LVS**) akan diisikan ke **Tabel 6.2** dan **Tabel 6.3 (FPGA vs ASIC)** pada laporan Bab VI.
