# Handover: menjalankan ulang batch DEMO1 di laptop (30 November 2026)

Tujuan: laptop lain bisa menampilkan katalog yang sama dengan PC ini. Katalog berisi dua batch:
- **DEMO1**: 72 run SimRELAY 2. Batch ini disimulasikan ulang di laptop.
- **POU1**: 5.247 run SimRELAY 1. Batch ini disalin, tidak disimulasikan.

## 1. Isi DEMO1

Semua run memakai Tier III. Presetnya didefinisikan di `server.py` (`_CASES`, `_DYN`).

| Preset | Isi | Run |
|---|---|---|
| S1A sampai S9E | 9 kasus representatif (satu per mode kegagalan) x 5 skema (A BASE, B DS-1, C DS-2, D LUT-1, E LUT-2), statis | 45 |
| A11 sampai A39 | 3 perubahan kondisi (A1: SG 828 masuk, A2: GFL 848 masuk, A3: SG 840 lepas, semuanya pada 0,5 s), gangguan 0,3 s atau 5 s setelah perubahan; BASE hanya dengan +5 s | 27 |

Hasil yang diharapkan tercatat di `POC.md`, bagian "Semua skema di Tier III dan uji adaptabilitas". Run yang benar
harus memberi kode Fault Hunter yang sama.

## 2. Kebutuhan laptop

| Komponen | Keterangan |
|---|---|
| Windows 10 atau 11 | |
| MATLAB R2024b | Dengan Simulink, Simscape, Simscape Electrical, dan Parallel Computing Toolbox. Lokasi bawaan `C:\Program Files\MATLAB\R2024b\bin\matlab.exe`. Kalau berbeda, isi variabel lingkungan `SR2_MATLAB`. |
| Python 3.11 | Untuk server dan `demo_run.py`. Paket di `requirements.txt`. `matlabengine==24.2.*` hanya perlu bila ingin menjalankan skenario baru dari UI; `demo_run.py` tidak membutuhkannya karena memakai `matlab -batch`. |
| RAM | 2 worker butuh sekitar 6 sampai 7 GB bebas (PC ini 11,9 GB). Dengan RAM 8 GB pakai `--workers 1`. |
| Disk | DEMO1 sekitar 45 MB. POU1 paket view 3,7 GB (atau folder lengkap 13 GB). |

## 3. Langkah

1. Ambil kode dari GitHub, branch `main` (sudah termasuk semua perubahan sampai 30 November):
   ```
   git clone https://github.com/yusufajii/SimRELAY.git
   ```
   Atau `git pull` di salinan yang sudah ada.
2. Siapkan Python di folder proyek:
   ```
   py -3.11 -m venv .venv
   .venv\Scripts\pip install -r requirements.txt
   ```
3. Jalankan DEMO1. Bisa klik dua kali `Jalankan DEMO.bat`, atau dari terminal:
   ```
   .venv\Scripts\python demo_run.py                 (2 worker)
   .venv\Scripts\python demo_run.py --workers 1     (RAM 8 GB)
   .venv\Scripts\python demo_run.py --list          (status tiap preset)
   .venv\Scripts\python demo_run.py --only S6A,A13  (beberapa preset saja)
   ```
   Skrip ini melewati preset yang sudah tersimpan. Kalau terhenti di tengah, jalankan lagi dan skrip akan melanjutkan.
   Di akhir skrip menulis nomor run sesuai urutan preset (S1A = 0001 sampai A39 = 0072).
4. Buka aplikasi lewat `Jalankan SimRELAY.bat`, atau `.venv\Scripts\python server.py`, lalu buka
   http://127.0.0.1:8034. Buka Run, lalu centang batch DEMO1 dan POU1.

Perkiraan waktu: sekitar 1 jam dengan 2 worker di PC ini (2 core). Laptop dengan lebih banyak core bisa lebih cepat.
Dengan 1 worker sekitar 2 jam. Run statis butuh 25 sampai 75 s, run perubahan kondisi 35 sampai 155 s.

Uji 30 November: S1A dijalankan ulang dengan `demo_run.py --only S1A --workers 1` (1,6 menit). Kode Hunter dan
matriks konfusi identik dengan rekaman yang ada.

## 4. Batch POU1 (5.247 run SimRELAY 1)

Data POU1 tidak ada di git. Pilih salah satu cara berikut:
- Paket view (3,7 GB). Di PC ini klik `Ekspor Hasil.bat` (`python sync.py export`), salin isi `sync/` ke laptop, lalu
  klik `Impor Hasil.bat`. Paket ini memuat semua yang dibaca aplikasi: hasil, gelombang, dan konfigurasi tiap run.
  `sim.mat` mentah tidak ikut.
- Salin folder `campaigns/PoU-TA-Proteksi-Adaptif` utuh (13 GB) ke lokasi yang sama di laptop.

Server membaca POU1 langsung dari folder itu. Label ditampilkan dengan aturan Fault Hunter sekarang tanpa simulasi
ulang (`sr1_relabel` di `server.py`):
- F-1 diberi subkode dari teks temuan SimRELAY 1.
- Trip di hilir relai primer menjadi F-2D, yang hanya berupa informasi.

Sebaran POU1 dengan aturan sekarang:

| Kode | Jumlah run |
|---|---|
| F-1A | 77 |
| F-1B | 36 |
| F-1C | 106 |
| F-1 belum tergolong | 5 |
| F-2 | 101 |
| F-3 | 174 |
| F-4 | 68 |
| F-5 | 18 |
| F-6 | 1.655 |
| NT | 225 |
| Benar (CORRECT) | 2.903 |

## 5. Hal yang harus dijaga

- **Jangan mengubah file `.m` di `sr2/matlab` sebelum menjalankan DEMO1.** Kunci tiap run memuat sidik jari semua
  file `.m` di folder itu. Kalau ada perubahan, kunci tidak cocok lagi: katalog tampak kosong dan `demo_run.py`
  menjalankan ke-72 run dari awal. Karena itu runner `sr2_batch_app.m` sengaja ditaruh di `sr2/batch`, di luar sidik
  jari.
- Jangan menyalakan server selama `demo_run.py` berjalan. Saat dinyalakan, server langsung mensimulasikan preset
  yang belum ada, sehingga berebut CPU dan menulis ke folder yang sama.
- Peringatan MATLAB "Matrix is close to singular" saat membangun model adalah peringatan solver dan tidak
  membuat run gagal. Run yang gagal tercatat sebagai `[batch] <id> ERROR`.
- Folder `cache/` dan `archive/` tidak masuk git. Run lama PC ini ada di `archive/app-runs-20261130`.
