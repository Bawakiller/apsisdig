# Perancangan Portable Core INT8 Classifier Berbasis FSM

Proyek tugas besar mata kuliah **Aplikasi Sistem Digital (ACK3DAB3)** untuk tim beranggotakan 3 orang. Proyek ini mengimplementasikan *portable core* klasifikasi matriks $3 \times 3$ bertipe **signed INT8** berbasis **Finite State Machine (FSM)** yang memisahkan *control path* dan *datapath* secara tegas, lengkap dengan lingkungan verifikasi *self-checking*, *wrapper* FPGA terpisah, serta konfigurasi *hardening* RTL-to-GDSII menggunakan **LibreLane**.

---

## 1. Ringkasan Arsitektur

`int8_classifier_core` menerima 9 elemen input serial `data_in` (`signed [7:0]`) saat `valid_in` & `ready_in` aktif, mengakumulasikannya ke register akumulator 16-bit signed (mencegah *overflow* pada rentang ekstrem $[-1152, +1143]$), menerapkan fungsi aktivasi **ReLU**, lalu mengklasifikasikan hasil menjadi 3 kelas:

| Kelas (`class_out`) | Kondisi Nilai Pasca-ReLU (`relu_reg`) | Keterangan |
| :---: | :--- | :--- |
| `2'd0` | `0 <= relu_reg < 100` | Termasuk seluruh hasil akumulasi negatif yang di-clamp ke `0` oleh ReLU. |
| `2'd1` | `100 <= relu_reg < 500` | Kelas menengah. |
| `2'd2` | `relu_reg >= 500` | Kelas tinggi (maksimum `1143`). |
| `2'd3` | *(Reserved)* | Tidak digunakan pada klasifikasi 3 kelas. |

**FSM 5-State pada Control Path:**
`IDLE` $\rightarrow$ `LOAD_ACC` (9 elemen) $\rightarrow$ `RELU` $\rightarrow$ `CLASSIFY` $\rightarrow$ `DONE` (dapat langsung restart ke `LOAD_ACC` saat `start = 1`).

Core bersifat **portable & vendor-independent**: tidak memuat primitif FPGA, PLL, pin fisik, SRAM macro, maupun bobot konstanta neural network yang rumit.

---

## 2. Struktur Repositori

```text
apsisdig/
├── README.md                               # Ringkasan proyek & panduan cepat
├── src/
│   └── int8_classifier_core.sv             # Portable core utama (FSM + Datapath)
├── tb/
│   ├── golden_model.py                     # Model referensi Python & generator test vector
│   ├── test_vectors.hex                    # Test vector hasil generate golden_model.py
│   ├── test_vectors_summary.txt            # Ringkasan vektor uji yang mudah dibaca
│   └── tb_int8_classifier_core.sv          # Self-checking testbench + dump waves.vcd
├── fpga/
│   ├── int8_classifier_fpga_wrapper.sv     # Top-level FPGA wrapper (PLL/sync/debounce/LED/7-seg)
│   └── constraints_template.sdc            # Template timing & pin constraint FPGA
├── librelane/
│   ├── config.json                         # Konfigurasi dasar LibreLane (sky130/gf180mcu/ihp-sg13g2)
│   └── run_notes.md                        # Panduan run LibreLane, DRC/LVS, KLayout, log checklist
└── docs/
    ├── spec_dan_arsitektur.md              # Spesifikasi teknis, port, diagram FSM, pembagian kerja 3 orang
    └── kerangka_laporan_bab1_7.md          # Kerangka laporan Bab I–VII, daftar tabel/gambar, AI-use statement
```

Tautan langsung:
- Core RTL: [int8_classifier_core.sv](file:///g:/COLLEGE/gravity/apsisdig/src/int8_classifier_core.sv)
- Golden Model: [golden_model.py](file:///g:/COLLEGE/gravity/apsisdig/tb/golden_model.py)
- Testbench: [tb_int8_classifier_core.sv](file:///g:/COLLEGE/gravity/apsisdig/tb/tb_int8_classifier_core.sv)
- FPGA Wrapper: [int8_classifier_fpga_wrapper.sv](file:///g:/COLLEGE/gravity/apsisdig/fpga/int8_classifier_fpga_wrapper.sv)
- FPGA Constraints: [constraints_template.sdc](file:///g:/COLLEGE/gravity/apsisdig/fpga/constraints_template.sdc)
- LibreLane Config: [config.json](file:///g:/COLLEGE/gravity/apsisdig/librelane/config.json)
- LibreLane Notes: [run_notes.md](file:///g:/COLLEGE/gravity/apsisdig/librelane/run_notes.md)
- Spesifikasi & Arsitektur: [spec_dan_arsitektur.md](file:///g:/COLLEGE/gravity/apsisdig/docs/spec_dan_arsitektur.md)
- Kerangka Laporan: [kerangka_laporan_bab1_7.md](file:///g:/COLLEGE/gravity/apsisdig/docs/kerangka_laporan_bab1_7.md)

---

## 3. Alur Verifikasi (Golden Model + Simulasi + Waveform)

1. **Generate Test Vector dari Golden Model Python:**
   ```bash
   python tb/golden_model.py
   ```
2. **Linting RTL (Verilator):**
   ```bash
   verilator --lint-only -Wall --top-module int8_classifier_core src/int8_classifier_core.sv
   verilator --lint-only -Wall --top-module int8_classifier_fpga_wrapper src/int8_classifier_core.sv fpga/int8_classifier_fpga_wrapper.sv
   ```
3. **Simulasi Self-Checking (Icarus Verilog + GTKWave):**
   ```bash
   iverilog -g2012 -Wall -o sim_core.vvp src/int8_classifier_core.sv tb/tb_int8_classifier_core.sv
   vvp sim_core.vvp
   gtkwave waves.vcd
   ```
   *Alternatif dengan Verilator:*
   ```bash
   verilator --binary -j 0 -Wall --trace --top-module tb_int8_classifier_core src/int8_classifier_core.sv tb/tb_int8_classifier_core.sv
   ./obj_dir/Vtb_int8_classifier_core
   gtkwave waves.vcd
   ```

---

## 4. Alur FPGA Prototyping

1. Gunakan `fpga/int8_classifier_fpga_wrapper.sv` sebagai top-level bersama `src/int8_classifier_core.sv` (jangan ubah isi `int8_classifier_core.sv`).
2. Sesuaikan `CLK_FREQ_HZ`, `DEBOUNCE_CYCLES`, polaritas 7-segment, serta placeholder PLL/MMCM di dalam `int8_classifier_fpga_wrapper.sv`.
3. Lengkapi pin mapping & periode clock di `fpga/constraints_template.sdc` (atau konversi blok contoh `.xdc` / `.qsf` sesuai vendor FPGA yang dipakai).

---

## 5. Alur ASIC Hardening (LibreLane)

1. Pastikan lingkungan **LibreLane** dan open PDK (`sky130A`, `gf180mcuD`, atau `ihp-sg13g2`) sudah aktif.
2. Jalankan hardening hanya pada core portable:
   ```bash
   librelane --pdk sky130A librelane/config.json
   ```
3. Periksa seluruh log **Yosys**, **OpenROAD**, **OpenSTA**, serta pastikan **0 DRC & 0 LVS** lalu inspeksi layout `.gds` di **KLayout** mengikuti checklist di [run_notes.md](file:///g:/COLLEGE/gravity/apsisdig/librelane/run_notes.md).
