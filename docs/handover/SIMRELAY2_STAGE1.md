# SimRELAY 2, tahap 1: lingkungan simulasi dan UI (28 November 2026)

Branch `v2/phasor-sil` (dibuat dari `main` setelah tag legasi `v1.0-phasor`). Semua keputusan desain ada di
`NEXT_SimRELAY2.md`; dokumen ini mencatat apa yang sudah dibangun, cara menjalankan, hasil validasi, dan hal yang
masih harus diputuskan pengguna.

## 1. Yang dibangun

| Lapisan | Berkas | Isi |
|---|---|---|
| Data jaringan | `sr2/matlab/network/` | Data asli IEEE 34 (`sr2_ieee34_source`), impedansi saluran dari geometri dengan persamaan Carson termodifikasi (`sr2_carson`), konversi ke 20 kV / 50 Hz pola PLN (`sr2_network`, opsi di `sr2_network_defaults`), penyetelan tap regulator (`sr2_tune_taps`) |
| Plant | `sr2/matlab/plant/` | Netlist skenario (`sr2_netlist`), builder Simscape (`sr2_build`, turunan `sr34_build` SimRELAY 1 dengan tata letak sama), parameter DER (`sr2_der_defaults`), solver nodal independen (`sr2_nodal`), definisi skenario (`sr2_scenario`, jenis gangguan DP-2: LG, LL, LLG, LLLG, LLL) |
| Lingkungan | `sr2/matlab/env/` | Merging unit SV sintetis 80 sampel per siklus, medan 9-2 LE, resolusi 1 mA / 10 mV (`sr2_mu`); kanal komunikasi dengan latensi, jitter, rugi, dan putus (`sr2_link`); publisher GOOSE dengan retransmisi 8-1 (`sr2_goose_pub`); antarmuka CB sebagai subscriber GOOSE dengan alarm supervisi (`sr2_cb_if`) |
| Library FPGA | `sr2/matlab/lib/` | DFT rekursif satu siklus dengan tabel sinus dan kosinus tetap, tanpa fungsi toolbox (`sr2_lib_dft`) |
| DUT | `sr2/matlab/dut/` | Probe uji lingkungan (`sr2_dut_probe`), bukan algoritma proteksi; antarmukanya sama dengan yang akan dipakai algoritma DP-2 |
| Inti | `sr2/matlab/` | Fungsi langkah (`sr2_step`: plant, MU, link, DUT, GOOSE, CB), run (`sr2_run`), validasi (`sr2_validate`), ekspor jaringan untuk web (`sr2_export_network`) |
| Jembatan ke UI | `sr2/matlab/sr2_app_run.m`, `sr2_topology.m`, `sr2_export_app.m` | Menerjemahkan skenario UI ke skenario SimRELAY 2, menjalankan Simscape, dan menulis hasil dalam format UI SimRELAY 1 (`result.json`, `wave.mat`), termasuk ground truth radial (primary, backup) |
| Katalog DUT | `sr2/matlab/dut/dut_catalog.json` | Kaki input dan output tiap device under test (untuk kotak hitam di info box IED) dan berkas kodenya |
| Server | `server.py` | Ditulis ulang tanpa engine Python: menjalankan run lewat MATLAB Engine (`sr2_app_run`), menyimpan hasil di `cache/sr2runs/`, menyajikan gelombang dari `wave.mat`, membuka kode relay dan model Simulink di MATLAB desktop (sesi bersama bernama SimRELAY) |
| UI | `web/` (UI SimRELAY 1) | Atas arahan pengguna, UI SimRELAY 1 tetap menjadi dasar dan kini menampilkan jaringan 20 kV dan run MATLAB. Tambahan: kotak hitam relay di info box IED (kaki SV masuk, GOOSE dan teks keluar; kaki terisi berarti dipakai kode) dengan tombol Open code in MATLAB, dan Relay Output Window di bawah SCADA Alarm (teks yang dicetak DUT lewat `ds.out`). Editor skenario: tab Relays memilih DUT (probe atau none), gangguan memakai nama DP-2, opsi yang belum dimodelkan (CLPU, gangguan di tengah saluran, tap manual) dihapus |

Arsitektur satu langkah solver (1 ms, 20 per siklus): Simscape menyelesaikan jaringan fasor, lalu `sr2_step`
menjalankan DER, merging unit (4 sampel SV per langkah), link SV ke DUT, DUT, publisher GOOSE, link GOOSE, dan
antarmuka CB. DUT tidak pernah melihat fasor; ia hanya menerima SV dan mengirim GOOSE. Keluaran CB dan sumber
diterapkan pada langkah berikutnya lewat Unit Delay, seperti SimRELAY 1.

Berkas SimRELAY 1 (`engine/`, `matlab/sr34_*.m`, `batch.py`, berkas JS lama di `web/js/`) masih ada di branch ini
tetapi tidak dipakai lagi; versi lengkapnya ada di tag `v1.0-phasor`. Pembersihan menunggu keputusan pengguna.

## 2. Cara menjalankan

```
python server.py                       # http://127.0.0.1:8034 (atau "Jalankan SimRELAY.bat")
```
Run pertama menyalakan MATLAB dan membangun model (sekitar 1 menit); hasil yang sudah ada dimuat langsung. Empat
preset (E0 sampai E3) dihitung di latar belakang saat server menyala. Validasi tahap 1 dijalankan dari MATLAB:

```
cd sr2/matlab; sr2_setup(); out = sr2_validate();
R = sr2_run(sr2_scenario('faults', struct('bus','840','type','LG','phases','a','rf',0,'t_on',0.1,'t_off',inf)));
```

## 3. Hasil validasi (28 November 2026, MATLAB R2024b Update 10)

| Pemeriksaan | Hasil |
|---|---|
| Carson dari geometri terhadap matriks resmi IEEE 34 (60 Hz, dengan netral) | Konfigurasi 300, 301, 304: selisih maksimum 0,011 %; 302: 0,64 % |
| Aliran daya Simscape terhadap solver nodal independen | Selisih tegangan relatif maksimum 5,9e-6 |
| Arus gangguan LG di 840, Simscape terhadap nodal | 86,11 A, selisih 4,2e-6 |
| Level gangguan GI, hitungan tangan (tegangan nominal) | 6,68 kA tiga fasa, 288 A ke tanah (sama dengan desain GI pengguna) |
| SV: DFT library terhadap fasor solver | Galat magnitudo 2,4e-6, sudut 1e-4 derajat |
| GOOSE trip ke CB, kanal nominal | Diterima 1,10 ms setelah trip (TT6: 3 ms), kontak terbuka 60 ms kemudian |
| GOOSE dengan putus dan rugi 20 % | Trip diterima lewat retransmisi 7,2 ms setelah trip; alarm supervisi muncul saat kanal putus |
| DER lewat trafo YgD (SG dan GFL masing-masing 600 kVA) | Arus gangguan LG di 840 naik dari 86 A menjadi 342 A |

Peringatan yang diketahui: saat model dibangun, Simscape (powersolve) memberi peringatan "Matrix is close to
singular" (RCOND sekitar 1e-16). Hasilnya tetap sama dengan solver nodal sampai 1e-5, jadi akurasinya terbukti,
tetapi sumber peringatan belum ditelusuri.

## 4. Yang perlu diputuskan pengguna

1. **Penyulang lemah di 20 kV.** Dengan konduktor asli IEEE 34, arus naik 1,245 kali dan rugi 1,55 kali. Pada
   beban puncak: REG2 di tap maksimum (+10 %), REG1 di 16, 10, 14; tegangan terendah 0,901 pu (bus 890) dan
   0,909 pu di 20 kV; rugi penyulang A 305 kW (14,7 %). Agar masih dalam batas SPLN, setpoint busbar GI dinaikkan
   ke 1,05 pu (batas atas +5 %; tegangan tertinggi 1,052 pu). Pilihan: tetap begini, atau ganti konduktor dengan
   AAAC PLN (opsi B bagian 8 NEXT_SimRELAY2), atau turunkan beban.
2. **Asumsi konversi yang belum disetujui:** lateral satu fasa menjadi tiga fasa tiga kawat; beban fasa k
   dihubungkan antara fasa k dan k+1; XFM-1 menjadi Dyn1; X/R jaringan 150 kV 10 dan trafo 30; Z0 trafo GI sama
   dengan Z1; waktu buka CB 60 ms; latensi link (SV 0,25 ms, GOOSE 1 ms, wide area 5 ms).
3. **HDL Coder dan Fixed-Point Designer:** lisensinya aktif (`license('test')` = 1) tetapi toolbox belum terpasang
   di PC ini (`ver` tidak mencantumkannya). Perlu dipasang lewat Add-On Explorer sebelum blok DUT diperiksa dengan
   `checkhdl`.
4. **Pembersihan berkas SimRELAY 1** dari branch v2 (dipindah ke folder `legacy/` atau dihapus, karena tag
   `v1.0-phasor` sudah menyimpannya).

## 5. Langkah berikutnya (milestone M1)

Oracle (ground truth dan Fault Hunter) di MATLAB, baseline relai konvensional sebagai blok DUT dengan aturan FPGA,
lalu algoritma DP-2 satu per satu sesuai pilihan pengguna, dan pilot waktu untuk M2.

## 6. UI tier komunikasi (28 November 2026, malam)

Atas permintaan pengguna, UI untuk proposal komunikasi (`PROPOSAL_KOMUNIKASI_RESILIEN.md`, Della) dibuat lebih dulu.
**Simulasi per tier belum dibuat**: MATLAB tetap menjalankan tautan tahap 1 (SV ke DUT, GOOSE ke CB) untuk semua tier.

| Bagian | Berkas | Isi |
|---|---|---|
| Data tier | `web/js/comm.js` | Empat tier (I, II, III, Oracle), tautan per tier dengan kode proposal (II-1 sampai II-7, III-1 sampai III-10), latensi batas desain, warna per protokol, dan aturan visibilitas tiap sudut pandang |
| Pilihan tier | header (Comm tier), editor tab DoF 4 (Relays and Comms), filter dan kolom di katalog Run | Tier disimpan di skenario sebagai `comm.tier`; run tanpa field ini adalah Oracle. Mengganti tier menjalankan skenario lagi (atau memuat dari cache) |
| Diagram interkoneksi | `web/js/sld.js` (`_routeComm`), `web/js/route.js`, lapisan "Communication network of the selected tier" | Hanya tautan berkabel (fibre, LAN gardu, LAN site, process bus) yang digambar sebagai garis; tautan nirkabel (4G, 5G privat, seluler, radio AMI) dan Oracle (virtual) tampil sebagai ikon nirkabel di samping node, berwarna protokol bila node hanya punya satu protokol. Router ortogonal grid 6 px (A*): simbol, busbar, dan label penghalang (label nilai dicadangkan lebih lebar), konduktor dipotong tegak lurus dengan hop, protokol berbeda tidak berimpit, protokol sama menjadi trunk; fallback lewat sisi label node sendiri. SV mewarnai kabel CT/VT. Klik garis: kartu link (dua ujung, protokol, media, variabel `lat`, sumber `comm.js`); klik ikon: tabel tautan nirkabel node itu. Legenda di Key. Teruji pada 10 run (preset C, E0 Tier III, 5 skenario uji) di tiga waktu putar: tanpa tumpang tindih |
| Sudut pandang SCADA | `web/js/protect.js`, pilihan "View as" di SCADA Alarm | Oracle (keadaan sebenarnya), P, atau tiap IED. Titik yang tidak diterima disembunyikan (grup kosong ikut tersembunyi); titik terlambat menampilkan keadaan pada (waktu putar dikurangi latensi), ditandai kotak kecil; latensi lebih lama dari run menampilkan keadaan sebelum run. Tanpa teks keterangan |
| Preset | `server.py`, C1 sampai C4 | Lima DER di lokasi kandidat proposal (806, 828, 840, 848, B03), LG di 834; hanya tier yang berbeda |

Asumsi visibilitas (dari tabel proposal, nilai batas waktu dipakai sebagai latensi): Tier II P menerima status 6,1 s dan
analog 10,1 s, relai hanya menerima status DER lewat vektor keadaan (18 s); Tier III P menerima lewat MMS 0,1 s (GI)
atau 0,2 s (site), AMI 5 s, relai menerima pasangan R-GOOSE 50 ms, GOOSE A1-B1 4 ms, dan sisanya lewat P.

Keputusan media Tier III (29 November 2026, diputuskan Claude atas permintaan pengguna): GI dan P lewat fibre, site
lapangan lewat 5G privat, sesuai proposal. III-5 (R-GOOSE antar relai A3-A2, A2-A1, L1-A1) memakai **fibre, 10 ms**
(proposal memberi pilihan fibre 10 ms atau seluler 50 ms): sinyal blokir dan waktu target antar relai milik utilitas di
penyulang yang sama adalah teleproteksi, yang dalam praktik ditaruh di fibre (ADSS/OPGW). III-6 (relai ke DER pihak
ketiga) tetap seluler 50 ms, AMI (III-10) dianggap radio karena proposal tidak menyebut medianya. Kanal yang lebih buruk
tetap diuji lewat sapuan latensi dan gangguan kanal di campaign.

Model komunikasi (29 November 2026): `web/js/comm.js` `commModel(tier, run)` adalah sumber tunggal. Tautan (protokol,
media, `lat`, `latA` untuk nilai analog IEC 104), aliran dataset ujung ke ujung (`RPT`, `XV`, `SG`, `BLK`, `ST`, `DST`,
`TT`, `CMD`, `MTR`, `ORC`, `I`, `V`) beserta sinyal yang dibawa (`A3.ST`, `DER3.P`, `REG1.TAP`, `M820.V`, ...), dan umur
tiap sinyal di tiap node (latensi dijumlahkan sepanjang jalur; vektor keadaan Tier II 12,1 s ditambah umur di DCC).
Turunannya: pin kotak hitam relai (input `I`, `V` dari MU ditambah dataset yang diterima, output `Trip`, dataset yang
dikirim, `Text`; pin terisi hanya yang dipakai kode DUT), tile SCADA per sudut pandang (yang tidak diterima disembunyikan),
dan tabel dataset di info box tautan. Sesuai proposal, Tier III menurunkan grup setelan (`SG`) dari ADMS ke relai, bukan
keadaan jaringan; relai melihat relai hilir lewat `BLK` dan DER pasangannya lewat `DST`. Hub bernama DCC (Tier II) dan
ADMS (Tier III). Seluruh penamaan UI disapu menjadi nama variabel atau komponen saja (lihat CLAUDE.md).

## 7. Handler protokol di MATLAB (29 November 2026)

Semua protokol tier kini disimulasikan di MATLAB, satu handler block terpisah per protokol (`sr2/matlab/env/`):

| Berkas | Protokol | Perilaku yang dimodelkan |
|---|---|---|
| `sr2_mu.m` + `sr2_link.m` | SV (tahap 1) | Merging unit 80 sampel per siklus ke DUT lewat process bus |
| `sr2_h_goose.m` | GOOSE | Perubahan menaikkan stNum, burst retransmisi tmin, 2 tmin, ... sampai heartbeat tmax; subscriber menerima stNum/sqNum baru, supervisi timeAllowedToLive (q = questionable) |
| `sr2_h_rgoose.m` | R-GOOSE | Pola GOOSE dalam SPDU (spduNum, keyID) lewat UDP/IP; subscriber menolak spduNum lama (replay) |
| `sr2_h_mms.m` | MMS | Report control block: trigger dchg (status berubah) dan integrity tiap `mms_intg`; buffered (laporan saat putus dikirim setelah tautan pulih); seqNum dan hitung gap; kontrol Operate dengan respons |
| `sr2_h_iec104.m` | IEC 60870-5-104 | GI (COT 20) saat koneksi mulai, spontan (COT 3) untuk status, siklik (COT 1) tiap `iec104_tcyc` untuk analog, set-point C_SE_NC_1 (COT 6); APCI N(S)/N(R), jendela k, time-out t1 memutus dan membuka ulang koneksi dengan GI |
| `sr2_h_dlms.m` | DLMS/COSEM | Push setup tiap `dlms_push` (5 s), long-invoke-id, hitung yang hilang |
| `sr2_h_oracle.m` | Oracle | Nilai sebenarnya pada langkah yang sama, tanpa latensi, derau, atau rugi |

Perangkat pendukung: `sr2_comm_model.m` (tautan, dataset, sinyal per tier; aturan sama dengan web), `sr2_comm_sample.m`
(nilai sinyal di sumbernya tiap langkah), `sr2_comm_step.m` (router: satu handler per hop tiap dataset dengan kanal
`sr2_link` sendiri; gateway GW/RTU meneruskan ke hop berikutnya, misalnya MMS ke IEC 104; isi kotak masuk DUT per
protokol; log setiap pengiriman). Urutan di `sr2_step`: pesan tiba, kotak masuk DUT (`in.goose`, `in.rgoose`, `in.mms`,
`in.iec104`, `in.oracle`), DUT, GOOSE trip ke CB, lalu dataset ditawarkan ke hop pertama. `pub.TT` dari DUT diteruskan
sebagai transfer trip ke DER pasangan. Hasil diekspor ke `result.json` field `comm` (model, penghitung per tautan,
setiap pengiriman dengan waktu sumber tiap sinyal, jumlah pesan per DUT dan protokol); web memakainya untuk SCADA per
sudut pandang (pesan terakhir yang tiba sebelum waktu putar), kotak hitam relai, dan info box tautan. Run lama tanpa
field `comm` memakai aturan web dengan latensi nominal.

Asumsi (parameter di `sr2_comm_defaults.m`): latensi tautan = batas desain proposal tanpa jitter dan rugi (sapuan
`jitter_frac`, `loss`, dan `outages` tersedia); dipilih sendiri: integrity MMS 1 s, siklus IEC 104 4 s (telemetering
sampai DCC dalam 10 s), waktu aplikasi DCC 6 s untuk vektor keadaan (sampai relai dalam 12 s), MMS buffered. Warm start:
jaringan dianggap tunak sebelum run, jadi setiap tujuan sudah memegang nilai awal dengan umur sebesar latensi nominal
jalurnya (penting untuk Tier II, karena latensi 6 sampai 12 s lebih lama dari run 1 s). Validasi skenario C3 (lima DER,
LG 834): keempat tier berjalan, trip IED-A3 sama, Tier III 34 tautan dan 49 dataset tanpa rugi; biaya tambahan sekitar
7 s per run di Tier III.

## 8. Tambahan untuk milestone PoC (29 November 2026)

Rinciannya di `POC.md`. Yang mengubah lingkungan SimRELAY 2:

| Berkas | Perubahan |
|---|---|
| `dut/sr2_dut_ocr.m` | DUT relai arus lebih 50P/51P, 50N/51N, IEC SI (DFT library, tabel laju 64 titik); opsi DS-2: pickup dari beban terukur, 50 diblokir lewat dataset `BLK` (R-GOOSE III-5) dengan tunda 40 ms, `pub.TT` |
| `sr2_step.m`, `sr2_state0.m` | Dataset `TT` yang tiba di gateway DER kini membuat DER lepas setelah `t_cb` (event `TT_RX` lalu `DER_TRIP`); sebelumnya pesan TT sampai tanpa efek |
| `poc/` | Studi hubung singkat unit pusat (`poc_nodal`, `poc_study`), setelan (`poc_settings`, `poc_lut`), skenario kasus (`poc_scenario`), Fault Hunter MATLAB untuk OCR (`poc_hunter`), runner parfor (`poc_run`, `poc_chain`), ringkasan (`poc_summary`, `poc_figure`) |

## 9. Model Simulink per komponen dan PoC di UI (29 November 2026, malam)

Sebelumnya seluruh lingkungan (DER, merging unit, link, DUT, antarmuka CB, jaringan komunikasi, event plant)
berjalan di satu blok Interpreted MATLAB Function di dalam subsistem `Measurements and control`. Akibatnya relai
tidak terlihat di diagram Simulink. Sekarang `sr2_build` menyusun level teratas sebagai test bench SIL:

| Blok (level teratas) | Isi | Tahap `sr2_step` |
|---|---|---|
| `Plant` | Rangkaian Simscape seperti SLD (sama seperti sebelumnya) plus `Sensors` (V, I, log simV/simI) dan `Actuators` (CB, SUB, Fault, Source, DER ke tag B/U/J) | |
| `MU-<ied>` | Merging unit, keluaran vektor SV satu langkah | `'mu'` |
| `OCR-<ied>` (atau `PROBE-<ied>`) | Device under test; masukan SV dan Inbox (dan Oracle), keluaran Pub | `'dut'` |
| `CB-<ied>` | Publikasi GOOSE, link GOOSE, antarmuka CB; keluaran waktu kontak membuka | `'cb'` |
| `DER1`, ... | Kontrol, proteksi dan breaker antarmuka DER; masukan TT dari gateway | `'der'` |
| `Communication network` | Handler protokol tier; masukan V, I, Pub semua DUT; keluaran Inbox dan TT lewat Unit Delay | `'comm'` |
| `Oracle data bus` | Hanya tier Oracle | `'oracle'` |
| `Breakers and faults` | Kontak CB, operasi terjadwal, gangguan, islanding; keluaran ke Plant lewat Unit Delay | `'plant'` |

Setiap blok komponen adalah subsistem atomik dengan Interpreted MATLAB Function `sr2_step(u, stage, idx)`, dan
data yang dipakainya datang dari garis sinyal (tata letak vektor di `env/sr2_io_layout.m`). Urutan eksekusi
dijaga oleh dependensi data dan prioritas blok supaya sama dengan lingkungan satu blok. Inbox yang dikirim jaringan
pada langkah k adalah pesan yang tiba sampai t(k+1), dan dibaca DUT pada langkah k+1 lewat Unit Delay.
Uji kesetaraan pada 9 run PoC (PoC-043 lima skema, PoC-103 DS-1 dan DS-2, PoC-011 LUT-1 dan DS-1) memberi
kode Fault Hunter dan waktu trip yang identik dengan rekaman. Biayanya: satu run sekitar 2 kali lebih lama
(sekitar 50 sampai 85 s, sebelumnya 17 sampai 58 s), karena ada sekitar 20 blok interpreted per langkah.

PoC sekarang bisa dijalankan dari UI:
- DUT `OCR` terdaftar di `dut_catalog.json`.
- Editor DoF 4 punya `Case` (150 kasus PoC) dan `Scheme` (BASE, DS-1, DS-2, LUT-1, LUT-2). Tier ikut skema.
- `sr2_app_run` menghitung setelan dengan `poc/poc_scheme.m`, kode yang sama dengan `poc_run`.
- Hasil run berisi Fault Hunter PoC (`poc_hunter`), yang tampil di daftar run.
- `ied[].settings` berisi timeline setelan aktif. Relay Characteristic menggambar TCC dari grup yang aktif pada
  kursor.
- Relay Output Window menampilkan grup setelan aktif, laporan skema (misalnya pickup yang dinaikkan DS-1), dan
  adaptasi lokal DS-2.
- Preset presentasi `D1` sampai `D12` (daftar di `POC.md` bagian 4) menggantikan preset lain di UI. Preset lama
  (E0 sampai E3, C1 sampai C4) hanya dipakai bila `poc/cases.json` tidak ada.
