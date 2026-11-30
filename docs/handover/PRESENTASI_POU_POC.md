# Flow presentasi PoU dan PoC ke dosen pembimbing (30 November 2026)

Durasi sekitar 20 menit ditambah tanya jawab. Pesan utama ada tiga:
1. **Masalahnya nyata**: relai konvensional salah kerja bila DER masuk, dan setiap jenis kegagalan muncul lagi di
   simulator baru.
2. **Relai adaptif berpotensi menyelesaikannya**: pada kasus yang sama, setelan yang dihitung dari keadaan jaringan
   menghilangkan sebagian besar kegagalan.
3. **Batasnya jelas**: sympathetic trip (F-2) tidak selesai hanya dengan mengubah Ip dan TMS; itu arah lanjutan TA.

## Bagian 1. Masalah (PoU), sekitar 4 menit

Bahan: paper PoU (gambar dan tabel), tanpa run langsung.

| Yang ditunjukkan | Yang dikatakan |
|---|---|
| Ruang uji campaign | 5.247 kasus di IEEE 34 (SimRELAY 1, 24,9 kV 60 Hz): penempatan DER, penetrasi 0 sampai 120 %, beban, Rf, lokasi dan jenis gangguan, kelas relai |
| Angka agregat | 49,6 % dari 5.148 kasus ber-DER salah kerja; 20,6 % bila F-6 (suplai balik setelah CB buka) dikecualikan |
| Tren penetrasi | Tanpa F-6, kasus gagal naik dari 8,6 % pada penetrasi 20 % ke 32,2 % pada 120 % |
| Mekanisme | Penyebab utama adalah jalur urutan nol trafo interkoneksi YgD, bukan jenis pembangkitnya (delay A1 untuk SG dan GFL hampir sama, 0,572 s dan 0,574 s) |
| Rujukan tanpa DER | 98 dari 99 kasus tanpa DER benar, jadi setelan dan alat sudah benar sebelum DER masuk |

Kalimat penutup bagian ini: "Setelan beku tidak cukup. Pertanyaan berikutnya: apakah setelan yang berubah mengikuti
keadaan jaringan bisa menyelesaikannya?"

## Bagian 2. Alat (SimRELAY 2), sekitar 2 menit

Bahan: screenshot model Simulink `sr2_model` (level atas) dan UI.

| Yang ditunjukkan | Yang dikatakan |
|---|---|
| Diagram Simulink | Jaringan IEEE 34 di 20 kV 50 Hz sesuai DP-2. Setiap komponen terlihat sebagai blok: merging unit (Sampled Values), relai, antarmuka CB (GOOSE), DER, jaringan komunikasi |
| Tier komunikasi | Tier I: tanpa komunikasi (relai konvensional). Tier III: IEC 61850 (GOOSE, R-GOOSE, MMS), dipakai skema adaptif DS-1 dan LUT-2 |
| Skema yang dibandingkan | BASE: setelan beku. DS-1: unit pusat menghitung ulang setelan dari studi hubung singkat keadaan sekarang. LUT-2: setelan diinterpolasi dari tabel yang dihitung sebelumnya |

## Bagian 3. Demo PoC, sekitar 10 menit

Bahan: UI SimRELAY 2, preset D1 sampai D12. Di setiap kasus, ubah satu hal saja: skemanya. Panel yang ditunjukkan:
SLD (CB yang membuka), Sequence of Events (urutan trip), Relay Output Window (grup setelan aktif), Relay
Characteristic (TCC), dan hasil Fault Hunter di katalog.

| Langkah | Preset | Kasus | Hasil | Poin yang disampaikan |
|---|---|---|---|---|
| 1 | D1 | PoC-140: tanpa DER, LG di 834 | OK | Rujukan: relai primer trip, koordinasi benar |
| 2 | D2, D3 | PoC-081: GFL 120 % di B03, LG di 812 | NT lalu OK | Dengan setelan beku relai trip sebelum gangguan. Setelan adaptif menaikkan pickup sesuai arus beban dan DER |
| 3 | D4, D5 | PoC-011: pulau (GFM 824, GFL 840), 120 %, beban 40 %, LLL di 834 | F-1 lalu OK | Saat pulau, arus gangguan kecil sehingga relai buta. Setelan untuk keadaan pulau membuatnya kembali melihat |
| 4 | D6, D7, D8 | PoC-061: SG 120 % di 828, LG di 834 | F-3 lalu OK, OK | Relai cadangan trip lebih dulu. DS-1 memulihkan koordinasi; LUT-2 dari tabel hampir sama baiknya. Tunjukkan TCC berubah |
| 5 | D9, D10 | PoC-103: SG 120 % di 840, LG di 834 | F-6 lalu OK | Setelah CB buka, DER masih menyuplai gangguan. Transfer trip R-GOOSE dari relai ke DER menghentikannya |
| 6 | D11, D12 | PoC-032: SG 120 % di 840, LG di 812 | F-2 tetap F-2 | Relai di luar jalur gangguan ikut trip karena arus balik DER. Mengubah Ip dan TMS tidak cukup |

## Bagian 4. Angka keseluruhan PoC, sekitar 2 menit

Bahan: `poc/sr2/fig_failures.png` dan tabel berikut (150 kasus, 759 run).

| Skema | Tier | Kasus gagal (tanpa F-6) | F-3 | NT | F-2 |
|---|---|---|---|---|---|
| BASE | I | 96 (64 %) | 29 | 18 | 39 |
| DS-1 | III | 54 (36 %) | 5 | 0 | 44 |
| LUT-2 | III | 56 (37 %) | 1 | 0 | 45 |
| DS-2 | III | 77 (51 %) | 18 | 0 | 42 |
| LUT-1 | II | 88 (59 %) | 43 | 0 | 56 |

Yang dikatakan: DS-1 dan LUT-2 menghilangkan hampir semua F-3 dan semua NT. Sisa kegagalan didominasi F-2.

## Bagian 5. Batas dan langkah berikutnya, sekitar 2 menit

| Yang dikatakan | Rujukan |
|---|---|
| F-2 butuh elemen arah (67/67N) atau blokir berbasis arah; itu di luar variabel desain Ip dan TMS DP-2. Contoh terukur: relai B1 melihat 805 A arus urutan nol dari trafo YgD, sedangkan gangguan di zonanya sendiri hanya 60 A | `POC.md` bagian 5 |
| Langkah berikutnya: campaign seleksi sesuai kriteria DP-2 (G-1 sampai G-3, L, D), 9.030 run, sekitar 3 hari komputasi | `CAMPAIGN_SR2.md` |

## Transparansi: yang harus disebut terus terang

| Hal | Penjelasan singkat |
|---|---|
| Apa yang dihitung Simulink | Arus dan tegangan jaringan (Simscape, mode fasor). Relai, merging unit, komunikasi, model DER, studi setelan dan Fault Hunter adalah kode sendiri |
| Kasus statis | Relai sudah memegang setelan untuk keadaan sekarang sejak awal run. PoC menunjukkan **potensi** setelan adaptif, belum menguji kecepatan adaptasi saat keadaan berubah. Itu masuk campaign berikutnya |
| Sampel PoC bias | 150 kasus dipilih dari kasus gagal PoU, jadi persentase 64 % dan 36 % bukan angka populasi; angka representatif datang dari campaign DP-2 |
| Jaringan berbeda | PoU di 24,9 kV 60 Hz, PoC di 20 kV 50 Hz. F-3 20/20, F-6 10/10, F-2 26/35, NT 15/20, F-1 12/25 muncul lagi; 14 dari 25 kasus yang OK di PoU justru gagal di 20 kV |
| Penyederhanaan algoritma | DS-1 memakai iterasi titik tetap untuk TMS (DP-2: optimasi linear). DS-2 yang diuji adalah varian sederhana, bukan estimasi Thevenin RLS seperti di DP-2. LUT-1 memakai vektor keadaan Tier II |
| Kriteria penilaian | Fault Hunter memakai ambang 0,2 s untuk F-3 (dari SimRELAY 1); DP-2 menyebut CTI 0,3 sampai 0,4 s |
| Gangguan | PoC hanya LG dan LLL; DP-2 meminta juga LLG dan LLLG |

## Pertanyaan yang mungkin muncul

| Pertanyaan | Jawaban |
|---|---|
| Kenapa DS-1 menambah F-2 (39 ke 44)? | Setelan yang dinaikkan untuk koordinasi juga mengubah relai di luar jalur gangguan; tanpa elemen arah, relai tidak bisa membedakan arus balik DER dari gangguan di zonanya |
| Apakah hasil ini sudah bisa memilih algoritma terbaik? | Belum. Ini bukti potensi. Pemilihan memakai matriks kriteria DP-2 pada campaign representatif |
| Kenapa tidak EMT? | SimRELAY 2 fasor untuk seleksi algoritma (cepat, ribuan run); EMT dan FPGA di tahap HIL OPAL-RT |
| Berapa lama satu run? | Sekitar 1 menit untuk 1,6 s simulasi dengan model per komponen |
