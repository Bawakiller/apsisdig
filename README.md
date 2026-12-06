# Perancangan Portable Core INT8 Classifier Berbasis FSM

Proyek tugas besar mata kuliah **Aplikasi Sistem Digital (ACK3DAB3)** untuk tim beranggotakan 3 orang. Proyek ini mengimplementasikan _portable core_ klasifikasi matriks $3 \times 3$ bertipe **signed INT8** berbasis **Finite State Machine (FSM)** yang memisahkan _control path_ dan _datapath_ secara tegas, lengkap dengan lingkungan verifikasi _self-checking_, _wrapper_ FPGA terpisah, serta konfigurasi _hardening_ RTL-to-GDSII menggunakan **LibreLane**.

---

## 1. Ringkasan Arsitektur

`int8_classifier_core` menerima 9 elemen input serial `data_in` (`signed [7:0]`) saat `valid_in` & `ready_in` aktif, mengakumulasikannya ke register akumulator 16-bit signed (mencegah _overflow_ pada rentang ekstrem $[-1152, +1143]$), menerapkan fungsi aktivasi **ReLU**, lalu mengklasifikasikan hasil menjadi 3 kelas:

| Kelas (`class_out`) | Kondisi Nilai Pasca-ReLU (`relu_reg`) | Keterangan                                                               |
| :-----------------: | :------------------------------------ | :----------------------------------------------------------------------- |
|       `2'd0`        | `0 <= relu_reg < 100`                 | Termasuk seluruh hasil akumulasi negatif yang di-clamp ke `0` oleh ReLU. |
|       `2'd1`        | `100 <= relu_reg < 500`               | Kelas menengah.                                                          |
|       `2'd2`        | `relu_reg >= 500`                     | Kelas tinggi (maksimum `1143`).                                          |
|       `2'd3`        | _(Reserved)_                          | Tidak digunakan pada klasifikasi 3 kelas.                                |

**FSM 5-State pada Control Path:**
`IDLE` $\rightarrow$ `LOAD_ACC` (9 elemen) $\rightarrow$ `RELU` $\rightarrow$ `CLASSIFY` $\rightarrow$ `DONE` (dapat langsung restart ke `LOAD_ACC` saat `start = 1`).

Core bersifat **portable & vendor-independent**: tidak memuat primitif FPGA, PLL, pin fisik, SRAM macro, maupun bobot konstanta neural network yang rumit.

---

## 2. Startup Cepat di Laptop Baru (Windows)

Untuk anggota tim yang baru meng-_clone_ repositori di laptop Windows lain agar langsung bisa menyiapkan _environment_ (`OSS CAD Suite`), membangkitkan _test vector_, dan menjalankan simulasi otomatis:

1. Buka folder repositori di terminal **PowerShell** (atau terminal VS Code).
2. Jalankan skrip startup:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\setup_env.ps1
   ```

---

## 3. Struktur Repositori

```text
apsisdig/
├── README.md                               # Ringkasan proyek & panduan cepat
├── setup_env.ps1                           # Skrip startup otomatis (Windows PowerShell)
├── PROGRESS.md                             # Catatan progres & hasil verifikasi / hardening
├── src/
│   └── int8_classifier_core.sv             # Portable core utama (FSM + Datapath)
├── tb/
│   ├── golden_model.py                     # Model referensi Python & generator test vector
│   ├── test_vectors.hex                    # Test vector hasil generate golden_model.py
│   ├── test_vectors_summary.txt            # Ringkasan vektor uji yang mudah dibaca
│   ├── tb_int8_classifier_core.sv          # Self-checking testbench + dump waves.vcd
│   └── tb_fpga_wrapper.sv                  # Testbench verifikasi wrapper FPGA
├── fpga/
│   ├── int8_classifier_fpga_wrapper.sv     # Top-level FPGA wrapper (PLL/sync/debounce/LED/7-seg)
│   └── constraints_template.sdc            # Template timing & pin constraint FPGA
├── librelane/
│   ├── config.json                         # Konfigurasi dasar LibreLane (sky130/gf180mcu/ihp-sg13g2)
│   ├── run_notes.md                        # Panduan run LibreLane, DRC/LVS, KLayout, log checklist
│   └── LibreLane_Colab_INT8_Classifier.ipynb # Notebook eksekusi LibreLane di Google Colab
└── docs/
    ├── spec_dan_arsitektur.md              # Spesifikasi teknis, port, diagram FSM, pembagian kerja 3 orang
    └── kerangka_laporan_bab1_7.md          # Kerangka laporan Bab I–VII, daftar tabel/gambar, AI-use statement
```

Tautan langsung:

- Core RTL: [int8_classifier_core.sv](src/int8_classifier_core.sv)
- Golden Model: [golden_model.py](tb/golden_model.py)
- Testbench Core: [tb_int8_classifier_core.sv](tb/tb_int8_classifier_core.sv)
- Testbench FPGA Wrapper: [tb_fpga_wrapper.sv](tb/tb_fpga_wrapper.sv)
- FPGA Wrapper: [int8_classifier_fpga_wrapper.sv](fpga/int8_classifier_fpga_wrapper.sv)
- FPGA Constraints: [constraints_template.sdc](fpga/constraints_template.sdc)
- LibreLane Config: [config.json](librelane/config.json)
- LibreLane Notes: [run_notes.md](librelane/run_notes.md)
- Colab Notebook: [LibreLane_Colab_INT8_Classifier.ipynb](librelane/LibreLane_Colab_INT8_Classifier.ipynb)
- Spesifikasi & Arsitektur: [spec_dan_arsitektur.md](docs/spec_dan_arsitektur.md)
- Kerangka Laporan: [kerangka_laporan_bab1_7.md](docs/kerangka_laporan_bab1_7.md)

---

## 4. Alur Verifikasi Manual (Windows PowerShell)

1. **Generate Test Vector dari Golden Model Python:**
   ```powershell
   python tb/golden_model.py
   ```
2. **Linting RTL (Verilator):**
   ```powershell
   verilator --lint-only -Wall --top-module int8_classifier_core src/int8_classifier_core.sv
   verilator --lint-only -Wall --top-module int8_classifier_fpga_wrapper src/int8_classifier_core.sv fpga/int8_classifier_fpga_wrapper.sv
   ```
3. **Simulasi Self-Checking Core & Wrapper (Icarus Verilog):**

   ```powershell
   iverilog -g2012 -Wall -o sim_core.vvp src/int8_classifier_core.sv tb/tb_int8_classifier_core.sv
   vvp sim_core.vvp

   iverilog -g2012 -Wall -o sim_wrapper.vvp src/int8_classifier_core.sv fpga/int8_classifier_fpga_wrapper.sv tb/tb_fpga_wrapper.sv
   vvp sim_wrapper.vvp
   ```

4. **Melihat Waveform (Opsional via GTKWave):**
   ```powershell
   gtkwave waves.vcd
   ```

---

## 5. Alur FPGA Prototyping

1. Gunakan `fpga/int8_classifier_fpga_wrapper.sv` sebagai top-level bersama `src/int8_classifier_core.sv` (jangan ubah isi `src/int8_classifier_core.sv`).
2. Sesuaikan `CLK_FREQ_HZ`, `DEBOUNCE_CYCLES`, polaritas 7-segment, serta placeholder PLL/MMCM di dalam `int8_classifier_fpga_wrapper.sv`.
3. Lengkapi pin mapping & periode clock di `fpga/constraints_template.sdc` (atau konversi blok contoh `.xdc` / `.qsf` sesuai vendor FPGA yang dipakai).

---

## 6. Alur ASIC Hardening (LibreLane via Google Colab)

Karena _toolchain_ LibreLane dan PDK `sky130A` berjalan di lingkungan Linux, eksekusi RTL-to-GDSII dilakukan lewat **Google Colab**:

1. Buka [Google Colab](https://colab.research.google.com) lalu pilih **File → Open notebook → GitHub** dan buka `librelane/LibreLane_Colab_INT8_Classifier.ipynb`.
2. Jalankan sel secara berurutan untuk menjalankan _hardening_ pada `src/int8_classifier_core.sv` dengan konfigurasi `librelane/config.json`.
3. Periksa seluruh log **Yosys**, **OpenROAD**, **OpenSTA**, serta pastikan **0 DRC & 0 LVS** mengikuti checklist di [run_notes.md](librelane/run_notes.md).
