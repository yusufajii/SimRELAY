# Dokumen System Architecture and Modeling (handover untuk manusia)

Revisi terakhir: **v1.3** (14 Desember 2026). Dokumen ini adalah spesifikasi target model EMT SimRELAY 2
(Tier III, saturasi CT dan VT, 67P + 51N). Setiap subbab berisi visualisasi, tabel parameter, alasan pemodelan
dengan referensi, dan kode MATLAB paling sederhana.

| Isi | Keterangan |
|---|---|
| `System Architecture and Modeling ... v1.3.docx` | Sumber utama |
| `System Architecture and Modeling ... v1.3.pdf` | Diekspor dari docx v1.3 |
| `Figures/` | Diagram (F01 dan seterusnya) dan tangkapan blok Simulink bawaan |
| `_source/` | Skrip pembangun: `content.py`, `build_doc.py`, `modeling_figs.py`, `word_update.ps1`, skrip MATLAB tangkapan blok |
| `References/manifest_*.json` | Metadata referensi dan teks yang di-highlight |
| `References/FILES.txt` | Daftar PDF referensi |

**PDF referensi tidak disertakan.** Repo ini publik, dan sebagian PDF adalah standar berlisensi (IEC, IEEE) serta
salinan pindaian SPLN. Salinan lengkap yang sudah di-highlight ada di folder lokal
`Tugas Akhir/Modeling/References`. Tautan di docx mengarah ke `References/...`, jadi tautan itu hanya berfungsi
kalau dokumen dibuka dari folder lokal tersebut.

Membangun ulang dokumen membutuhkan python-docx, PyMuPDF dan matplotlib, ditambah Microsoft Word untuk
memperbarui TOC dan mengekspor PDF.
