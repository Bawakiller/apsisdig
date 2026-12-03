# Spesifikasi Teknis & Arsitektur Sistem

**Judul Proyek:** Perancangan Portable Core INT8 Classifier Berbasis FSM  
**Mata Kuliah:** Aplikasi Sistem Digital (ACK3DAB3)  
**Ukuran Tim:** 3 Orang  

---

## 1. Spesifikasi Teknis Portable Core (`int8_classifier_core`)

### 1.1 Parameter & Aritmetika
Core dirancang untuk mengklasifikasikan satu matriks/patch berukuran $3 \times 3$ (9 elemen bertipe signed 8-bit / `INT8`) yang dikirim secara serial:

| Parameter | Nilai Default | Deskripsi |
| :--- | :---: | :--- |
| `DATA_WIDTH` | `8` | Lebar bit input signed INT8 (`-128` s.d. `+127`). |
| `NUM_ELEMENTS` | `9` | Jumlah elemen per transaksi (matriks $3 \times 3$). |
| `ACC_WIDTH` | `16` | Lebar bit akumulator signed (`-32768` s.d. `+32767`). |
| `CLASS_WIDTH` | `2` | Lebar bit output kelas (`0`, `1`, `2`; nilai `3` tidak digunakan/reserved). |
| `THRESH_1` | `100` | Batas ambang antara Kelas 0 dan Kelas 1. |
| `THRESH_2` | `500` | Batas ambang antara Kelas 1 dan Kelas 2. |

**Analisis Anti-Overflow Akumulator:**
- Nilai minimum total 9 elemen: $9 \times (-128) = -1152$.
- Nilai maksimum total 9 elemen: $9 \times (+127) = +1143$.
- Representasi signed 12-bit memiliki rentang $[-2048, +2047]$, sehingga **signed 16-bit (`ACC_WIDTH = 16`)** menjamin 100% bebas *overflow* untuk seluruh kombinasi input INT8 yang valid.

**Fungsi Aktivasi ReLU & Aturan Klasifikasi:**
1. **Akumulasi:** $S = \sum_{i=0}^{8} x_i$, dengan $x_i \in [-128, 127]$.
2. **ReLU:** $R = \max(0, S)$.
3. **Klasifikasi (`class_out`):**
   - `2'd0` (**Kelas 0 / Rendah-atau-Negatif**): $0 \le R < 100$ (termasuk seluruh hasil $S < 0$ yang di-clamp menjadi $0$).
   - `2'd1` (**Kelas 1 / Menengah**): $100 \le R < 500$.
   - `2'd2` (**Kelas 2 / Tinggi**): $R \ge 500$ (rentang aktual $500 \le R \le 1143$).
   - `2'd3` (**Reserved**): Tidak pernah dihasilkan oleh fungsi klasifikasi normal.

### 1.2 Prinsip Portabilitas
Modul `src/int8_classifier_core.sv` **bebas** dari primitif vendor, PLL/MMCM, I/O pad fisik, SRAM/BRAM macro, maupun bobot konstanta neural network yang rumit. Seluruh logika board/pin/PLL/display diisolasi pada `fpga/int8_classifier_fpga_wrapper.sv`.

---

## 2. Daftar Port Modul

### 2.1 Port `int8_classifier_core` (`src/int8_classifier_core.sv`)

| Nama Port | Arah | Tipe / Lebar | Deskripsi |
| :--- | :---: | :--- | :--- |
| `clk` | Input | `logic` | Clock sistem utama (rising-edge triggered). |
| `rst_n` | Input | `logic` | Reset asinkron aktif rendah (`0` = reset semua register). |
| `start` | Input | `logic` | Pulsa/sinyal untuk memulai transaksi baru dari `IDLE` atau `DONE`. |
| `valid_in` | Input | `logic` | Menandakan `data_in` valid saat `ready_in == 1`. |
| `data_in` | Input | `logic signed [7:0]` | Elemen matriks INT8 yang masuk secara serial (9 elemen). |
| `ready_in` | Output | `logic` | Bernilai `1` saat FSM berada pada state `LOAD_ACC` dan siap menerima data. |
| `busy` | Output | `logic` | Bernilai `1` selama fase aktif (`LOAD_ACC`, `RELU`, `CLASSIFY`). |
| `done` | Output | `logic` | Bernilai `1` pada state `DONE` ketika `class_out` sudah stabil & valid. |
| `class_out` | Output | `logic [1:0]` | Hasil klasifikasi 3 kelas (`2'd0`, `2'd1`, atau `2'd2`). |

### 2.2 Port `int8_classifier_fpga_wrapper` (`fpga/int8_classifier_fpga_wrapper.sv`)

| Nama Port | Arah | Tipe / Lebar | Deskripsi |
| :--- | :---: | :--- | :--- |
| `board_clk` | Input | `logic` | Clock osilator dari papan FPGA (mis. 50 MHz / 100 MHz). |
| `btn_rst_n` | Input | `logic` | Tombol reset board aktif rendah (disinkronkan dengan 2-FF synchronizer). |
| `btn_start` | Input | `logic` | Pushbutton start (melewati 2-FF sync + debounce + edge detector). |
| `btn_valid` | Input | `logic` | Pushbutton valid untuk mengunci 1 elemen dari DIP switch. |
| `sw_data` | Input | `logic [7:0]` | 8-bit DIP switch yang mewakili nilai signed INT8. |
| `led_ready_in` | Output | `logic` | LED indikator sinyal `ready_in`. |
| `led_busy` | Output | `logic` | LED indikator sinyal `busy`. |
| `led_done` | Output | `logic` | LED indikator sinyal `done`. |
| `led_class` | Output | `logic [1:0]` | 2 LED biner penampil `class_out`. |
| `led_pll_lock` | Output | `logic` | LED indikator status PLL/clock terkunci. |
| `seg_n` | Output | `logic [6:0]` | Katoda 7-segment `{g,f,e,d,c,b,a}` aktif rendah (`0`/`1`/`2`/`-`). |
| `an_n` | Output | `logic [3:0]` | Digit enable 7-segment aktif rendah (mengaktifkan digit paling kanan). |

---

## 3. Arsitektur Datapath & Control Path

```text
                      +-----------------------------------+
   start -----------> |                                   | ---> ready_in
   load_last_elem --> |        CONTROL PATH (FSM)         | ---> busy
   (dari Datapath)    | IDLE -> LOAD_ACC -> RELU ->       | ---> done
                      |         CLASSIFY -> DONE          |
                      +-----------------------------------+
                        |        |          |         |
                  clear_dp    acc_en     relu_en   classify_en
                        v        v          v         v
                      +-----------------------------------+
   data_in[7:0] ----> | Sign-Ext -> (+) -> acc_reg[15:0]  |
   valid_in --------> | elem_cnt[3:0] -> (== 8?)          |
                      | acc_reg -> ReLU -> relu_reg[15:0] |
                      | relu_reg -> Cmp -> class_reg[1:0] | ---> class_out[1:0]
                      +-----------------------------------+
                                    DATAPATH
```

---

## 4. Diagram State ASCII & Tabel Transisi FSM

### 4.1 Diagram State FSM (`state_t`)

```text
                       rst_n == 0 (dari state mana pun)
                     +----------------------------------+
                     v                                  |
                 +--------+                             |
        +------> |  IDLE  | <---------------------------+
        |        +--------+
        |            |
        |            | start == 1
        |            v
        |        +----------+   valid_in == 1 && elem_cnt < 8
        |        | LOAD_ACC | <---+ (akumulasi & elem_cnt++)
        |        +----------+ ----+
        |            |
        |            | valid_in == 1 && elem_cnt == 8
        |            v
        |        +----------+
        |        |   RELU   |  (1 siklus: clamp negatif -> 0)
        |        +----------+
        |            |
        |            | (unconditional)
        |            v
        |        +----------+
        |        | CLASSIFY |  (1 siklus: bandingkan THRESH_1 & THRESH_2)
        |        +----------+
        |            |
        |            | (unconditional)
        |            v
        |        +----------+
        +------- |   DONE   | <---+
      start == 1 +----------+     | start == 0 (hold result)
      (langsung                   +
       ke LOAD_ACC)
```

*(Catatan: Pada transisi `DONE -> LOAD_ACC` saat `start == 1`, FSM langsung menuju `LOAD_ACC` tanpa singgah di `IDLE`, sambil mengaktifkan `clear_dp` selama 1 siklus untuk me-reset akumulator dan counter.)*

### 4.2 Tabel Transisi FSM

| State Saat Ini | Kondisi Transisi | State Berikutnya | `ready_in` | `busy` | `done` | Aksi Control -> Datapath |
| :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **Semua State** | `rst_n == 0` | `IDLE` | `0` | `0` | `0` | Reset asinkron seluruh register ke `0`. |
| `IDLE` (`3'd0`) | `start == 0` | `IDLE` | `0` | `0` | `0` | Menunggu transaksi baru (`valid_in` diabaikan). |
| `IDLE` (`3'd0`) | `start == 1` | `LOAD_ACC` | `0` | `0` | `0` | `clear_dp = 1` (bersihkan `acc_reg`, `elem_cnt_reg`, `relu_reg`, `class_reg`). |
| `LOAD_ACC` (`3'd1`) | `valid_in == 0` | `LOAD_ACC` | `1` | `1` | `0` | Tahan nilai `acc_reg` dan `elem_cnt_reg` (stall aman). |
| `LOAD_ACC` (`3'd1`) | `valid_in == 1 && elem_cnt < 8` | `LOAD_ACC` | `1` | `1` | `0` | `acc_en = 1` (`acc_reg += sext(data_in)`, `elem_cnt++`). |
| `LOAD_ACC` (`3'd1`) | `valid_in == 1 && elem_cnt == 8` | `RELU` | `1` | `1` | `0` | `acc_en = 1` (elemen ke-9 diakumulasikan lalu pindah ke `RELU`). |
| `RELU` (`3'd2`) | Unconditional | `CLASSIFY` | `0` | `1` | `0` | `relu_en = 1` (`relu_reg <= (acc_reg < 0) ? 0 : acc_reg`). |
| `CLASSIFY` (`3'd3`) | Unconditional | `DONE` | `0` | `1` | `0` | `classify_en = 1` (pilih `class_reg` berdasar `THRESH_1`, `THRESH_2`). |
| `DONE` (`3'd4`) | `start == 0` | `DONE` | `0` | `0` | `1` | Pertahankan `class_out` stabil hingga transaksi baru dimulai. |
| `DONE` (`3'd4`) | `start == 1` | `LOAD_ACC` | `0` | `0` | `1` | `clear_dp = 1` (mulai transaksi baru langsung ke `LOAD_ACC`). |

**Total Latensi per Transaksi (tanpa bubble `valid_in`):**
- 1 siklus (`start` di `IDLE`/`DONE`) + 9 siklus (`LOAD_ACC`) + 1 siklus (`RELU`) + 1 siklus (`CLASSIFY`) = **12 siklus clock** hingga `done == 1`.

---

## 5. Rencana Pembagian Kerja Tim (3 Orang)

| Anggota | Peran Utama | File / Artefak Tanggung Jawab | Fokus Saat Presentasi / Demo |
| :--- | :--- | :--- | :--- |
| **Anggota 1** | **RTL Architect & Core Designer** | `src/int8_classifier_core.sv`, `docs/spec_dan_arsitektur.md` | Menjelaskan pemisahan Control Path (FSM 5-state) vs Datapath, pencegahan overflow 16-bit, bebas latch, dan aturan portabilitas core. |
| **Anggota 2** | **Verification & Golden Model Engineer** | `tb/golden_model.py`, `tb/tb_int8_classifier_core.sv`, `waves.vcd` | Menjelaskan model referensi Python, generasi test vector, skenario uji corner-case (ReLU, threshold boundary, bubble `valid_in`, mid-reset, restart dari `DONE`), dan pembacaan waveform GTKWave. |
| **Anggota 3** | **FPGA & ASIC Hardening Engineer** | `fpga/int8_classifier_fpga_wrapper.sv`, `fpga/constraints_template.sdc`, `librelane/config.json`, `librelane/run_notes.md` | Menjelaskan isolasi sinyal board/PLL/debounce di FPGA wrapper, timing constraints SDC, serta alur LibreLane RTL-to-GDSII (Yosys, OpenROAD, OpenSTA, DRC/LVS, KLayout). |

*(Penulisan laporan Bab I–VII pada `docs/kerangka_laporan_bab1_7.md` dikerjakan kolaboratif: Anggota 1 mengisi Bab I–III, Anggota 2 mengisi Bab IV–V, Anggota 3 mengisi Bab VI, dan seluruh tim menyelaraskan Bab VII serta revisi akhir.)*
