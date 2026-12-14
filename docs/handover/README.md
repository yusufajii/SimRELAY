# Folder handover: posisi terakhir proyek (1 Desember 2026)

Baca berurutan:

1. `docs/HANDOVER.md` untuk arsitektur SimRELAY 1, cara menjalankan, validasi, dan jebakan teknis.
2. `docs/CAMPAIGN_PoU.md` untuk desain dan pelaksanaan campaign 5.247 kasus.
3. `docs/handover/PAPER_IEEE.md` untuk paper, cara membuatnya ulang, dan design rule.
4. `docs/handover/NEXT_SimRELAY2.md` untuk keputusan SimRELAY 2.
5. `docs/handover/SIMRELAY2_STAGE1.md` untuk tahap 1 SimRELAY 2 (lingkungan simulasi dan UI, branch `v2/phasor-sil`).
6. `docs/handover/PROPOSAL_KOMUNIKASI_RESILIEN.md` untuk usulan skema komunikasi per tier dan mekanisme
   resiliensi (Della, 28 November 2026). UI tier dan handler protokol MATLAB sudah dibuat (lihat
   `SIMRELAY2_STAGE1.md` bagian 6 dan 7).
7. `docs/handover/POC.md` untuk milestone PoC (150 kasus pilot dari PoU, rencana uji algoritma adaptif, 29 November 2026).
8. `docs/handover/CAMPAIGN_SR2.md` untuk pemetaan campaign ke kriteria DP-2 dan rencana uji adaptability (catatan, belum dibangun).
9. `docs/handover/DEMO_LAPTOP.md` untuk menjalankan ulang batch DEMO1 di komputer lain.

## Progres terakhir

| Tanggal | Yang selesai |
|---|---|
| 22 Nov 2026 | Sweep MATLAB penuh 5.247 kasus selesai (bagian 1 tiga worker, bagian 2 sampai 5 empat worker), tanpa error |
| 22 Nov 2026 | Sinkronisasi antar komputer (`sync.py`, `Ekspor Hasil.bat`, `Impor Hasil.bat`); paket view 3,72 GB di `sync/` |
| 22 sampai 26 Nov 2026 | Paper IEEE 10 halaman selesai dan direvisi tiga kali sesuai arahan pengguna |
| 28 Nov 2026 | Hasil, cara membuat, dan design rule paper disimpan; catatan SimRELAY 2 ditulis |
| 28 Nov 2026 | Legasi dikunci (tag `v1.0-phasor`, PR #9); SimRELAY 2 tahap 1 dibangun di `v2/phasor-sil`: jaringan 20 kV 50 Hz, SV, GOOSE, antarmuka CB, UI baru, validasi lolos |
| 29 Nov 2026 | PoC di SimRELAY 2: 150 kasus PoU statis, BASE, DS-1, DS-2, LUT-1, LUT-2 (759 run); gagal turun dari 64 % ke 36 % (DS-1) dan 37 % (LUT-2); F-2 butuh elemen directional (`POC.md` bagian 6) |
| 29 Nov 2026 | Definisi F-2 diperbaiki (trip di hilir primer menjadi `F-2D`, informasi saja); model Simulink per komponen (MU, OCR, CB, DER, jaringan komunikasi); PoC bisa dijalankan dari UI |
| 30 Nov 2026 | Semua skema di Tier III; unit pusat P (MMS RPT dan SG), DER masuk atau lepas di tengah run, uji adaptabilitas (`t_adapt`); batch DEMO1 72 run dan runner laptop (`DEMO_LAPTOP.md`); PR #10 sampai #12 digabung ke `main` |

## Langkah berikutnya (1 Desember 2026)

Keputusan yang masih ditunggu dari pengguna ada di `CAMPAIGN_SR2.md` bagian 7, `SIMRELAY2_STAGE1.md` bagian 4, dan
`POC.md` bagian "Catatan diskusi yang ditunda". Pekerjaan sebelum campaign seleksi DP-2 ada di `CAMPAIGN_SR2.md` bagian 6.

## Lokasi data penting (tidak ada di git)

| Lokasi | Ukuran | Catatan |
|---|---|---|
| `campaigns/PoU-TA-Proteksi-Adaptif/` | 13 GB | Hasil campaign; `results.jsonl` adalah sumber semua angka paper |
| `campaigns/PoU-pilot/` | 0,4 GB | Pilot 121 kasus (dasar validasi silang) |
| `sync/SimRELAY_PoU-TA-Proteksi-Adaptif_view_20261122-1711.zip` | 3,7 GB | Paket untuk Google Drive |

Total proyek sekitar 18 GB; ruang kosong C: sekitar 10 GB (26 November 2026).

## Status git

Legasi disetujui 28 November 2026: folder `paper/` dan `docs/handover/` di-commit di branch
`campaign/pou-full-sweep`, diberi tag `v1.0-phasor` (SimRELAY 1.0 "Phasor"), dan branch `legacy/v1-phasor`
dibuat dari commit itu. Cara restorasi ada di `NEXT_SimRELAY2.md` bagian 4.
