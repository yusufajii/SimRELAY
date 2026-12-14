# Algoritma campaign seleksi DP-2 di SimRELAY 2

Ditulis 7 Desember 2026. Dokumen ini menjelaskan secara rinci bagaimana campaign seleksi alternatif DP-2 dijalankan,
langkah demi langkah, dari pembangkitan test case sampai skor akhir. Rencana jumlah run dan estimasi waktu ada di
`CAMPAIGN_SR2.md`; hasil PoC yang menjadi dasar ada di `POC.md`; skema komunikasi per tier ada di
`PROPOSAL_KOMUNIKASI_RESILIEN.md`.

**Status.** Campaign belum dijalankan. Setiap bagian di bawah ditandai:
- **[ADA]** sudah ada di kode dan sudah dipakai di PoC (759 run) atau batch DEMO1 (72 run);
- **[RENCANA]** belum dibangun; isinya rancangan yang diusulkan dan perlu disetujui pengguna.

---

## 1. Gambaran alur

Campaign adalah perulangan atas tiga indeks: **test case** (keadaan jaringan dan gangguan), **skema proteksi**
(alternatif DP-2), dan **kondisi komunikasi**. Setiap kombinasi menjadi satu run SimRELAY 2. Hasil semua run dinilai
oleh Fault Hunter lalu diringkas menjadi skor kriteria DP-2.

```
 [1] Generator test case        faktor DP-2 (DER, penetrasi, beban, bus, jenis gangguan, Rf, event, gangguan data)
          |                     -> daftar kasus deterministik, tiap kasus punya ID tetap
 [2] Translasi ke skenario      kasus -> sr2_scenario (DER, beban, gangguan, waktu, tier)
          |
 [3] Setelan per skema          BASE, DS-1, DS-2, LUT-1, LUT-2 -> setelan OCR tiap IED (+ grup, transfer trip)
          |
 [4] Simulasi satu run          Simscape fasor 20 kV 50 Hz + lingkungan SIL (MU, SV, link, DUT OCR, GOOSE, CB)
          |
 [5] Fault Hunter               jalur gangguan, primary/backup, anchor -> kode F-1..F-6, NT, matriks konfusi
          |
 [6] Agregasi dan skor          G-1, G-2, G-3, L-1..L-3, D-1..D-3 -> skor 1..5 x bobot -> pemenang pasangan
```

Runner [ADA, untuk PoC] `sr2/matlab/poc/poc_run.m` menjalankan langkah 2 sampai 5 untuk satu kasus dan menyimpan satu
rekaman JSON per run. Runner campaign [RENCANA] memakai inti yang sama dengan generator kasus baru, resume, dan
ringkasan per campaign.

---

## 2. Langkah 1: generator test case

### 2.1 Faktor

| Faktor | Nilai | Keterangan |
|---|---|---|
| Penempatan DER (13) | Grid: SG@806, SG@828, SG@840, SG@848, SG@B03, GFL@806, GFL@828, GFL@840, GFL@848, GFL@B03; pulau: ISL@806, ISL@840, ISL@848 | SG dan GFL lewat trafo YgD; ISL = GFM di 824 (60 %) + GFL di lokasi (40 %, DYg), pulau sejak t = 0 |
| Penetrasi | Titik desain 20, 40, 60, 80, 100, 120 %; di antara titik 30, 70, 110 %; di luar desain 150 % | Persen beban puncak Feeder A 1.769 kW |
| Beban | Titik desain 40, 70, 100 %; di antara titik 55, 85 % | |
| Bus gangguan | 812, 830, 834, 848, B04; 822 (hanya LG) | |
| Jenis gangguan | LG, LLG, LLLG, LLL | Jenis DP-2 |
| Rf | 0 dan 20 ohm untuk LG dan LLG; 0 untuk LLLG dan LLL | |

**Varian gangguan (32).** Untuk setiap bus b dari {812, 830, 834, 848, B04}: LG Rf 0, LG Rf 20, LLG Rf 0, LLG Rf 20,
LLLG, LLL (6 varian), sehingga 5 × 6 = 30; ditambah 822 LG Rf 0 dan 822 LG Rf 20. Urutan daftar ini tetap dan
menjadi indeks varian v = 1..32.

**Varian inti (8)** yang dipakai C1d dan C4: bus {812, 834, 848, B04} × {LG Rf 0, LLL}.

### 2.2 C1a: keadaan grid, susunan Latin square [RENCANA]

Tujuannya agar 10 penempatan × 6 penetrasi × 3 beban (180 keadaan) terwakili tanpa menjalankan semuanya. Setiap
penempatan mendapat 3 keadaan (penetrasi, beban). Konstruksi deterministik yang diusulkan:

1. Beri indeks penempatan grid k = 0..9 (urutan tabel 2.1), penetrasi desain i = 0..5 (20 sampai 120 %), beban
   desain l = 0..2 (40, 70, 100 %).
2. Untuk slot s = 3k + m (m = 0, 1, 2), hitung
   - i(s) = s mod 6,
   - l(s) = (s + floor(s / 6)) mod 3.
3. Keadaan slot s adalah (penempatan k, penetrasi i(s), beban l(s)).

Sifat yang dijamin konstruksi ini (s = 0..29):
- setiap penetrasi muncul tepat 5 kali dan setiap beban tepat 10 kali;
- ke-18 pasangan (penetrasi, beban) semuanya muncul (blok s = 0..17 sudah mencakup semuanya);
- satu penempatan selalu mendapat tiga penetrasi yang berbeda.

Kasus C1a = 30 keadaan × 32 varian gangguan = **960 kasus**, dijalankan pada 5 skema = 4.800 run.

### 2.3 Kelompok lain

| Kelompok | Konstruksi | Kasus | Skema | Run |
|---|---|---|---|---|
| C1b pulau | 3 lokasi ISL × penetrasi {60, 120} × 21 varian Rf 0 (5 bus × {LG, LLG, LLLG, LLL} + 822 LG) | 126 | 5 | 630 |
| C1c anchor | Tanpa DER: 3 beban desain × 32 varian | 96 | BASE | 96 |
| C1d di antara titik (L-1) | 10 penempatan grid × penetrasi {30, 70, 110} × beban {55, 85} × 8 varian inti | 480 | LUT-1, LUT-2 | 960 |
| C2 dinamis (G-2) | 6 pasangan (keadaan, gangguan) × 3 event × 8 nilai Δ (bagian 2.4) | 144 | 5 | 720 |
| C3a dinamis dengan gangguan data | 6 pasangan × 2 event × Δ {0,5; 2; 10 s} × 4 gangguan data | 144 | 4 | 576 |
| C3b tanpa gangguan listrik | 6 pasangan × 2 event × 4 gangguan data, run 20 s setelah event | 48 | 4 | 192 |
| C3c di luar desain | 18 keadaan × 8 varian inti (bagian 2.5) | 144 | 4 | 576 |
| C4 tanpa komunikasi (D-2) | 24 kasus C1a per penempatan × 10 penempatan, semua link tier mati | 240 | DS-1, DS-2 | 480 |
| **Total** | | | | **9.030** |

Skema "4" pada C3 berarti DS-1, DS-2, LUT-1, LUT-2 (BASE tidak memakai komunikasi sehingga tidak diuji G-3).

### 2.4 C2: pemilihan pasangan dan event [RENCANA]

**Pemilihan 6 pasangan (keadaan, gangguan)** dari hasil C1a, dilakukan otomatis setelah C1a selesai:
1. Untuk setiap kasus C1a hitung besar perubahan setelan DS-1 terhadap BASE:
   ΔS = Σ_j ( |p51_j − p51_j^BASE| / p51_j^BASE + |TMS_j − TMS_j^BASE| / TMS_j^BASE ).
2. Ambil hanya kasus yang BASE-nya gagal (kode apa pun selain F-6).
3. Bagi ke tiga kelompok: SG dekat gangguan (DER di jalur gangguan), GFL jauh dari gangguan, DER di Feeder B.
4. Dari tiap kelompok ambil dua kasus dengan ΔS terbesar: satu LG dan satu LLL. Bila tidak ada kandidat, ambil ΔS
   terbesar berikutnya tanpa syarat jenis gangguan.

**Tiga event** pada setiap pasangan: DER masuk (`connect_at`), DER lepas (`trip_at`), beban naik dari 40 ke 100 %.
Event DER sudah ada [ADA]; langkah beban belum [RENCANA].

**Struktur waktu satu run dinamis:**
- t_c = 0,5 s: event terjadi;
- unit pusat P (bila ada di tier) membaca perubahan, menghitung setelan baru, mengirim grup setelan; relai
  mengaktifkannya pada t_a;
- t_f = t_c + Δ: gangguan mulai, Δ ∈ {0,05; 0,2; 0,5; 1; 2; 5; 10; 20 s};
- T = t_c + Δ + 3 s: akhir run (cukup untuk backup 51 sekitar 2 s, buka CB 0,06 s, anti-islanding DER 2 s).

Keluaran: t_adapt = t_a − t_c untuk G-2, dan **jendela rentan** = Δ terkecil yang bebas kegagalan.

### 2.5 C3: gangguan data dan di luar desain [RENCANA]

Empat gangguan data (dipakai C3a dan C3b):

| Kode | Gangguan | Penerapan |
|---|---|---|
| D1 | Latensi × 3 | Latensi setiap link tier dikali 3 |
| D2 | Hilang 10 % | Peluang hilang setiap pesan 0,1 |
| D3 | Hilang 30 % | Peluang hilang setiap pesan 0,3 |
| D4 | Derau | SV: derau Gauss σ = 1 % arus nominal titik ukur; vektor keadaan: derau 5 % pada setiap nilai analog |

Hilang dan jitter memakai `RandStream('mt19937ar')` dengan seed tetap per run: seed = hash(ID kasus, skema, kode
gangguan), sehingga run dapat diulang persis.

C3c di luar desain: SG dan GFL di 824 dan 890 × penetrasi {60, 120} % (8 keadaan) dan 10 penempatan grid pada
penetrasi 150 % (10 keadaan), masing-masing dengan 8 varian inti.

### 2.6 C4: sampel tanpa komunikasi [RENCANA]

Dari 96 kasus C1a per penempatan (3 keadaan × 32 varian) diambil 24: 3 keadaan × 8 varian inti. Semua link tier
dimatikan sepanjang run (outage dari 0 sampai T). DS-1 memakai **grup cadangan**, yaitu setelan keadaan tanpa DER yang
tersimpan di relai; DS-2 tetap mengukur beban lokal tetapi tanpa blokir R-GOOSE dan tanpa transfer trip.

### 2.7 Identitas kasus

Setiap kasus diberi ID tetap `<campaign>-<penempatan>-<penetrasi>-<beban>-<varian>[-<event>-<Δ>][-<gangguan data>]`,
misalnya `C1a-SG840-P60-L70-V07`. ID inilah yang dipakai sebagai nama berkas rekaman, sehingga runner dapat melanjutkan
(resume) dengan melewati kasus yang rekamannya sudah ada.

---

## 3. Langkah 2: translasi kasus ke skenario [ADA, `poc_scenario.m`]

| Unsur kasus | Skenario SimRELAY 2 |
|---|---|
| Penempatan T@b, penetrasi p | DER1 di bus b, tipe SG atau GFL, S = 1.769 kW × p / 100 (kVA, faktor daya 1), trafo YgD |
| Pulau ISL@b, penetrasi p | DER1 GFM di 824 dengan 0,6 S, trafo YgD; DER2 GFL di b dengan 0,4 S, trafo DYg; `t_island = 0` |
| Beban | `load_level` 0,40 / 0,70 / 1,00 (beban numerik 0,55 dan 0,85 [RENCANA] untuk C1d) |
| Gangguan | bus, jenis (LG fasa a; LLG fasa ab; LLLG; LLL), Rf, `t_on` = 0,2 s (statis) atau t_f (dinamis) |
| Waktu | statis: T = 1,5 s, dt = 1 ms, inisialisasi 0,1 s |
| DUT | satu `sr2_dut_ocr` per IED (A1, A2, A3, L1, B1) dengan setelan skema |
| Tier | `sc.comm.tier` = I, II, III; gangguan data C3 dan outage C4 ditulis ke `sc.comm` |

Catatan: di jaringan 20 kV tiga kawat, semua lateral sudah tiga fasa, jadi "822 lateral satu fasa" pada rencana hanya
berarti bus 822 dipakai untuk gangguan LG.

---

## 4. Langkah 3: setelan per skema

Inti relai sama untuk semua skema (bagian 5.3); skema hanya menentukan **nilai setelan** dan **tier komunikasi**.
Variabel desain DP-2 adalah Ip (pickup) dan TMS. Setiap IED j punya: p51, TMS_P, p50 (fasa), n51, TMS_N, n50 (tanah,
3I0), dan opsi tt (transfer trip).

Notasi: I_L,j arus beban fasa terbesar di j; I_0,j arus residual 3I0 saat beban; k1(M) = 0,14 / (M^0,02 − 1) kurva IEC
standard inverse, sehingga t_op = TMS × k1(I / Ip).

### 4.1 BASE [ADA, `poc_settings('base')`]

Setelan beku, dihitung sekali pada beban puncak tanpa DER.
1. Studi hubung singkat (`poc_study`): arus di setiap IED untuk gangguan LLL dan LG Rf 0 di setiap bus.
2. Pickup: p51_j = max(1,5 I_L,j; 10 A); n51_j = max(2 I_0,j; 0,75 I_L,j; 6 A).
3. Elemen 50 hanya pada relai hulu tiap pasangan (A2–A3, A1–A2, A1–L1): p50_u = 1,25 × arus fasa di u untuk LLL di
   lokasi relai hilir d; n50_u = 1,25 × 3I0 di u untuk LG di lokasi yang sama.
4. TMS dari hilir ke hulu (urutan A3, L1, B1, A2, A1), minimum 0,05 (B1 0,10): untuk setiap gangguan k di zona hilir d
   dan setiap elemen e (fasa, tanah),
   - t_d = 0,02 s bila elemen 50 d bekerja, selainnya TMS_d × k1(I_d / Ip_d);
   - TMS_u ≥ (t_d + CTI) / k1(I_u / Ip_u), dengan CTI = 0,3 s;
   - TMS_u diambil nilai terbesar dari semua syarat, dibulatkan ke atas 0,01.

### 4.2 DS-1: studi terpusat keadaan sekarang [ADA, `poc_settings('ds1')`]

Unit pusat P menghitung setelan untuk keadaan jaringan saat ini (DER, beban, pulau).
1. **Studi.** `poc_study` pada keadaan sekarang dengan DER di titik kerja sebelum gangguan: SG dan GFM sebagai E di
   belakang impedansinya (GFM dibatasi imax), GFL sebagai sumber arus dengan aturan FRT; diselesaikan dengan iterasi
   titik tetap pada solver nodal independen. Gangguan: LLL Rf 0 dan LG Rf {0, 20} ohm di setiap bus. Studi yang sama
   pada keadaan tanpa DER (C0) dipakai sebagai acuan.
2. **Pickup.** p51 = max(1,5 max(I_L, I_L^C0); 10 A) dan n51 = max(2 I_0; 0,5 p51; 6 A), jadi tidak pernah di bawah
   beban tanpa DER (DER bisa lepas kapan saja).
3. **Kenaikan pickup terhadap arus balik.** Untuk relai j dan elemen e: rev_j,e = arus terbesar yang dilihat j untuk
   gangguan di luar jalurnya; zmin_j,e = arus terkecil untuk gangguan yang primernya j. Bila rev > pickup, pickup baru
   = ceil(1,1 rev) asal 1,5 × pickup baru ≤ zmin (margin ke gangguan zonanya tetap 1,5). Bila tidak, pickup tidak
   diubah dan konflik dicatat.
4. **Elemen 50** relai hulu tiap pasangan: max(1,25 × arus terbesar untuk gangguan di lokasi relai hilir; 1,1 rev).
5. **Batas kecepatan (uji F-1).** Untuk setiap gangguan studi, t_ref = waktu primer BASE pada keadaan tanpa DER;
   batas atas waktu primer = 0,9 × max(2 t_ref; t_ref + 0,2 s); ini menjadi batas atas TMS relai primer, Tup.
6. **TMS dengan iterasi titik tetap.** Mulai TMS = 0,05 untuk semua. Ulangi sampai berubah < 1e-6 (maks. 200 kali):
   - prioritas 1, koordinasi jalur: untuk relai berurutan (u hulu, d hilir) yang pickup pada gangguan k,
     TMS_u ≥ (t_d + CTI) / k1_u;
   - prioritas 2, sympathetic: untuk relai r di luar jalur yang pickup, TMS_r ≥ min((t_primer + CTI) / k1_r; Tup_r);
   - batas TMS 0,05 sampai 1,5.
   Lalu dibulatkan ke atas 0,01.
7. **Laporan.** Syarat yang tidak terpenuhi (koordinasi, sympathetic, kecepatan) dicatat di `rep.violations`, dan
   dicetak relai di Relay Output Window.

Penyimpangan dari DP-2: DP-2 menyebut optimasi linear TMS; kode memakai iterasi titik tetap (bagian 10).

### 4.3 DS-2: adaptasi lokal [ADA, `sr2_dut_ocr` opsi learn, relearn, blk, d50]

Mulai dari setelan BASE, lalu relai sendiri:
1. Mengukur arus beban fasa terbesar dan residual sampai t = 0,1 s (`learn`), lalu menaikkan p51 = 1,5 × beban
   terukur dan n51 = 2 × residual, tidak pernah di bawah BASE. Pengukuran diulang tiap 1 s (`relearn`); jendela yang
   berisi pickup 51 dibuang.
2. Elemen 50 diberi tunda definit 40 ms (`d50`) dan **diblokir** selama relai hilir melaporkan pickup, atau trip dengan
   CB masih tertutup (dataset BLK lewat R-GOOSE III-5, kode status 1 CB tertutup + 2 pickup + 4 trip).
3. Trip juga dikirim sebagai transfer trip ke DER pasangan (III-6).

Penyimpangan dari DP-2: DP-2 menyebut estimasi Thevenin lokal dengan RLS; kode memakai pickup dari beban terukur dan
blokir 50 (bagian 10).

### 4.4 LUT-1: grup setelan hasil klaster [ADA, `poc_lut('build1')`, `('select1')`]

**Offline.**
1. Keadaan latih: 3 keadaan tanpa DER + 13 penempatan × penetrasi {20, 40, 60, 80, 90, 100, 120} × 3 beban
   = 276 keadaan.
2. Setelan DS-1 dihitung untuk setiap keadaan latih.
3. **Per IED** (bukan global): vektor setelannya sendiri (6 nilai) atas 276 keadaan diklaster dengan k-means (K = 4).
   Setiap grup = medoid klaster (setelan DS-1 dari satu keadaan latih nyata, sehingga konsisten secara fisik).
4. Relai menyimpan K grup dan tabel (fitur keadaan latih, nomor grup).

**Online.** Relai menerima vektor keadaan x (14 nilai: keluaran DER per lokasi {806, 828, 840, 848, B03, 824} dan
teknologi {SG, GFL} dalam per unit 1.769 kW, level beban 0,4 sampai 1,0, dan penanda pulau 0 atau 2), mencari keadaan
latih terdekat dengan jarak Euclid kuadrat Σ (F_k − x)², lalu mengaktifkan grup keadaan itu. Fitur tidak dinormalisasi
lebih lanjut; skala per unit dipilih supaya bobotnya sebanding. Di Tier II
relai memilih sendiri; di Tier III pemilihan dilakukan P lalu dikirim sebagai perintah grup (MMS).

### 4.5 LUT-2: interpolasi kisi [ADA, `poc_lut('build2')`, `('select2')`]

**Offline.** Untuk setiap penempatan: setelan DS-1 pada titik kisi beban {40, 100} % × penetrasi {0, 50, 100, 150} %
(pulau: penetrasi {20, 70, 120} %).

**Online (P).** Untuk beban x dan penetrasi y, setiap setelan s (pickup dan TMS) diinterpolasi bilinear:

```
s(x, y) = s11 (x2 − x)(y2 − y) + s21 (x − x1)(y2 − y) + s12 (x2 − x)(y − y1) + s22 (x − x1)(y − y1)
          --------------------------------------------------------------------------------------------
                                          (x2 − x1)(y2 − y1)
```

dengan (x1, x2) dan (y1, y2) titik kisi yang mengapit; di luar kisi nilainya dijepit ke tepi. P mengirim setelan ke
relai; trip juga dikirim sebagai transfer trip.

### 4.6 Unit pusat P untuk run dinamis [ADA, `adapt_unit` di `sr2_step.m`]

1. P menerima laporan status DER (MMS RPT, III-7).
2. Saat status berubah, P menunggu **waktu komputasi skema** (diukur saat run disiapkan dengan kode yang sama: DS-1
   sekitar 1,6 sampai 3,1 s di PC ini, LUT sekitar 0,01 s).
3. P mengirim grup setelan baru (dataset SG, MMS Operate) ke tiap relai; relai mengaktifkannya saat perintah tiba
   (progres 51 dipertahankan).
4. t_a = waktu relai terakhir mengaktifkan setelan baru; t_adapt = t_a − t_c.

Keterbatasan saat ini: P baru membaca status DER, belum beban.

---

## 5. Langkah 4: simulasi satu run [ADA, `sr2_run.m`, `sr2_step.m`]

### 5.1 Jaringan

IEEE 34 bus 20 kV 50 Hz, Simscape Electrical mode fasor, dt = 1 ms. GI 150/20 kV 30 MVA YNyn0(d), NGR 40 ohm, setpoint
busbar 1,05 pu; impedansi saluran dari geometri (Carson, tiga kawat); beban delta impedansi konstan; tap regulator
disetel sekali pada beban puncak. Rincian di `SIMRELAY2_STAGE1.md`.

### 5.2 Urutan dalam satu langkah solver

1. Simscape menyelesaikan jaringan; keluaran fasor tegangan bus dan arus semua titik ukur.
2. **Plant:** kontrol dan proteksi DER (SG, GFL, GFM; ride-through dan anti-islanding IEEE 1547), event terjadwal
   (DER masuk atau lepas, CB), gangguan mulai atau padam, kontak CB yang jatuh tempo.
3. **Merging unit:** fasor di tiap IED diubah menjadi 4 sampel SV per langkah (80 sampel per siklus), interpolasi
   linear fasor dalam langkah, kuantisasi 9-2 LE (1 mA, 10 mV), derau bila C3 D4.
4. **Link SV** ke DUT (latensi, jitter, hilang).
5. **Jaringan komunikasi tier** (`sr2_comm_step`): handler GOOSE, R-GOOSE, MMS, IEC 104, DLMS, Oracle mengantar
   dataset yang tiba pada langkah ini.
6. **DUT OCR** di tiap IED (bagian 5.3), lalu dataset keluarannya dipublikasikan lewat GOOSE (pola retransmisi 8-1).
7. **Antarmuka CB** menerima GOOSE trip; kontak membuka t_cb = 60 ms setelah pesan tiba; alarm supervisi bila GOOSE
   diam melewati time allowed to live.
8. Keluaran (status CB, sumber) masuk ke Simscape pada langkah berikutnya lewat Unit Delay.

### 5.3 Algoritma relai OCR (DUT) [ADA, `sr2_dut_ocr.m`]

Ditulis dengan aturan FPGA (ukuran tetap, tabel, tanpa fungsi toolbox di langkah).
1. **Fasor:** DFT rekursif satu siklus (80 titik) pada IA, IB, IC, IN dari SV; besaran dibandingkan dalam bentuk
   kuadrat (|X|²), tanpa akar.
2. **51 (fasa per fasa, dan tanah pada IN):** M² = |I|² / Ip². Bila M > 1, progres += dt / t_op(M); selainnya progres
   = 0 (reset seketika). Laju (M^0,02 − 1) / 0,14 dibaca dari tabel 64 titik atas M² (titik logaritmik, interpolasi
   linear, pencarian biner), sehingga tidak ada fungsi pangkat. Trip saat progres ≥ 1.
3. **50:** trip seketika (atau setelah d50 di DS-2) bila |I| > p50 atau |3I0| > n50; DS-2 menahannya selama BLK aktif.
4. **Grup setelan:** perintah SG mengganti setelan; progres 51 dipertahankan.
5. **Keluaran:** pub.trip ke CB, pub.TT ke DER pasangan bila tt, ds.out ke Relay Output Window, ds.prog progres 51
   untuk penilaian near miss.

### 5.4 Kondisi komunikasi per campaign

| Campaign | Tier | Gangguan |
|---|---|---|
| C1, C2 | BASE: Tier I; DS-1, DS-2, LUT-2: Tier III; LUT-1: Tier II (atau III bila pengguna memutuskan semua di Tier III) | Tidak ada; latensi batas desain tanpa jitter |
| C3 | sama dengan C1 | D1 sampai D4 (bagian 2.5) |
| C4 | DS-1, DS-2 | Semua link tier outage 0 sampai T; DS-1 grup cadangan |

---

## 6. Langkah 5: Fault Hunter [ADA, `poc_hunter.m`; penyesuaian DP-2 RENCANA]

### 6.1 Data yang dipakai dari run

- t_on: waktu gangguan.
- trip_j: waktu keputusan trip DUT j; elem_j: elemen yang trip; since_j: waktu elemen itu pickup.
- cbo_j: waktu kontak CB j membuka (event CB_OPEN setelah t_on).
- pickup_j: ada record PICKUP atau TRIP j antara t_on dan pembukaan CB pertama.
- prog_j(t): progres 51 relai j.
- Arus gangguan If(t) dari pengukuran saklar gangguan.

### 6.2 Jalur gangguan, primary, backup

Jaringan radial: parent(b) = bus hulu b. Dari bus gangguan naik ke 800; setiap cabang yang memuat IED menambahkan IED
itu ke daftar `up`, urut dari yang terdekat. Primary P = up(1), backup B = up(2). Relai **hilir primary** (zona yang
ikut padam ketika P membuka) ditandai `dn`.

Jendela sah: win_j = trip_j ada, t_on ≤ trip_j ≤ T + 0,05 s, dan bukan NT.

### 6.3 Aturan kode

| Kode | Aturan (urutan evaluasi) |
|---|---|
| NT | j di luar jalur, trip oleh elemen 51 yang **sudah pickup sebelum t_on** dan tetap pickup sampai trip |
| F-1A | P tidak pickup selama gangguan (blinding) |
| F-1B | P pickup tetapi tidak ada relai yang trip dalam jendela (gangguan tidak dibersihkan) |
| F-1C | P trip, dan t_P − t_on > max(2 t_ref; t_ref + 0,2 s), t_ref = waktu P pada **anchor** (kasus tanpa DER dengan beban, Rf, bus, jenis gangguan yang sama, setelan BASE) |
| F-6 | setelah CB pertama di jalur membuka (t_cut), arus gangguan 0,1 s kemudian masih > 1 A (backfeed DER); dicatat lama backfeed |
| F-2 | j di luar jalur trip selama gangguan dan zonanya **tetap bertegangan** setelah P membersihkan gangguan (sympathetic) |
| F-2D | j di hilir P trip; zonanya padam juga oleh P, jadi **informasi saja** (tidak masuk kode, tidak dihitung salah trip) |
| F-3 | untuk setiap relai hulu U di jalur: U trip sebelum P, atau t_U − t_P < CTI; atau (near miss) U = B tidak trip tetapi sisa waktunya saat P trip < CTI |

**Sisa waktu backup (near miss).** Pada saat t_P, ambil progres backup p(t_P) dan p(t_P − 10 langkah); laju = selisih
progres / selisih waktu; sisa = (1 − p(t_P)) / laju. F-3 bila sisa < CTI.

**Matriks konfusi per relai.** Harus trip: P, atau B bila P gagal (P tidak trip dalam jendela). Trip dihitung bila win_j
dan bukan F-2D. TP = harus dan trip; FN = harus dan tidak trip; FP = tidak harus dan trip; TN = sisanya.
Dependability = TP / (TP + FN), security = TN / (TN + FP).

### 6.4 Penyesuaian untuk campaign DP-2 [RENCANA, menunggu keputusan pengguna]

| Hal | Kode sekarang | Usulan campaign |
|---|---|---|
| CTI F-3 | 0,2 s | 0,3 s (pers. 2.3 DP-2), atau tetap 0,2 s |
| NT | kode kegagalan | tetap dihitung kegagalan G-1 |
| F-6 | kode kegagalan | hanya dilaporkan, tidak masuk G-1 (tidak ada di Tabel 2.2 DP-2) |
| F-4 | tidak diperiksa | tetap tidak berlaku (OCR non-directional) |
| Anchor pulau | tidak ada (F-1C tidak dinilai) | tetap; F-1A dan F-1B tetap dinilai |
| Keluaran G-2 | belum | t_det, t_proc, t_adapt per run (bagian 7) |

---

## 7. Langkah 6: agregasi dan skor DP-2 [RENCANA]

### 7.1 Fungsi skor

- Skor persentase: S(x) = 5 bila x ≥ 99; 4 bila 95 ≤ x < 99; 3 bila 90 ≤ x < 95; 2 bila 80 ≤ x < 90; 1 bila x < 80.
- Skor rasio (nilai kecil lebih baik): S_r(v) = 5 × v_terbaik / v, dengan v_terbaik nilai terkecil di antara alternatif
  yang dibandingkan.

### 7.2 Kriteria

| Kriteria | Data | Nilai | Skor |
|---|---|---|---|
| G-1 | C1a + C1b | x = 100 × N(run tanpa F-1, F-2, F-3, F-4, NT) / N(run) | S(x) |
| G-2 | C1 dan C2 | median t_det = t_pick,P − t_on; median t_proc = t_rx,CB − t_curve,P dengan t_curve,P = t_pick,P + TMS × k1(M) dari arus terukur (atau waktu definit 50); median t_adapt (C2) | rata-rata S_r atas ketiganya |
| G-3 | C3a, C3b, C3c | FT = Σ FP / Σ (FP + TN) atas semua keputusan relai; lolos DP-2 bila FT ≤ 1 % | S(100 × (1 − FT)) |
| L-1 | C1d | x = 100 × N(run tanpa F-3) / N(run) | S(x) |
| L-2 | offline | M = jumlah nilai tabel × 2 byte (fixed-point 16 bit); T_pc = waktu pra-komputasi | rata-rata S_r(M), S_r(T_pc) |
| L-3 | offline | N_ulang = studi DS-1 per penempatan DER baru (LUT-1: 21 + klaster ulang; LUT-2: 8) | S_r(N_ulang) |
| D-1 | C1a | ΣT = Σ t_op,j relai di jalur dari setelan dan arus terukur; d = rata-rata (ΣT_alt − ΣT_DS-1) / ΣT_DS-1 | DS-1 = 5; lainnya 5 × ΣT_DS-1 / ΣT_alt |
| D-2 | C4 | x = 100 × N(run tanpa F-1, F-2, F-3, F-4, NT) / N(run) | S(x) |
| D-3 | log studi | DS-1: iterasi berhenti sebelum batas dan galat arus studi terhadap Simscape < 5 %; DS-2: galat estimasi < 5 % | S(% lolos) |

### 7.3 Rating dan pemenang

1. Rating kriteria = bobot × skor; bobot G-1 25 %, kriteria lain 15 % (G-2, G-3, dan tiga kriteria khusus pasangan).
2. Total = Σ rating, maksimum 5,00.
3. Pemenang pasangan P-1 (LUT-1 vs LUT-2) dan P-2 (DS-1 vs DS-2): total tertinggi; bila sama, skor G-1 lalu G-3.
4. BASE dilaporkan sebagai pembanding, tidak ikut seleksi.

### 7.4 Selang kepercayaan

Setiap persentase p dari n run dilaporkan dengan selang Wilson 95 % (z = 1,96):

```
         p + z²/(2n) ± z √( p(1 − p)/n + z²/(4n²) )
batas = --------------------------------------------
                       1 + z²/n
```

Dengan 1.086 kasus G-1 per skema, setengah lebar selang sekitar 1,3 % pada p = 0,95 dan 1,8 % pada p = 0,90. Bila
selang melintasi batas skor (80, 90, 95, 99 %), hal itu disebut eksplisit di laporan.

---

## 8. Runner [PoC ADA, campaign RENCANA]

```
fungsi CAMPAIGN(daftar_kelompok, nw):
    setelan_BASE <- muat atau hitung sekali (poc_settings 'base', beban puncak)
    tabel LUT-1, LUT-2 <- muat atau bangun offline (poc_lut build1, build2)
    untuk setiap kelompok G di daftar_kelompok:
        kasus <- GENERATOR(G)                              # bagian 2, deterministik
        tugas <- {(kasus, skema, kondisi_kom)} untuk skema dan kondisi milik G
        buang tugas yang rekamannya sudah ada               # resume
        urutkan tugas menurut kunci struktur model (penempatan DER | bus | jenis gangguan)
        bagi tugas menjadi nw blok berurutan                # tiap worker menyimpan model Simscape-nya
        parfor setiap blok:
            untuk setiap tugas (c, s, k) di blok:
                sc <- TRANSLASI(c, k)                       # bagian 3
                [S, tier] <- SETELAN(s, c)                  # bagian 4, waktu dicatat
                R <- SIMULASI(sc dengan S dan tier)         # bagian 5
                anchor <- rekaman BASE kasus tanpa DER yang sepadan
                H <- FAULT_HUNTER(R, anchor)                # bagian 6
                simpan rekaman(c, s, k, H, S, waktu)        # sekitar 1,3 KB JSON
    ringkasan <- AGREGASI(semua rekaman)                    # bagian 7
```

Hal teknis:
- **Urutan anchor.** C1c (anchor tanpa DER) dijalankan lebih dulu, karena F-1C membutuhkan t_ref dari anchor.
- **Kunci struktur.** Kasus dengan penempatan DER, bus gangguan, dan jenis gangguan yang sama memakai model Simscape yang
  sama, cukup diperbarui nilainya (`sr2_update`), tanpa build ulang (sekitar 13 s per build).
- **Paralel.** parfor 2 worker (RAM 7,7 GB; satu sesi Simulink sekitar 1,5 sampai 2 GB); folder cache Simulink
  terpisah per worker.
- **Rekaman per run:** ID kasus, skema, tier, faktor kasus, kode, subkode, temuan, waktu trip setiap relai, primary,
  backup, matriks konfusi, dependability, security, setelan yang dipakai, laporan skema, waktu setelan, waktu run.
  Gelombang tidak disimpan kecuali diminta.
- **Kesalahan.** Run yang gagal disimpan dengan kode ERR dan pesan galatnya, lalu dihitung terpisah (tidak dihitung
  lolos atau gagal).
- **Pilot.** 40 run (8 per campaign dan skema) sebelum campaign, untuk mengkalibrasi biaya per langkah c_langkah.

### 8.1 Estimasi waktu

Model biaya: t_run = t_build (bila struktur baru) + t_setelan + N_langkah × c_langkah, dengan t_build sekitar 13 s,
t_setelan DS-1 median 1,9 s, c_langkah sekitar 30 ms per worker (2 worker). Run statis 1,6 s = 1.600 langkah, sekitar
50 s. Run dinamis memakai dua laju: 10 ms sampai t_f − 0,1 s, lalu 1 ms.

| Campaign | Run | Waktu (2 worker) |
|---|---|---|
| C1 | 6.486 | sekitar 45 jam |
| C2 | 720 | sekitar 11 jam |
| C3 | 1.344 | sekitar 14 jam |
| C4 | 480 | sekitar 3,5 jam |
| Build model | sekitar 900 struktur | sekitar 1,6 jam |
| **Total** | **9.030** | **sekitar 75 jam** |

Varian ringan (Rf 20 hanya untuk LG, Δ lima nilai): sekitar 6.360 run, sekitar 53 jam.

---

## 9. Status implementasi

| Komponen | Status | Lokasi |
|---|---|---|
| Jaringan 20 kV, lingkungan SIL, tier komunikasi | ADA | `sr2/matlab`, `SIMRELAY2_STAGE1.md` |
| DUT OCR (FPGA style), DS-2 lokal, grup setelan | ADA | `sr2/matlab/dut/sr2_dut_ocr.m` |
| BASE, DS-1, LUT-1, LUT-2 | ADA | `sr2/matlab/poc/poc_settings.m`, `poc_lut.m`, `poc_scheme.m` |
| Unit pusat P, event DER di tengah run, t_adapt | ADA | `sr2_step.m` (`adapt_unit`) |
| Fault Hunter (NT, F-1A/B/C, F-2, F-2D, F-3, F-6, konfusi) | ADA | `sr2/matlab/poc/poc_hunter.m` |
| Runner per kasus dan batch paralel dengan resume | ADA (PoC) | `sr2/matlab/poc/poc_run.m` |
| Gangguan LLG dan LLLG di Fault Hunter dan setelan studi | RENCANA | |
| Beban numerik 55 % dan 85 % | RENCANA | |
| Langkah beban di tengah run; P membaca beban | RENCANA | |
| Simulasi dua laju | RENCANA | |
| Derau vektor keadaan, pengali latensi, outage total C4, grup cadangan DS-1 | RENCANA | |
| DS-1 optimasi linear TMS (sesuai DP-2) | RENCANA | |
| DS-2 estimasi Thevenin RLS (sesuai DP-2) | RENCANA | |
| LUT-1 memakai status GOOSE dan beban SV (sesuai DP-2) | RENCANA | |
| Generator kasus C1 sampai C4, ID kasus, runner campaign, agregasi skor | RENCANA | |
| Keluaran G-2 (t_det, t_proc) di Fault Hunter | RENCANA | |

## 10. Penyimpangan dari DP-2 yang harus disebut di laporan

| Hal | DP-2 | SimRELAY 2 sekarang |
|---|---|---|
| DS-1 TMS | Optimasi linear | Iterasi titik tetap dengan prioritas |
| DS-2 | Thevenin lokal RLS | Pickup dari beban terukur, blokir 50 lewat R-GOOSE |
| LUT-1 data | GOOSE dan SV | Vektor keadaan Tier II |
| CTI | 0,3 sampai 0,4 s | Setelan 0,3 s, Fault Hunter 0,2 s |
| Jenis gangguan | LG, LLG, LLLG, LLL | Setelan dan PoC hanya LG dan LLL |
| Fidelitas | MATLAB/Simulink | Fasor 50 Hz; SV disintesis dari fasor (tanpa DC offset, harmonik, saturasi CT) |
| AI-1 sampai AI-4 | Bagian seleksi | Belum dibuat, belum masuk campaign |

## 11. Keputusan yang menunggu pengguna

1. CTI F-3 dan L-1: 0,3 s atau 0,2 s.
2. NT dihitung kegagalan G-1 (diusulkan ya).
3. F-6 hanya dilaporkan (diusulkan ya).
4. Ukuran: rencana penuh (sekitar 75 jam), ringan (sekitar 53 jam), atau mode sweep satu blok (sekitar 39 jam).
5. Tier LUT-1 di campaign: Tier II (sesuai DP-2) atau Tier III (seperti keputusan 30 November untuk demo).
6. Konstruksi Latin square bagian 2.2 dan aturan pemilihan pasangan C2 bagian 2.4 (usulan dokumen ini).
