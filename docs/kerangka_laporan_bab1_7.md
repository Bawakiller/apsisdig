# Kerangka Laporan Tugas Besar (Bab I – Bab VII)

**Mata Kuliah:** Aplikasi Sistem Digital (`ACK3DAB3`)  
**Judul Proyek:** Perancangan Portable Core INT8 Classifier Berbasis FSM  

Dokumen ini diselaraskan dengan **Panduan Final Project ACK3DAB3** (Slide 22–25) sebagai acuan penulisan laporan akhir oleh tim (3 orang).

---

## 1. Ketentuan Format Laporan (Slide 25)

- **Ukuran Kertas:** A4 ($210 \times 297\text{ mm}$).
- **Margin:** **4 – 3 – 3 – 3 cm** (Kiri 4 cm, Atas 3 cm, Kanan 3 cm, Bawah 3 cm).
- **Font Isi:** **Times New Roman 12 pt**, rata kanan-kiri (*justify*).
- **Spasi Baris:** **1.5**.
- **Font Kode Sumber (HDL):** **Courier New 10 pt**, lengkap dengan komentar penjelas.
- **Penomoran Halaman:** Wajib ada di **tengah-bawah (*bottom-center*)**.
- **Panjang Minimal:** **30 halaman** (tidak termasuk lampiran).
- **Penomoran Gambar & Tabel:** Semua gambar dan tabel wajib diberi nomor, caption, dan dirujuk (*referenced*) di dalam paragraf teks.

---

## 2. Struktur Lengkap Bab I sampai Bab VII (Slide 23)

### BAB I — PENDAHULUAN
1. **Latar Belakang**
   - Kebutuhan blok inferensi ringan berbasis aritmetika integer (`INT8`) pada sistem tertanam.
   - Pentingnya *portable core* yang bebas kode vendor sehingga RTL yang sama dapat diuji di alur FPGA sekaligus di-harden menjadi layout GDSII di LibreLane.
2. **Rumusan Masalah**
3. **Tujuan** *(disusun per komponen rubrik: RTL portable, verifikasi self-checking, pengujian/simulasi FPGA wrapper, hardening & analisis log LibreLane, perbandingan FPGA vs ASIC)*.
4. **Batasan Masalah**
   - Matriks input $3 \times 3$ (9 elemen serial signed INT8), akumulator 16-bit signed, aktivasi ReLU, 3 kelas berbasis threshold tetap (`THRESH_1 = 100`, `THRESH_2 = 500`), serta penyesuaian non-board FPGA (simulasi wrapper / sintesis) sesuai arahan dosen.
5. **Sistematika Penulisan**

### BAB II — LANDASAN TEORI
1. **Alur Perancangan Digital RTL-to-GDSII**
2. **Teknologi CMOS, Sel Standar (*Standard Cells*), dan PDK Terbuka (`sky130A`, `gf180mcu`, `ihp-sg13g2`)**
3. **Bahasa Deskripsi Perangkat Keras Verilog / SystemVerilog (`always_ff`, `always_comb`, aturan `=` vs `<=`)**
4. **Finite State Machine (FSM) & Pemisahan Datapath–Control Path**
5. **Representasi Signed INT8, Sign Extension, ReLU, dan Threshold Classification**
6. **Arsitektur FPGA & Metodologi Wrapper**
7. **Aliran Hardening ASIC LibreLane (Yosys, OpenROAD, OpenSTA, Magic DRC, Netgen LVS, KLayout)**

### BAB III — SPESIFIKASI
1. **Kebutuhan Sistem & Skenario Penggunaan**
2. **Functional Requirements** (format input serial 9 elemen, protokol `start`/`valid_in`/`ready_in`/`busy`/`done`, aturan matematis 100% identik antara RTL & golden model).
3. **Target Clock & Jumlah Pin I/O** (spesifikasi pin core = 5 input + 4 output / 18 bit I/O vs wrapper FPGA).
4. **Pilihan Open PDK** (`sky130A` sebagai target utama, opsional `gf180mcuD`/`ihp-sg13g2`).
5. **Prioritas PPA (*Power, Performance, Area*)** (mis. prioritas kebenaran fungsional & area ringkas dengan timing target $100\text{ MHz}$ / $T_{\text{clk}} = 10\text{ ns}$ tanpa *overflow*).

### BAB IV — PERANCANGAN SISTEM
1. **Block Diagram Sistem** *(partisi tegas Control Path & Datapath)*.
2. **Perancangan Control Path (FSM 5-State)**
   - State diagram (`IDLE`, `LOAD_ACC`, `RELU`, `CLASSIFY`, `DONE`) + tabel transisi lengkap.
3. **Perancangan Datapath & Analisis Anti-Overflow**
   - Rentang nilai $9 \times (-128) = -1152$ hingga $9 \times 127 = +1143$ sehingga akumulator signed 16-bit aman dari *overflow*.
4. **Hierarki Modul (Core Portable vs FPGA Wrapper)**
   - Tabel daftar port modul `int8_classifier_core` dan `int8_classifier_fpga_wrapper` disajikan **terpisah**.
5. **Perancangan Golden Model Python (`tb/golden_model.py`)**

### BAB V — IMPLEMENTASI
1. **Implementasi RTL Core (`src/int8_classifier_core.sv`)**
2. **Implementasi Golden Model & Self-Checking Testbench (`tb/golden_model.py`, `tb/tb_int8_classifier_core.sv`)**
3. **Implementasi Wrapper Vendor & Constraint FPGA (`fpga/int8_classifier_fpga_wrapper.sv`, `fpga/constraints_template.sdc`)**
4. **Konfigurasi Hardening LibreLane (`librelane/config.json` & Colab Notebook `librelane/LibreLane_Colab_INT8_Classifier.ipynb`)**
5. **Pembagian Peran Tim (3 Orang: RTL Designer, Verification Engineer, Physical Designer)**

### BAB VI — PENGUJIAN & ANALISIS
1. **Hasil Verifikasi Fungsional & Self-Checking Testbench**
   - Log hasil `golden_model.py`, hasil linting Verilator, log `PASS`/`FAIL` seluruh 40 vektor + kasus tepi (`tb_int8_classifier_core.sv`), cakupan 5 state & 6 transisi FSM, serta analisis *waveform* `waves.vcd` di GTKWave.
2. **Pengujian Wrapper FPGA (Non-Board / Simulasi / Laporan Resource & Fmax)**
   - Pembuktian bahwa core tidak berubah saat dibungkus wrapper, serta catatan resource & $F_{\max}$ (atau hasil simulasi wrapper / sintesis Yosys/IDE jika dijalankan).
3. **Analisis Log LibreLane RTL-to-GDSII** *(menjawab seluruh checklist Slide 7)*:
   - **Yosys Synthesis:** jumlah cell per tipe, jumlah flip-flop, total area sel, bebas *latch*, bagian RTL mana yang menghasilkan cell terbanyak.
   - **OpenSTA (Pre/Post-Route):** Setup & Hold WNS/TNS, *critical path* (sel & net pembentuknya), serta $F_{\max}$.
   - **OpenROAD Floorplan, Placement & Power:** ukuran Die & Core, utilisasi, kepadatan sel, serta rincian *internal, switching, leakage power* dan blok yang mendominasi daya.
   - **Routing & Signoff + KLayout:** *total wirelength*, hasil **0 DRC**, **0 LVS**, antenna check, serta tangkapan layar layout GDS di KLayout.
4. **Tabel Perbandingan FPGA vs ASIC** *(seperti studi kasus `pwm_core`, dilengkapi analisis penyebab perbedaan area, $F_{\max}$, dan daya)*.

### BAB VII — KESIMPULAN & SARAN
1. **Kesimpulan** (merangkum ketercapaian seluruh tujuan secara kuantitatif).
2. **Saran Pengembangan** (mis. perluasan ukuran matriks parametrik, *pipelining* tahap komparasi/ReLU, atau antarmuka AXI-Stream).

---

## 3. Daftar Gambar & Tabel Wajib (Slide 24)

### Gambar Wajib
- **Gambar 4.1:** System Block Diagram dengan partisi *datapath–control*.
- **Gambar 4.2:** State Diagram FSM (`enum state_t`) lengkap dengan kondisi transisi.
- **Gambar 4.3:** Diagram Hierarki Modul (`int8_classifier_fpga_wrapper` membungkus `int8_classifier_core`).
- **Gambar 6.1:** Tangkapan layar output konsol `golden_model.py` + `tb_int8_classifier_core` (`OVERALL RESULT: PASS`).
- **Gambar 6.2:** Waveform GTKWave (`waves.vcd`) untuk transaksi normal & seluruh kasus tepi (ReLU negatif, batas ambang, bubble `valid_in`, reset tengah transaksi, restart dari `DONE`).
- **Gambar 6.3:** Tangkapan layar GDS layout pada KLayout beserta ringkasan hasil 0 DRC & 0 LVS.

### Tabel Wajib
- **Tabel 4.1:** Interface Port `int8_classifier_core` (port, arah, lebar bit).
- **Tabel 4.2:** Interface Port `int8_classifier_fpga_wrapper` (terpisah dari core).
- **Tabel 4.3:** Tabel Transisi State & Keluaran Kontrol FSM.
- **Tabel 6.1:** Rekapitulasi Skenario Uji Testbench (`PASS/FAIL`) & Cakupan FSM.
- **Tabel 6.2:** Ringkasan Analisis Log LibreLane (Yosys cell stats, OpenSTA setup/hold slack & $F_{\max}$, OpenROAD power, dimensi die/core, DRC/LVS).
- **Tabel 6.3:** Perbandingan Implementasi FPGA vs ASIC (`int8_classifier_core`).
- **Tabel 5.1 / 7.1:** Matriks Pembagian Tugas Tim (3 Orang).

---

## 4. Template Pernyataan Penggunaan AI (*AI-Use Statement*)

Lampirkan pada bagian awal atau lampiran laporan akhir:

> **PERNYATAAN PENGGUNAAN KECERDASAN BUATAN (AI-USE STATEMENT)**
>
> Dalam pengerjaan proyek tugas besar mata kuliah **Aplikasi Sistem Digital (`ACK3DAB3`)** berjudul *"Perancangan Portable Core INT8 Classifier Berbasis FSM"*, tim kami menyatakan:
> 1. **Penggunaan Alat Bantu AI:** Asisten AI digunakan sebagai alat bantu dalam penyusunan struktur awal repositori, penulisan komentar dokumentasi, peninjauan kaidah *synthesizable* SystemVerilog, serta penyusunan kerangka notebook Colab dan laporan.
> 2. **Verifikasi Mandiri:** Seluruh rancangan RTL, model referensi Python (`golden_model.py`), simulasi *self-checking testbench*, *waveform*, serta eksekusi dan analisis log LibreLane telah dijalankan, diperiksa, dan divalidasi langsung oleh anggota tim.
> 3. **Pertanggungjawaban Akademik:** Setiap anggota tim memahami mekanisme kerja rancangan pada bagiannya masing-masing dan bertanggung jawab penuh atas keaslian analisis serta hasil yang disajikan.
>
> **Anggota Tim:**
> - [Nama Lengkap 1] — [NIM 1] (RTL Designer)
> - [Nama Lengkap 2] — [NIM 2] (Verification Engineer)
> - [Nama Lengkap 3] — [NIM 3] (Physical / Integration Designer)
