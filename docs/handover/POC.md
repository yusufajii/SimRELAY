# Milestone PoC (proof of concept) di SimRELAY 2 (29 November 2026)

Konteks: presentasi ke dosen kurang dari 48 jam lagi. Campaign besar (M2) ditunda. PoC membuktikan bahwa
relai adaptif memperbaiki salah kerja yang ditemukan di campaign PoU, pada 150 kasus representatif.
**Seluruh PoC berjalan di SimRELAY 2** (MATLAB, `sr2/matlab`, jaringan 20 kV 50 Hz, SV, GOOSE, handler tier).
SimRELAY 1 hanya dipakai sebagai sumber data untuk memilih kasus (`results.jsonl` PoU).

## 1. Kasus: 150 kasus dari campaign PoU, kasus statis

Pemilih: `poc/select_cases.py` (deterministik, hanya membaca data PoU), hasil `poc/cases.json` dan `poc/cases.csv`.
Hanya kasus OCR (H1, H2, I), karena variabel desain DP-2 adalah Ip dan TMS relai arus lebih.

| Strata | Jumlah | Relai yang salah kerja di baseline PoU |
|---|---|---|
| F-1 blinding atau pembukaan terlambat | 25 | A1, A2, A3 |
| F-2 sympathetic trip | 35 | A3 (51N lewat jalur urutan nol trafo YgD), B1, A2 |
| F-3 miscoordination | 20 | A2 |
| NT nuisance trip | 20 | B1 |
| F-6 backfeed DER saja | 10 | bukan relai |
| OK operasi benar dengan DER | 25 | harus tetap benar |
| A0 anchor tanpa DER | 15 | harus tetap benar |

Ditambah 9 anchor tanpa DER (`ANC-01` sampai `ANC-09`) yang dibutuhkan penilaian F-1 tetapi tidak ada di strata A0.

Terjemahan ke `sr2_scenario` (`sr2/matlab/poc/poc_scenario.m`): DER = 1.769 kW x penetrasi di bus kandidat, SG atau
GFL lewat trafo YgD; armada pulau ISL@bus = GFM di 824 (60 %) dan GFL di bus (40 %, DYg), pulau sejak t = 0;
SLG menjadi LG fasa a, 3PH menjadi LLL; bus, Rf, dan level beban sama. Gangguan pada t = 0,2 s, run 1,5 s.
Kasus statis: warm start tier, setiap node memegang keadaan awal; setelan adaptif sudah aktif sejak t = 0.
Ketidakidealan komunikasi hanya berpengaruh pada pesan selama gangguan (GOOSE trip, R-GOOSE blokir, transfer trip).
Kasus dinamis (perubahan DER lalu gangguan) diputuskan pengguna tidak dipakai di PoC.

## 2. Skema yang diuji

Inti relai sama untuk semua skema: DUT `sr2/matlab/dut/sr2_dut_ocr.m` (50P/51P, 50N/51N, IEC SI, DFT satu siklus
dari library, tabel laju 64 titik, tanpa fungsi toolbox di langkah). Yang berbeda hanya setelan dan tier.

| Skema | Tier | Setelan | Tautan yang dipakai |
|---|---|---|---|
| BASE | I | beku: aturan SimRELAY 1 pada jaringan 20 kV tanpa DER, beban puncak | SV |
| DS-1 | III | unit pusat: studi hubung singkat keadaan sekarang dan koordinasi | SV, transfer trip III-6 |
| DS-2 | III | lokal: pickup dari arus beban yang diukur relai, 50 diblokir relai hilir (tunda 40 ms) | SV, R-GOOSE III-5, III-6 |
| LUT-1 | II | 4 grup setelan per IED (k-means atas setelan IED itu pada 276 keadaan latih DS-1); setiap IED memilih grupnya dari vektor keadaan | SV |
| LUT-2 | III | interpolasi bilinear DS-1 pada grid beban {40, 100} % x penetrasi {0, 50, 100, 150} % | SV, III-6 |

Aturan setelan (`sr2/matlab/poc/poc_settings.m`):
- BASE: 51P = max(1,5 I_beban, 10 A), 51N = max(2 x 3I0, 0,75 I_beban, 6 A), 50 hulu = 1,25 x arus gangguan di lokasi
  relai hilir, TMS dari hilir ke hulu dengan CTI 0,3 s (minimum 0,05; B1 0,10).
- DS-1: pickup dari arus beban keadaan sekarang dan tidak pernah di bawah arus beban tanpa DER; pickup 51 dinaikkan
  di atas arus balik DER bila margin ke gangguan zonanya tetap 1,5; 50 di atas arus balik; TMS terkecil (iterasi titik
  tetap) dengan prioritas: koordinasi jalur gangguan, lalu sympathetic sejauh syarat kecepatan mengizinkan, dengan
  syarat kecepatan primer 0,9 x max(2 t_ref, t_ref + 0,2 s) terhadap BASE tanpa DER (kriteria F-1).
- Studi hubung singkat unit pusat (`poc_study.m`, `poc_nodal.m`): solver nodal independen, DER pada titik kerja
  sebelum gangguan (SG dan GFM: E di belakang impedansinya, GFM dibatasi imax; GFL: sumber arus dengan aturan FRT),
  gangguan LLL dan LG di setiap bus; DS-1 memakai LG dengan Rf 0 dan 20 ohm (arus gangguan maksimum dan minimum),
  BASE hanya Rf 0 (aturan SimRELAY 1). Sekitar 1 sampai 3 s per keadaan.
- Versi pertama DS-1 (studi bolted saja) dijalankan pada 84 kasus lalu dibatalkan: 9 kasus mendapat kegagalan baru, 6
  di antaranya gangguan Rf 5 atau 20 ohm. Rekamannya disimpan di luar proyek; hasil di bagian 6 memakai versi Rf 0 dan 20.
- LUT-1 versi pertama memakai 4 grup global untuk seluruh jaringan; setelan B1 (hanya relevan untuk DER di B03)
  tenggelam. Diganti 4 grup per IED sebelum batch.

Perubahan lingkungan: transfer trip yang tiba di gateway DER kini membuat DER lepas setelah waktu buka CB 60 ms
(`sr2_step.m`, `sr2_state0.m`); sebelumnya pesan TT sampai tetapi DER tidak bereaksi.

## 3. Penilaian: Fault Hunter MATLAB

`sr2/matlab/poc/poc_hunter.m`, aturan Fault Hunter SimRELAY 1 yang berlaku untuk OCR: NT, F-1 (tidak pickup, tidak ada
yang membersihkan, atau trip lebih lambat dari max(2 t_anchor, t_anchor + 0,2 s)), F-2, F-3 (termasuk backup kurang
dari 0,2 s dari trip), F-6 (gangguan masih disuplai DER 0,1 s setelah CB jalur membuka), serta dependability dan
security. Anchor F-1 = rekaman BASE kasus tanpa DER dengan beban, Rf, bus, dan jenis gangguan yang sama.

## 4. Jumlah run dan cara menjalankan

159 run BASE dan 4 x 150 run algoritma = 759 run, sekitar 17 sampai 32 s per run di PC ini (2 core, 2 worker).

```
cd sr2/matlab; sr2_setup(); addpath poc
poc_run('batch', 'BASE', 'anchors', 2); poc_run('batch', 'BASE', 'der', 2);
net = sr2_tune_taps(sr2_network()); L = load('../../poc/sr2/settings_base.mat');
poc_lut('build1', net, L.S, 4); poc_lut('build2', net, L.S);
poc_chain({'DS-1', 'DS-2', 'LUT-1', 'LUT-2'}, 2);     % batch per skema, lalu poc_summary dan poc_figure
```

Rekaman: `poc/sr2/runs/<skema>/<poc_id>.json`; ringkasan: `poc/sr2/summary.md` dan `poc/sr2/summary_cases.csv`.

Dari UI (29 November 2026, malam): editor DoF 4, bagian `PoC`, field `Case` dan `Scheme`; atau preset `P1` sampai `P8`.
Setelan dihitung oleh `poc/poc_scheme.m`, kode yang sama dengan `poc_run`. Model Simulink kini menampilkan
setiap komponen sebagai blok (`MU`, `OCR`, `CB`, DER, `Communication network`, `Breakers and faults`; lihat
`SIMRELAY2_STAGE1.md` bagian 9). Model itu sekitar 2 kali lebih lambat; uji kesetaraan 9 run memberi hasil
identik dengan rekaman di atas, jadi 759 run tidak perlu diulang.

## 5. Keterbatasan yang harus disebut jujur

| Bagian | Dihitung oleh |
|---|---|
| Arus dan tegangan jaringan, DER, CB | Simscape (plant SimRELAY 2) |
| SV, GOOSE, R-GOOSE, MMS, IEC 104, transfer trip | lingkungan MATLAB SimRELAY 2 (handler tier) |
| Relai | kode DUT sendiri (`sr2_dut_ocr.m`) |
| Setelan DS-1, LUT-1, LUT-2 | studi hubung singkat buatan sendiri (solver nodal, model DER disederhanakan) |
| Penilaian | Fault Hunter buatan sendiri (port aturan SimRELAY 1) |

- Kasus PoU dibuat di jaringan 24,9 kV 60 Hz; di 20 kV 50 Hz sebagian kegagalan berubah jenis atau hilang. BASE
  dijalankan ulang di SimRELAY 2 dan perbandingan algoritma memakai BASE SimRELAY 2, bukan angka PoU.
- Keadaan kasus uji berada di grid latih LUT-1 (penetrasi dan beban sama), jadi galat LUT-1 hanya berasal dari
  pengelompokan menjadi 4 grup.
- Relai non-directional tidak bisa menghindari semua sympathetic trip bila arus balik DER sebanding dengan arus
  gangguan zona sendiri; itu butuh elemen directional (di luar variabel desain Ip dan TMS). Contoh terukur (PoC-043,
  GFL 1.061 kVA di B03 lewat YgD): untuk gangguan tanah di penyulang A, B1 melihat 3I0 sampai 805 A dari pentanahan
  trafo YgD, sedangkan gangguan tanah Rf 20 ohm di zonanya sendiri hanya 60 A. Di jaringan bertahanan pentanahan
  40 ohm, arus gangguan tanah hampir sama di sepanjang penyulang, sehingga 50N juga tidak bisa membedakan lokasi.
- F-6 berakhir hanya bila DER lepas; di Tier III itu lewat transfer trip, di Tier I dan II menunggu proteksi DER sendiri.
- Mesin fallback NORMAL, DEGRADED, LOCAL dan transaksi ganti grup setelan belum dimodelkan (tidak diperlukan pada kasus
  statis).

## 6. Hasil (29 November 2026, 759 run tanpa error)

Sumber: `poc/sr2/summary.md`, `poc/sr2/summary_cases.csv`, gambar `poc/sr2/fig_failures.png`. Gagal = kode apa pun
selain F-6. Perbandingan memakai BASE SimRELAY 2.

| Skema | Tier | Gagal | F-1 | F-2 | F-3 (near miss) | F-6 | NT | Diperbaiki | Baru | Dependability | Security |
|---|---|---|---|---|---|---|---|---|---|---|---|
| BASE | I | 96 (64 %) | 17 | 39 | 29 (0) | 20 | 18 | | | 0,797 | 0,928 |
| DS-1 | III | 54 (36 %) | 11 | 44 | 5 (5) | 8 | 0 | 66 | 23 | 0,927 | 0,907 |
| DS-2 | III | 77 (51 %) | 23 | 42 | 18 (18) | 6 | 0 | 33 | 13 | 0,887 | 0,923 |
| LUT-1 | II | 88 (59 %) | 10 | 56 | 43 (8) | 24 | 0 | 39 | 45 | 0,893 | 0,859 |
| LUT-2 | III | 56 (37 %) | 13 | 45 | 1 (1) | 9 | 0 | 65 | 21 | 0,933 | 0,908 |

Reproduksi kegagalan PoU dengan BASE di SimRELAY 2: F-3 20/20, F-6 10/10, F-2 26/35, NT 15/20, F-1 12/25; A0 15/15
tetap benar; 14 dari 25 kasus OK di PoU gagal di 20 kV.

Bacaan:
1. DS-1 dan LUT-2 (Tier III) memperbaiki hampir semua miscoordination (F-3 29 menjadi 5 dan 1, sisanya near miss) dan
   semua nuisance trip (NT 18 menjadi 0), dependability naik dari 0,80 ke 0,93. LUT-2 dengan 8 titik grid per armada
   hampir sama dengan DS-1 yang menghitung ulang setiap keadaan.
2. F-6 turun dari 20 menjadi 6 sampai 9 di Tier III karena transfer trip ke DER (III-6); di Tier II (LUT-1) tidak ada
   transfer trip, F-6 tetap 24.
3. F-2 tidak bisa diperbaiki skema mana pun (39 di BASE, 42 sampai 56 di skema adaptif). Penyebabnya terukur: arus balik
   DER dan arus urutan nol trafo YgD sebanding atau lebih besar dari arus gangguan zona relai sendiri (contoh PoC-043:
   805 A terhadap 60 A). Variabel Ip dan TMS tidak cukup; butuh elemen directional (67/67N) atau blokir berbasis arah.
   Security skema adaptif sedikit turun karena BASE kadang lolos dari F-2 berkat 50N yang membersihkan gangguan sangat
   cepat padahal setelan itu overreach.
4. DS-2 (lokal): NT hilang dan blokir 50 lewat R-GOOSE mencegah trip salah 50N, tetapi TMS tidak disetel ulang sehingga
   18 kasus tetap near miss F-3; blokir dari relai hilir yang ikut pickup karena arus balik DER memperlambat relai hulu
   (F-1 17 menjadi 23).
5. LUT-1 (Tier II, 4 grup per IED) memperburuk koordinasi (F-3 43, gagal di 5 dari 15 kasus A0): setiap IED memilih
   grupnya sendiri dan grup IED yang berbeda berasal dari keadaan latih yang berbeda. Versi 4 grup global kehilangan
   adaptasi B1. Dengan hanya 4 grup ada pilihan antara koordinasi dan adaptasi per relai.

Kesimpulan PoC: adaptasi setelan yang dihitung dari keadaan jaringan (DS-1, LUT-2) dengan komunikasi Tier III
mengurangi kasus gagal dari 64 % menjadi 36 sampai 37 %. Sisa kegagalan didominasi sympathetic trip yang memerlukan
fungsi directional, bukan hanya penyetelan ulang Ip dan TMS.
