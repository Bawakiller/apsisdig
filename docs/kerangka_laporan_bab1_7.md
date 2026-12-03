# Kerangka Laporan Tugas Besar (Bab I – Bab VII)

**Mata Kuliah:** Aplikasi Sistem Digital (ACK3DAB3)  
**Judul Proyek:** Perancangan Portable Core INT8 Classifier Berbasis FSM  

Dokumen ini menjadi panduan terstruktur bagi tim (3 orang) dalam menyusun laporan akhir tugas besar.

---

## 1. Ketentuan Format Laporan (Checklist Standar)

- **Ukuran Kertas:** A4 ($210 \times 297\text{ mm}$).
- **Margin:** Kiri $4\text{ cm}$ (atau $3\text{ cm}$ sesuai template prodi), Atas $3\text{ cm}$, Kanan $3\text{ cm}$, Bawah $3\text{ cm}$.
- **Tipografi:** Times New Roman 12 pt (isi teks), spasi $1.15$ atau $1.5$, rata kanan-kiri (*justify*). Blok kode / RTL menggunakan font monospace (`Consolas` / `Courier New` 9–10 pt).
- **Penomoran:**
  - Halaman awal (Sampul, Abstrak, Daftar Isi/Gambar/Tabel) menggunakan angka Romawi kecil (`i`, `ii`, `iii`, ...).
  - Bab I sampai Lampiran menggunakan angka Arab (`1`, `2`, `3`, ...).
  - Judul Gambar diletakkan di **bawah** gambar; Judul Tabel diletakkan di **atas** tabel.
- **Referensi & Sitasi:** Konsisten menggunakan format IEEE (contoh: `[1]`).

---

## 2. Struktur Lengkap Bab I sampai Bab VII

### BAB I — PENDAHULUAN
1. **Latar Belakang**
   - Kebutuhan akselerator klasifikasi/inferensi ringan berbasis aritmetika integer (`INT8`) pada sistem tertanam dan edge computing.
   - Pentingnya *portable IP core* yang bersih dari dependensi vendor sehingga dapat ditargetkan sekaligus ke FPGA maupun ASIC (open PDK melalui LibreLane).
2. **Rumusan Masalah**
   - Bagaimana merancang core klasifikasi matriks $3 \times 3$ bertipe `INT8` dengan pemisahan *control path* (FSM) dan *datapath*?
   - Bagaimana memverifikasi kebenaran fungsional RTL terhadap *golden model* Python?
   - Bagaimana mengintegrasikan core ke wrapper FPGA dan menurunkannya hingga GDSII menggunakan LibreLane?
3. **Tujuan Perancangan**
   - Merancang `int8_classifier_core` berbasis FSM 5-state yang *synthesizable* dan *portable*.
   - Memvalidasi seluruh kasus normal dan kasus tepi menggunakan *self-checking testbench*.
   - Melakukan integrasi wrapper FPGA serta hardening RTL-to-GDSII pada LibreLane dengan 0 DRC & 0 LVS.
4. **Batasan Masalah**
   - Input berupa 9 elemen serial signed INT8 (matriks $3 \times 3$), akumulasi 16-bit signed, fungsi aktivasi ReLU, dan klasifikasi 3 kelas berbasis ambang batas tetap (`THRESH_1 = 100`, `THRESH_2 = 500`).
5. **Sistematika Penulisan**

### BAB II — TINJAUAN PUSTAKA / DASAR TEORI
1. **Representasi Bilangan Signed INT8 (Two's Complement) & Sign Extension**
2. **Arsitektur Sistem Digital: Pemisahan Datapath dan Control Path (FSM)**
3. **Operasi Akumulasi, Fungsi Aktivasi ReLU, dan Klasifikasi Ambang Batas**
4. **Metodologi Verifikasi Berbasis Golden Model & Self-Checking Testbench**
5. **Alur Implementasi FPGA (Wrapper & SDC) dan ASIC RTL-to-GDSII (LibreLane / OpenROAD / OpenSTA)**

### BAB III — PERANCANGAN SISTEM
1. **Spesifikasi Fungsional & Antarmuka Core (`int8_classifier_core`)**
   - Tabel daftar port, lebar bit, dan protokol handshake `start` / `valid_in` / `ready_in` / `busy` / `done`.
2. **Perancangan Control Path (FSM 5-State)**
   - Diagram state (`IDLE`, `LOAD_ACC`, `RELU`, `CLASSIFY`, `DONE`) dan tabel transisi lengkap.
3. **Perancangan Datapath & Analisis Anti-Overflow**
   - Perhitungan rentang nilai ($[-1152, +1143]$) dan pemilihan lebar akumulator 16-bit.
   - Diagram blok datapath (`sign-extender`, `adder`, `acc_reg`, `ReLU`, komparator ambang batas).
4. **Perancangan FPGA Wrapper (`int8_classifier_fpga_wrapper`) & Timing Constraints**
   - Alasan isolasi PLL, 2-FF synchronizer, debouncer tombol, LED, dan 7-segment display di luar core.

### BAB IV — IMPLEMENTASI RTL DAN LINGKUNGAN VERIFIKASI
1. **Implementasi Core SystemVerilog (`src/int8_classifier_core.sv`)**
   - Penerapan `always_ff`, `always_comb`, aturan blocking/non-blocking, dan pencegahan *unintended latch*.
2. **Implementasi Golden Reference Model (`tb/golden_model.py`)**
   - Penjelasan kesetaraan matematis 100% dengan RTL dan format ekspor test vector (`test_vectors.hex`).
3. **Implementasi Self-Checking Testbench (`tb/tb_int8_classifier_core.sv`)**
   - Penjelasan stimulus terarah, pembacaan vektor otomatis, monitor cakupan state/transisi FSM, dan dump `waves.vcd`.
4. **Implementasi Wrapper FPGA & Script Constraint (`fpga/`)**

### BAB V — PENGUJIAN, VERIFIKASI FUNGSIONAL, DAN IMPLEMENTASI FPGA
1. **Hasil Simulasi Self-Checking Testbench**
   - Ringkasan jumlah vektor uji, hasil `PASS`/`FAIL`, dan *FSM coverage*.
2. **Analisis Waveform (`waves.vcd` di GTKWave)**
   - Screenshot dan pembahasan siklus per siklus: transaksi normal 12 siklus, ReLU clamping nilai negatif, batas ambang 99 vs 100 dan 499 vs 500, bubble `valid_in = 0`, reset di tengah `LOAD_ACC`, serta restart langsung `DONE -> LOAD_ACC`.
3. **Hasil Linting & Sintesis/Timing FPGA (atau Simulasi Wrapper)**
   - Catat utilisasi LUT/FF dan timing slack apabila disintesis ke target board FPGA tim.

### BAB VI — IMPLEMENTASI ASIC RTL-TO-GDSII DENGAN LIBRELANE
1. **Konfigurasi Hardening (`librelane/config.json`) & Target Open PDK**
2. **Analisis Hasil Sintesis Yosys**
   - Jumlah standard cells, flip-flop, konfirmasi 0 latch.
3. **Analisis Floorplan, Placement, CTS, dan Routing (OpenROAD)**
   - Luas die/core, utilisasi aktual, *clock skew*, panjang wirelength.
4. **Analisis Timing Pasca-PnR (OpenSTA)**
   - Setup/Hold WNS, TNS, critical path, dan frekuensi kerja maksimum ($f_{\max}$).
5. **Verifikasi Signoff DRC, LVS, dan Inspeksi Layout KLayout**
   - Bukti **0 DRC errors**, **0 LVS errors**, serta screenshot layout GDSII di KLayout.

### BAB VII — PENUTUP
1. **Kesimpulan** (menjawab seluruh rumusan masalah secara kuantitatif dari hasil simulasi, FPGA, dan ASIC).
2. **Saran Pengembangan** (mis. dukungan matriks parametrik $N \times N$, bobot konvolusi terprogram, atau antarmuka AXI-Stream).
3. **Matriks Kontribusi Anggota Tim (3 Orang)**.

---

## 3. Daftar Tabel dan Grafik/Gambar Wajib

### Daftar Tabel Wajib
- **Tabel 3.1:** Spesifikasi Port `int8_classifier_core` dan `int8_classifier_fpga_wrapper`.
- **Tabel 3.2:** Tabel Transisi dan Keluaran Kontrol FSM (`IDLE`, `LOAD_ACC`, `RELU`, `CLASSIFY`, `DONE`).
- **Tabel 5.1:** Rekapitulasi Skenario Uji Terarah & Kasus Tepi (*Edge Cases*) beserta Hasil `PASS/FAIL`.
- **Tabel 5.2:** Ringkasan Cakupan State dan Transisi FSM.
- **Tabel 6.1:** Ringkasan Metrik Sintesis Yosys (Cell Count, Flip-Flop, Area, Latch Check).
- **Tabel 6.2:** Ringkasan Hasil PnR & OpenSTA LibreLane (Die/Core Area, Utilization, Setup/Hold WNS & TNS, $f_{\max}$, DRC, LVS).
- **Tabel 7.1:** Matriks Pembagian Kerja & Kontribusi 3 Anggota Tim.

### Daftar Gambar / Grafik Wajib
- **Gambar 3.1:** Diagram Blok Arsitektur Core (Pemisahan Control Path & Datapath).
- **Gambar 3.2:** Diagram Transisi State FSM 5-State.
- **Gambar 3.3:** Diagram Blok Integrasi `int8_classifier_fpga_wrapper` dengan Periferal Board.
- **Gambar 5.1:** Tangkapan Layar Konsol Hasil Eksekusi `golden_model.py` dan `tb_int8_classifier_core` (`OVERALL RESULT: PASS`).
- **Gambar 5.2:** Waveform GTKWave — Siklus Lengkap Transaksi Normal (`IDLE -> LOAD_ACC -> RELU -> CLASSIFY -> DONE`).
- **Gambar 5.3:** Waveform GTKWave — Kasus Tepi (ReLU Negatif, Bubble `valid_in`, Mid-Transaction Reset, dan Restart dari `DONE`).
- **Gambar 6.1:** Layout Keseluruhan Chip (`int8_classifier_core.gds`) pada KLayout.
- **Gambar 6.2:** Zoom-in Standard Cell, Power Rail, dan Routing Metal pada KLayout (serta cuplikan log 0 DRC / 0 LVS).

---

## 4. Template Pernyataan Penggunaan AI (*AI-Use Statement*)

Salin dan lengkapi bagian berikut pada halaman awal atau lampiran laporan akhir sesuai kebijakan akademik mata kuliah:

> **PERNYATAAN PENGGUNAAN KECERDASAN BUATAN (AI-USE STATEMENT)**
>
> Dalam penyusunan proyek tugas besar berjudul *"Perancangan Portable Core INT8 Classifier Berbasis FSM"* pada mata kuliah **Aplikasi Sistem Digital (ACK3DAB3)**, tim kami menyatakan bahwa:
> 1. **Alat AI yang Digunakan:** *[Sebutkan model/alat AI yang digunakan, misalnya asisten AI pemrograman]* digunakan sebagai alat bantu pada tahap perancangan kerangka repositori, penulisan awal komentar dokumentasi, penyusunan draf skrip verifikasi, serta peninjauan *coding style* SystemVerilog.
> 2. **Verifikasi dan Validasi Mandiri:** Seluruh logika RTL, model referensi matematis (`golden_model.py`), *testbench* simulasi, konfigurasi *constraints* FPGA, dan konfigurasi LibreLane telah diperiksa, dijalankan, disimulasikan, serta diverifikasi kebenarannya secara langsung oleh anggota tim.
> 3. **Tanggung Jawab Akademik:** Seluruh anggota tim memahami cara kerja setiap baris kode dan arsitektur yang dikumpulkan, serta bertanggung jawab penuh atas keakuratan, orisinalitas analisis pengujian, dan isi laporan akhir ini.
>
> **Anggota Tim:**
> - [Nama Lengkap 1] — [NIM 1]
> - [Nama Lengkap 2] — [NIM 2]
> - [Nama Lengkap 3] — [NIM 3]
