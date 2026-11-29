# Campaign SimRELAY 2: rencana seleksi DP-2 (catatan, 29 November 2026)

Status: **rencana, belum dibangun dan belum dijalankan.** Sumber kriteria: DP-2
(`C:\Users\Sir Ucup\Downloads\DP2_Kelompok_15_revisi3.docx`, Tabel 2.2, 2.12 sampai 2.17, persamaan 2.3).
Skema yang dinilai: BASE (pembanding), LUT-1, LUT-2 (pasangan P-1), DS-1, DS-2 (pasangan P-2).
AI-1 sampai AI-4 (P-3, P-4) belum dibuat, jadi belum masuk hitungan.

## 1. Kriteria DP-2

| Kode | Indikator SIL | Pasangan | Bobot |
|---|---|---|---|
| G-1 | % skenario LG, LLG, LLLG, LLL bebas F-1 sampai F-4 | Semua | 25 % |
| G-2 | Waktu deteksi, waktu pemrosesan sampai sinyal trip, waktu sampai setelan baru aktif (rasio antar alternatif) | Semua | 15 % |
| G-3 | Salah trip paling tinggi 1 % saat data terlambat, hilang, berderau, di luar data desain | Semua | 15 % |
| L-1 | % skenario di antara dua grup atau titik kisi yang memenuhi pers. 2.3 (CTI) | P-1 | 15 % |
| L-2 | Ukuran tabel pada FPGA dan waktu pra-komputasi | P-1 | 15 % |
| L-3 | Jumlah skenario atau titik kisi yang dihitung ulang per DER baru | P-1 | 15 % |
| D-1 | Selisih total waktu operasi terhadap setelan optimal terpusat | P-2 | 15 % |
| D-2 | % skenario bebas F-1 sampai F-4 saat komunikasi tidak tersedia | P-2 | 15 % |
| D-3 | % perhitungan konvergen dengan galat di bawah 5 % | P-2 | 15 % |

## 2. Faktor dan test case

### 2.1 Faktor dasar (sama dengan campaign PoU, disesuaikan DP-2)

| Faktor | Nilai |
|---|---|
| Penempatan DER | 10 tersambung grid: SG atau IBR-GFL (YgD) di 806, 828, 840, 848, B03; 3 pulau: ISL@806, ISL@840, ISL@848 (GFM 60 % di 824 + GFL 40 % di lokasi) |
| Penetrasi (% beban puncak Feeder A 1.769 kW) | Titik desain 20, 40, 60, 80, 100, 120; di antara titik (L-1) 30, 70, 110; di luar desain (G-3) 150 |
| Beban | 40 %, 70 %, 100 % (titik desain); 55 %, 85 % (L-1) |
| Bus gangguan | 812, 830, 834, 848, B04 (tiga fasa) dan 822 (lateral satu fasa, hanya LG) |
| Jenis gangguan | LG, LLG, LLLG, LLL (DP-2) |
| Rf | 0 dan 20 Ω untuk LG dan LLG; 0 untuk LLLG dan LLL |
| Varian gangguan | 5 bus × (LG×2 Rf + LLG×2 Rf + LLLG + LLL) + 822 LG×2 Rf = **32** |
| Waktu | Gangguan t = 0,2 s, run 1,5 s (statis); dt 1 ms; inisialisasi 0,1 s |

### 2.2 Ringkasan test case

| Campaign | Kelompok | Susunan | Skema | Run |
|---|---|---|---|---|
| C1 statis | C1a grid | 10 penempatan × 3 pasangan (penetrasi, beban) Latin square × 32 varian gangguan = 960 | 5 | 4.800 |
| | C1b pulau | 3 lokasi × penetrasi {60, 120} × 21 varian (Rf 0) = 126 | 5 | 630 |
| | C1c anchor | Tanpa DER: 3 beban × 32 varian = 96 | BASE | 96 |
| | C1d di antara titik (L-1) | 10 penempatan × penetrasi {30, 70, 110} × beban {55, 85} % × 8 varian (812, 834, 848, B04; LG dan LLL; Rf 0) = 480 | LUT-1, LUT-2 | 960 |
| C2 dinamis (G-2) | | 6 pasangan (keadaan, gangguan) × 3 event (DER masuk, DER lepas, beban 40 ke 100 %) × 8 nilai Δ {0,05; 0,2; 0,5; 1; 2; 5; 10; 20 s} = 144 | 5 | 720 |
| C3 ketidakpastian (G-3) | C3a dinamis berganggu | 6 pasangan × 2 event × Δ {0,5; 2; 10 s} × 4 gangguan data (latensi ×3, hilang 10 %, hilang 30 %, derau SV 1 % + vektor keadaan 5 %) = 144 | 4 (tanpa BASE) | 576 |
| | C3b tanpa gangguan listrik | 6 pasangan × 2 event × 4 gangguan data, run 20 s setelah event = 48 | 4 | 192 |
| | C3c di luar desain | 18 keadaan (SG/GFL di 824 dan 890 × penetrasi {60, 120}; 10 penempatan pada 150 %) × 8 varian = 144 | 4 | 576 |
| C4 tanpa komunikasi (D-2) | | 240 kasus C1a (sampel bertingkat: 24 per penempatan) dengan semua link tier mati; DS-1 memakai grup cadangan (setelan keadaan tanpa DER) | DS-1, DS-2 | 480 |
| Offline | | L-2, L-3, D-3 dari log pra-komputasi dan studi | | 0 |
| **Total** | | | | **9.030** |

Pemilihan 6 pasangan C2: dari C1a, kasus dengan perubahan setelan terbesar antara keadaan tanpa DER dan dengan DER,
dan BASE gagal; 2 SG dekat gangguan, 2 GFL jauh, 2 di Feeder B (sympathetic); masing-masing satu LG dan satu LLL.
Latin square C1a: 18 pasangan (penetrasi, beban) dibagi ke 10 penempatan × 3 slot, sehingga setiap penetrasi muncul
5 kali dan setiap beban 10 kali.

Ketelitian G-1 dengan 1.086 kasus per skema: setengah lebar selang 95 % sekitar 1,3 % pada p = 0,95 dan 1,8 % pada
p = 0,90. Batas skor (80, 90, 95, 99 %) cukup terbedakan kecuali kalau hasilnya tepat di sekitar batas.

## 3. Estimasi waktu dan penyimpanan

Model biaya per run: `t_run = t_build (bila struktur baru) + t_settings + N_langkah × c_langkah`.
Data terukur: `t_build` sekitar 13 s; `t_settings` DS-1 median 1,9 s (maks 4 s); `c_langkah` model per blok
sekitar 25 ms (1 worker) dan diasumsikan **30 ms per worker dengan 2 worker paralel** (perlu pilot untuk memastikan).
Run statis 1,6 s = 1.600 langkah, sekitar 50 s. Run dinamis memakai dua laju: 10 ms sebelum t_f − 0,1 s, lalu 1 ms
selama 3,1 s.

| Campaign | Run | Langkah total | Waktu PC (2 worker) |
|---|---|---|---|
| C1 | 6.486 | 10,4 juta | sekitar 45 jam |
| C2 | 720 | 2,6 juta | sekitar 11 jam (25 jam tanpa dua laju) |
| C3 | 1.344 | 3,4 juta | sekitar 14 jam |
| C4 | 480 | 0,8 juta | sekitar 3,5 jam |
| Build model | sekitar 900 struktur | | sekitar 1,6 jam |
| **Total** | **9.030** | | **sekitar 75 jam (3,1 hari)** |

Varian ringan: C1a dengan 16 varian gangguan (Rf 20 hanya untuk LG), C2 dengan Δ {0,05; 0,5; 2; 10; 20}: sekitar
6.360 run, sekitar 53 jam. Varian cepat: kembalikan mesin satu blok sebagai mode sweep (setara terbukti pada 9 run,
sekitar 2 kali lebih cepat), sekitar 39 jam untuk rencana penuh.

Penyimpanan: rekaman ringkas sekitar 1,3 KB per run (PoC), jadi sekitar 12 MB; gelombang tidak disimpan kecuali kasus
yang diminta. Pilot sebelum campaign: 40 run (8 dari tiap campaign dan skema) untuk kalibrasi `c_langkah`.

## 4. Post-processing: rumus

Notasi per run: t_f waktu gangguan; untuk relai j: t_pick,j (pickup pertama setelah t_f), t_trip,j (trip),
t_cb,j (kontak CB membuka), elemen; jalur gangguan dari bus 800 ke bus gangguan; primary p = relai terdekat di jalur,
backup b = relai berikutnya di hulu; anchor t_ref,p = waktu trip p pada kasus BASE tanpa DER dengan beban, Rf, bus dan
jenis gangguan yang sama. CTI menurut pers. 2.3.

### 4.1 Kode Fault Hunter per run

| Kode | Aturan |
|---|---|
| F-1 | p tidak pickup; atau pickup tetapi tidak ada CB di jalur yang membuka sampai akhir run; atau t_trip,p − t_f > max(2 t_ref,p; t_ref,p + 0,2 s) |
| F-2 | relai j di luar jalur gangguan trip selama gangguan |
| F-3 | b trip sebelum p; atau t_trip,b − t_trip,p < CTI; atau saat p trip, sisa waktu b menuju trip (1 − prog_b) × t_op,b < CTI (near miss) |
| F-4 | elemen arah salah memutuskan arah (tidak berlaku untuk OCR non-directional) |
| NT | relai trip sebelum gangguan (dihitung sebagai salah trip) |
| F-6 | arus gangguan dari DER > 1 A 0,1 s setelah CB di jalur membuka (dilaporkan, tidak masuk G-1 karena tidak ada di DP-2) |

Matriks konfusi per relai: harus trip = p, atau b bila p gagal. TP trip yang harus; FN tidak trip yang harus;
FP trip yang tidak harus; TN sisanya. Dependability = TP / (TP + FN), security = TN / (TN + FP).

### 4.2 Skor

Fungsi skor persentase DP-2: S(x) = 5 bila x ≥ 99, 4 bila 95 ≤ x < 99, 3 bila 90 ≤ x < 95, 2 bila 80 ≤ x < 90, 1 bila x < 80.
Fungsi skor rasio (non-persentase, nilai kecil lebih baik): S_r(v) = 5 × v_terbaik / v.

| Kriteria | Nilai x | Skor |
|---|---|---|
| G-1 | x = 100 × N(run C1a + C1b tanpa F-1, F-2, F-3, F-4, NT) / N(run C1a + C1b) | S(x) |
| G-2 | Tiga median dari C1 dan C2: t_det = t_pick,p − t_f; t_proc = t_cb_rx,p − t_curve,p dengan t_curve,p = t_pick,p + TMS × 0,14 / (M^0,02 − 1) dari arus terukur (kalau ada elemen 50, waktu definit 50); t_adapt = t_setelan_aktif − t_event (C2) | rata-rata S_r(t_det), S_r(t_proc), S_r(t_adapt) |
| G-3 | Laju salah trip FT = Σ FP / Σ (FP + TN) atas keputusan relai di C3a, C3b, C3c; lolos DP-2 bila FT ≤ 1 % | S(100 × (1 − FT)) |
| L-1 | x = 100 × N(run C1d tanpa F-3) / N(run C1d) | S(x) |
| L-2 | M = jumlah nilai tabel × 2 byte (fixed-point 16 bit); T_pc = waktu pra-komputasi | rata-rata S_r(M), S_r(T_pc) |
| L-3 | N_ulang = jumlah studi DS-1 per penempatan DER baru (LUT-1: 7 penetrasi × 3 beban = 21 + clustering ulang; LUT-2: 2 beban × 4 penetrasi = 8) | S_r(N_ulang) |
| D-1 | Untuk tiap kasus C1a: ΣT = Σ t_op,j atas semua relai di jalur gangguan, dihitung dari setelan dan arus gangguan terukur; d = rata-rata (ΣT_alt − ΣT_DS-1) / ΣT_DS-1 | DS-1 = 5; alternatif lain S_r(ΣT) = 5 × ΣT_DS-1 / ΣT_alt |
| D-2 | x = 100 × N(run C4 tanpa F-1, F-2, F-3, F-4, NT) / N(run C4) | S(x) |
| D-3 | DS-1: konvergen bila iterasi berhenti sebelum batas dan galat arus studi terhadap arus Simscape di relai < 5 %; DS-2: galat estimasi Thevenin RLS < 5 %; x = % perhitungan yang lolos | S(x) |

Rating per kriteria = bobot × skor; total = Σ rating (maksimum 5,00). Pemenang pasangan: total tertinggi; bila sama,
skor G-1 lalu G-3. Setiap persentase dilaporkan dengan selang Wilson 95 %.

## 5. Uji adaptability (C2), catatan teknis

Struktur run: keadaan A tunak dengan setelan untuk A; perubahan keadaan pada t_c = 0,5 s; data mengalir, setelan baru
dihitung lalu aktif pada t_a; gangguan pada t_f = t_c + Δ. Keluaran: t_adapt = t_a − t_c (G-2) dan jendela rentan
(Δ terkecil yang bebas kegagalan).

Panjang run: T = t_c + Δ + 3 s. Sesudah gangguan 3 s menangkap backup 51 sampai sekitar 2 s, t_cb 0,06 s dan
anti-islanding DER 2 s.

Time step: 1 ms di sekitar gangguan (galat waktu trip ≤ 2 ms, sekitar 1 % CTI; GOOSE 1 ms dan R-GOOSE 10 ms
terselesaikan). Pada fase adaptasi 10 ms cukup (latensi orde detik, galat sekitar 0,1 %; SV 4.000 sampel/s tetap
bilangan bulat per langkah).

## 6. Yang harus dibangun sebelum campaign

| Pekerjaan | Untuk |
|---|---|
| Gangguan LLG dan LLLG di skenario dan Fault Hunter | G-1 |
| Beban numerik (55 %, 85 %) di netlist dan fitur LUT | L-1 |
| Event di tengah run: DER masuk dan lepas, langkah beban | C2, C3 |
| Waktu komputasi unit pusat dan transaksi setelan (setelan dikirim lalu diaktifkan relai, grup cadangan) | C2, C3, C4 |
| Simulasi dua laju (10 ms lalu 1 ms) | C2, C3 |
| Derau pada vektor keadaan; pengali latensi per tier | C3 |
| DS-1 dengan optimasi linear TMS (perlu Optimization Toolbox atau solver LP sendiri) | D-1, kesesuaian DP-2 |
| DS-2 sesuai DP-2: estimasi Thevenin RLS lokal, Ip dari arus gangguan minimum ujung zona, TMS dari waktu target hilir + CTI | P-2 |
| LUT-1 memakai status GOOSE dan beban SV (bukan vektor keadaan Tier II) | P-1, kesesuaian DP-2 |
| Fault Hunter: CTI dari pers. 2.3, NT dihitung salah trip, keluaran G-2 (t_det, t_proc, t_adapt) | Semua |
| Runner campaign: urut per struktur, parfor 2 worker, resume, ringkasan per run | Semua |

## 7. Keputusan yang menunggu pengguna

1. CTI untuk F-3 dan L-1: 0,3 s (pers. 2.3, teks DP-2 0,3 sampai 0,4 s) atau tetap 0,2 s seperti SimRELAY 1.
2. NT ikut dihitung sebagai kegagalan G-1 (diusulkan ya, karena salah trip).
3. F-6 hanya dilaporkan, tidak masuk G-1 (tidak ada di Tabel 2.2 DP-2).
4. Rencana penuh (sekitar 75 jam), ringan (sekitar 53 jam), atau mode sweep satu blok (sekitar 39 jam).

## 8. Penyimpangan PoC dari DP-2

| Hal | DP-2 | PoC SimRELAY 2 |
|---|---|---|
| DS-1 TMS | Optimasi linear | Iterasi titik tetap |
| DS-2 | Thevenin lokal RLS | Pickup dari beban terukur, blokir 50 lewat R-GOOSE |
| LUT-1 data | GOOSE dan SV | Vektor keadaan Tier II |
| CTI | 0,3 sampai 0,4 s | Setelan 0,3 s, Fault Hunter 0,2 s |
| Jenis gangguan | LG, LLG, LLLG, LLL | LG dan LLL |
| Sampel kasus | Representatif | 150 kasus gagal pilihan (tidak boleh untuk persentase G-1) |
