# Proposal: skema komunikasi resilien untuk SimRELAY 2 (BELUM dikerjakan)

Ditulis 28 November 2026 oleh Della (rekan Kelompok 15) sebagai usulan untuk didiskusikan.
**Status: proposal. Tidak ada kode yang diubah.** Dokumen ini melengkapi `NEXT_SimRELAY2.md`
bagian 2 (lingkungan SV/GOOSE), bagian 5 (komunikasi dan resiliensi G-3), dan bagian 10
(sembilan varian loop tertutup). Butir yang perlu keputusan dikumpulkan di bagian 9.

Keterangan:

- **Batas desain** = nilai yang ditetapkan sebagai constraint campaign, bukan fakta lapangan PLN.
- **†** = standar atau angka dari pengetahuan umum, belum diverifikasi dari dokumen standarnya.
- Dasar yang sudah dibaca langsung: SPLN S3.001:2021 (protokol master ke RTU/gateway, protokol gateway
  ke IED, waktu tanggap distribusi), SPLN S5.001-2:2022 (struktur informasi, resolusi stempel waktu 1 ms,
  daftar titik), DP-1, DP-2, dan paper IEEE 34-bus (Tabel VI, Gambar 8).

## 1. Masalah pada rancangan sekarang

1. **DP-2 menulis status DER "via GOOSE" untuk seluruh penyulang.** GOOSE dan SV adalah pesan lapisan 2
   (Ethernet), hanya berlaku di dalam satu LAN (GI atau satu site). DER, recloser A2 dan A3, regulator,
   dan kapasitor tersebar di sepanjang penyulang, jadi tidak bisa dijangkau GOOSE biasa. Antar-site
   butuh R-GOOSE (IEC TR 61850-90-5, lapisan 3) atau MMS, atau SCADA (IEC 60870-5-104) di jaringan PLN
   sekarang.
2. **Belum ada definisi perilaku saat komunikasi gagal.** Kriteria G-3 DP-2 (salah trip paling tinggi 1%
   saat data terlambat, hilang, atau berderau) menuntut setiap algoritma punya aturan fallback yang jelas
   dan diuji dengan cara yang sama.
3. **Perbandingan algoritma belum adil.** Algoritma terpusat (DS-1, AI-1, AI-3, AI-4) dan algoritma lokal
   (DS-2, AI-2) akan terlihat sangat berbeda bila kanal komunikasinya tidak dibakukan. Diperlukan kelas
   komunikasi (tier) yang sama untuk semua algoritma.

## 2. Prinsip desain (usulan, wajib untuk semua algoritma)

1. **Trip selalu dari CT/VT lokal** relai itu sendiri. Komunikasi hanya boleh mengubah setelan, status,
   atau memberi sinyal blokir/izin. Tidak ada algoritma yang trip semata-mata karena pesan dari jauh,
   kecuali transfer trip DER (III-6) yang eksplisit.
2. **Gagal aman ke grup setelan konservatif.** Bila data tidak segar, tidak valid, atau unit pusat mati,
   relai kembali ke grup konservatif yang sudah diverifikasi offline (bagian 5.3).
3. **Tidak ada perubahan setelan saat pickup aktif.** Setelan baru ditahan sampai semua elemen kembali
   normal (reset), supaya tidak terjadi perubahan kurva di tengah gangguan.
4. **Setiap data membawa umur dan kualitas.** Stempel waktu (resolusi 1 ms, SPLN S5.001-2), nomor urut
   (stNum/sqNum untuk GOOSE), dan bit kualitas IEC 61850 (validity good/invalid/questionable, test).
5. **Komunikasi diperlakukan sebagai blok lingkungan, bukan bagian algoritma.** Kanal ditempatkan di
   antara lingkungan dan DUT (sesuai diagram `NEXT_SimRELAY2.md` bagian 2), sehingga algoritma yang sama
   bisa diuji pada semua tier tanpa ditulis ulang.

## 3. Node standar (dibakukan sebagai constraint campaign)

| ID | Lokasi | Perangkat | Ada di tier |
|---|---|---|---|
| P | Pusat kontrol distribusi (DCC) | master SCADA, ADMS, Unit Adaptasi (AU) | II, III |
| GW | GI 150/20 kV | gateway/RTU GI | II, III |
| A1 | GI, CB-A | relai pangkal Penyulang A | I, II, III |
| B1 | GI, CB-B | relai pangkal Penyulang B | I, II, III |
| A2 | 828 ke 830 | recloser + relai | I, II, III |
| A3 | 858 ke 834 | recloser + relai | I, II, III |
| L1 | 816 ke 818 | recloser lateral + relai | I, II, III |
| REG1, REG2 | 814 ke 850, 852 ke 832 | kontroler regulator (tap) | II, III |
| C844, C848 | bus 844, 848 | kontroler bank kapasitor | II, III |
| D806, D828, D840, D848, DB03 | bus yang sama | gateway DER + inverter/SG | II, III |
| M820, M844, M860, M890, MB02 | bus yang sama | meter agregat AMI (DCU) | III |

XFM1 (832 ke 888) tidak diinstrumentasi. Pasangan relai dan DER mengikuti DER dominan pada Tabel VI paper:
806 dengan A1, 828 dengan A2, 840/848 dengan A3, B03 dengan B1.

Data per node:

- Relai: status CB, LR (local/remote), arus tiga fasa, V, P, Q, event SOE ber-stempel 1 ms.
- DER: status run/stop (GUC), P, Q, V, f.
- REG: posisi tap, mode auto/manual (TCC), V, I.
- Kapasitor: status CB kapasitor, mode auto/manual (CAM), Q.
- AMI: P, Q, V agregat.

Aturan topologi: bintang ke P. Pasangan yang tidak tercantum di tabel tier **tidak berkomunikasi**.

## 4. Empat kelas komunikasi (tier)

### 4.1 Tier I: lokal penuh (tanpa komunikasi)

Tidak ada tautan. Sumber data: CT/VT, kontak bantu CB, memori historis lokal (jendela geser, hanya data
lampau). Ini juga menjadi mode cadangan bagi tier lain saat komunikasi hilang.

### 4.2 Tier II: SCADA asinkron, latensi tinggi, tanpa telecontrol

| ID | Tautan | Isi | Protokol | Batas waktu |
|---|---|---|---|---|
| II-1 | A1, B1 ke GW | status, ukuran, vektor keadaan | IEC 61850 MMS (gateway ke IED, SPLN S3.001) | 100 ms, LAN GI (batas desain) |
| II-2 | GW ke P | status dan ukuran GI | IEC 60870-5-104 (SPLN S3.001) | telesignal 6 s, telemetering 10 s |
| II-3 | A2, A3, L1 ke RTU site | status, ukuran | IEC 61850 MMS | 100 ms, LAN site |
| II-4 | RTU site ke P | status, ukuran | IEC 60870-5-104 lewat 4G/GPRS | 6 s / 10 s |
| II-5 | gateway DER ke P | run/stop, P, Q, V, f | IEC 60870-5-104 lewat 4G (sisi DER: IEEE 1547 †) | 6 s / 10 s |
| II-6 | REG1, REG2 ke P | tap, mode, V, I | IEC 60870-5-104 lewat 4G | 6 s / 10 s |
| II-7 | C844, C848 ke P | status, mode, Q | IEC 60870-5-104 lewat 4G | 6 s / 10 s |
| II-8 | P ke A1, B1, A2, A3, L1 | vektor keadaan (status DER, tap, kapasitor, P DER) | 104 set-point sebagai pembawa data | 12 s |

Waktu ujung ke ujung sampai relai: status paling lama 18 s, analog paling lama 22 s. Sinkronisasi waktu
GNSS atau SNTP, galat 1 ms. Keamanan: IEC 62351-3 dan -5, IEC 62443 (dirujuk SPLN S3.001).
Catatan jujur: II-8 adalah keputusan pemodelan. SPLN S5.001-2 tidak punya titik telecontrol untuk
ganti grup setelan, jadi Tier II **tidak boleh** mengganti grup setelan dari jauh; relai memilih grup
sendiri dari vektor keadaan yang diterimanya.

### 4.3 Tier III: IEC 61850 ujung ke ujung, sinkron, terpusat

| ID | Tautan | Isi | Protokol | Batas waktu |
|---|---|---|---|---|
| III-1 | CT/VT (MU) ke relai | sampel arus dan tegangan | SV 9-2LE (IEC 61869-9 †), 4.000 sampel/s | 1 ms (DP-1) |
| III-2 | A1 dan B1 | status CB, blokir, trip | GOOSE (IEC 61850-8-1), LAN GI | 4 ms (DP-2) |
| III-3 | A1, B1 ke GW ke P | laporan, kontrol, ganti grup setelan | MMS (IEC 61850-8-1); kontrol grup setelan (61850-7-2 †) | 100 ms |
| III-4 | A2, A3, L1 ke P | laporan, kontrol, ganti grup setelan | MMS lewat 5G/4G APN privat + VPN | 200 ms |
| III-5 | A3 ke A2, A2 ke A1, L1 ke A1 | waktu target hilir, blokir | R-GOOSE (IEC TR 61850-90-5) | fiber 10 ms, seluler 50 ms |
| III-6 | A1-D806, A2-D828, A3-D840, A3-D848, B1-DB03 | status DER ke relai; transfer trip dan blokir reclose ke DER | R-GOOSE | seluler 50 ms |
| III-7 | gateway DER ke P | status, P, Q, setpoint | MMS dengan model IEC 61850-7-420 (sisi DER: IEEE 1547 †) | 200 ms |
| III-8 | REG1, REG2 ke P | status, tap, kontrol tap | MMS (LN distribusi 61850-7-420) | 200 ms |
| III-9 | C844, C848 ke P | status, kontrol kapasitor | MMS | 200 ms |
| III-10 | lima titik AMI ke P | P, Q, V agregat | DLMS/COSEM (IEC 62056 †), gateway ke MMS | laporan tiap 5 s (batas desain) |

Media: GI dan P lewat fiber; site lapangan lewat 5G/4G APN privat + VPN. Waktu: PTP IEEE 1588 (power
profile IEEE C37.238 †) di GI, GNSS di site lapangan, galat 1 us. Keamanan: IEC 62351 (-3, -5; -6 untuk
GOOSE †) dan IEC 62443. Semua angka latensi dan ketersediaan Tier III adalah batas desain dan disapu.

### 4.4 Oracle

Bus virtual dengan keadaan sebenarnya di semua bus (status DER, topologi, pentanahan, beban). Latensi
nol, tanpa derau. **Waktu komputasi algoritma tetap dihitung.** Oracle ini berbeda dengan Fault Hunter:
Fault Hunter menilai hasil, Oracle komunikasi memberi data sempurna ke DUT untuk mengukur batas atas
kinerja logika keputusan.

## 5. Mekanisme resiliensi (inti proposal)

### 5.1 Kesegaran dan validitas data

Setiap nilai yang diterima DUT membawa `t_src` (stempel waktu sumber), `t_rx` (waktu terima), `q`
(kualitas), dan untuk GOOSE `stNum`, `sqNum`, `timeAllowedToLive`. Relai menghitung umur data
`age = t_now - t_src` dan menolak data bila:

| Kondisi | Tier II | Tier III |
|---|---|---|
| Umur status melebihi | 30 s (1,5 kali batas 18 s, batas desain) | 2 kali TAL GOOSE, atau 1 s untuk MMS |
| Umur analog melebihi | 40 s (batas desain) | 1 s (batas desain) |
| Kualitas | `invalid`, atau `test` di luar mode uji | sama |
| Urutan | nomor urut mundur atau lompat tanpa kenaikan stNum | sama |

### 5.2 Mesin keadaan fallback per relai

```
          data segar dan valid N kali berturut-turut
   +------------------------------------------------+
   v                                                |
 NORMAL  --data basi/invalid-->  DEGRADED  --timeout T_deg-->  LOCAL
 (setelan    (tahan setelan terakhir bila           (grup konservatif,
  adaptif)    masih dalam masa berlaku T_hold)        perilaku Tier I)
```

- `T_hold`: masa berlaku setelan terakhir (usulan: 60 s untuk Tier II, 5 s untuk Tier III; batas desain).
- `T_deg`: waktu sebelum turun ke LOCAL (usulan: sama dengan `T_hold`).
- Pemulihan dengan histeresis: N pesan segar berturut-turut (usulan N = 3) sebelum kembali ke NORMAL,
  supaya tidak bolak-balik saat kanal tidak stabil.
- Perpindahan keadaan dicatat sebagai event (masuk `events.parquet`, `NEXT_SimRELAY2.md` bagian 10.4).

### 5.3 Grup setelan konservatif

Dihitung offline untuk tiap relai dan diverifikasi dengan Fault Hunter sebelum campaign:

- Elemen fasa (50/51): pickup cukup rendah untuk kasus DER maksimum (mencegah F-1 blinding di A1).
- Elemen tanah (50N/51N): pickup dan waktu dinaikkan secukupnya agar arus balik urutan nol dari trafo
  YgD DER tidak memicu trip simpatetik (F-2, dominan di A3 pada paper: 285 dari 420 kasus lewat 51N A3).
- Koordinasi dicek pada kombinasi DER terburuk, bukan DER nol.
- Bila tidak ada satu grup yang memenuhi keduanya, dicatat jujur sebagai batas fundamental mode LOCAL.

### 5.4 Transaksi perubahan setelan (Tier III)

Dua fase supaya setelan tidak setengah jadi:

1. P mengirim setelan baru ke grup cadangan (bukan grup aktif) lewat MMS, disertai checksum.
2. Relai memverifikasi checksum dan batas wajar (pickup dan TMS di dalam rentang yang diizinkan).
3. P mengirim perintah aktivasi dengan waktu aktif; relai mengaktifkan hanya bila tidak ada pickup aktif
   (prinsip 3). Bila gagal, relai menjawab negatif dan tetap di grup lama.
4. Setelan hasil komputasi yang di luar rentang ditolak relai, bukan dipotong diam-diam.

### 5.5 Redundansi jalur

| Lokasi | Jalur utama | Jalur cadangan | Catatan |
|---|---|---|---|
| LAN GI (A1, B1, GW) | Ethernet fiber | PRP atau HSR (IEC 62439-3 †) | perpindahan tanpa jeda, cocok untuk GOOSE |
| Site lapangan ke P | 5G APN privat + VPN | 4G operator lain + VPN | latensi cadangan lebih besar, disapu |
| R-GOOSE antar-site | jalur seluler | pengiriman ulang pola GOOSE (retransmisi bertingkat) | tidak menjamin; fallback tetap berlaku |
| P (unit pusat) | AU utama | tidak ada cadangan di model dasar | kegagalan P adalah skenario uji (bagian 6) |

### 5.6 Uji kewajaran (plausibility)

Relai membandingkan status DER yang diterima dengan ukuran lokal: misalnya status DER "stop" tetapi
P yang mengalir di relai berubah tajam dan berlawanan dengan arah beban. Bila tidak cocok, data ditandai
`questionable`, relai masuk DEGRADED. Tujuannya menangkap data salah, bukan hanya data hilang.

## 6. Model gangguan komunikasi untuk uji G-3

Setiap tautan di bagian 4 diberi parameter kanal yang sama strukturnya (blok kanal di lingkungan):

| Jenis gangguan | Parameter | Rentang sapuan usulan (batas desain) |
|---|---|---|
| Latensi | distribusi dasar per tautan | Tier II: nilai SPLN; Tier III: 1x, 2x, 5x nilai tabel |
| Jitter | deviasi standar | 0, 10%, 50% dari latensi dasar |
| Kehilangan acak | probabilitas per pesan | 0, 1%, 5%, 20% |
| Kehilangan beruntun | model Gilbert-Elliott † (dua keadaan) | panjang burst rata-rata 1 s, 10 s |
| Putus total | jendela waktu putus per tautan | relatif terhadap saat gangguan: sebelum, bersamaan, sesudah |
| Data beku | nilai tidak berubah, stempel waktu tetap maju | 1 tautan DER per kasus |
| Data salah | status DER terbalik, nilai analog berskala salah | 1 tautan per kasus |
| Unit pusat mati | P berhenti menjawab | durasi 10 s sampai seluruh kasus |
| Hilang sinkron waktu | galat stempel waktu tumbuh | 1 ms, 100 ms, 1 s |

Skenario dinamis wajib: perubahan DER (masuk atau keluar) lalu gangguan setelah jeda Δ, dengan Δ disapu
0 sampai 30 s. Tanpa skenario dinamis, latensi tidak berpengaruh pada kasus statis dan perbandingan tier
menjadi tidak bermakna. Setiap gangguan komunikasi memakai seed yang sama untuk sembilan varian
(desain berpasangan), sesuai `NEXT_SimRELAY2.md` bagian 10.2.

## 7. Metrik yang dicatat (tambahan untuk kriteria DP-2)

| Metrik | Arti | Kaitan DP-2 |
|---|---|---|
| Laju salah trip saat kanal terganggu | persentase kasus NT atau F-2 akibat data terlambat/hilang/salah | G-3 (target paling tinggi 1%) |
| Umur setelan saat gangguan | selisih waktu antara keadaan jaringan sebenarnya dan setelan yang aktif | G-2 |
| Porsi waktu di DEGRADED dan LOCAL | berapa lama algoritma tidak adaptif | D-2 (ketergantungan komunikasi) |
| Kesenjangan terhadap Oracle | selisih G-1 algoritma pada tier X dengan algoritma yang sama pada Oracle | memisahkan kualitas logika dari kualitas kanal |
| Kesenjangan terhadap Tier I | manfaat bersih komunikasi | D-2 |
| Penolakan setelan | jumlah setelan ditolak karena checksum, rentang, atau pickup aktif | robustnes |

## 8. Pemetaan ke SimRELAY 2 (usulan implementasi, belum dikerjakan)

- **Blok kanal** per tautan di lingkungan, di antara publisher SV/GOOSE dan DUT. Masukan: pesan dan
  waktu kirim; keluaran: pesan dengan waktu terima, atau tidak ada. Deterministik dari seed.
- **Manifest algoritma** (`algorithms/<id>/manifest`) menyebut tautan yang dipakai (misalnya DS-2: III-1
  dan III-5; DS-1: III-3, III-4, III-7 sampai III-9). Pada tier yang tidak menyediakan tautan itu, port
  tidak pernah menerima data dan algoritma harus jalan di LOCAL. Ini membuat perbandingan adil tanpa
  menulis versi algoritma per tier.
- **Mesin keadaan fallback** (5.2) ditulis sekali sebagai blok bersama dalam aturan penulisan blok
  (subset HDL Coder), dipakai semua algoritma. Algoritma hanya menyediakan setelan adaptif; keputusan
  NORMAL, DEGRADED, LOCAL bukan milik algoritma.
- **Campaign**: sumbu baru `tier` (I, II, III, Oracle) dan `comm_impairment` (bagian 6) masuk
  `cases.parquet`; parameter kanal masuk `manifest.json` (sudah disebut di bagian 10.4).
- **Ukuran campaign**: sumbu tier dan gangguan komunikasi melipatgandakan jumlah simulasi. Usulan: sweep
  penuh 5.247 kasus hanya untuk Tier I dan Oracle; Tier II dan III memakai subset kasus SLG dengan DER
  dominan (Gambar 8 paper, failure share tinggi) dikali sapuan gangguan. Ukuran pastinya diputuskan
  setelah pilot M1.

## 9. Keputusan yang diminta

1. Setuju empat tier (I, II, III, Oracle) dan daftar node di bagian 3 dijadikan constraint campaign?
2. AU di P untuk Tier II dan III, atau ada koordinator di GI juga (arsitektur lama: IED lokal + koordinator
   di GI)?
3. Tier II: vektor keadaan dikirim ke relai lewat set-point 104 (II-8), atau Tier II hanya dipakai untuk
   algoritma terpusat yang setelannya diterapkan di P tanpa menulis ke relai?
4. Nilai `T_hold`, `T_deg`, dan N pemulihan (bagian 5.2).
5. Rentang sapuan gangguan komunikasi (bagian 6) dan pemangkasan campaign (bagian 8).
6. Letak AI-3 (terpusat atau per relai) dan jumlah titik ukur AI-1: menentukan tautan yang dipakai.
7. Standar bertanda † diverifikasi dulu dari dokumen aslinya sebelum dikutip di paper atau laporan.
