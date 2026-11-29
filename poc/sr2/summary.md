# PoC SimRELAY 2: hasil

Kasus dengan rekaman BASE: 150 dari 150. Kasus statis, gangguan pada t = 0,2 s, run 1,5 s.

## 1. Reproduksi kegagalan PoU di SimRELAY 2 (BASE)

| Strata | Kasus | Kode PoU muncul lagi | BASE gagal (tanpa F-6) | BASE OK |
|---|---|---|---|---|
| F-1 | 25 | 12 | 17 | 2 |
| F-2 | 35 | 26 | 28 | 7 |
| F-3 | 20 | 20 | 20 | 0 |
| NT | 20 | 15 | 17 | 3 |
| F-6 | 10 | 10 | 0 | 0 |
| OK | 25 | 11 | 14 | 11 |
| A0 | 15 | 15 | 0 | 15 |

## 2. Per skema (kasus yang punya rekaman BASE dan skema itu)

| Skema | Tier | Kasus | Gagal (tanpa F-6) | F-1 | F-2 | F-3 | F-6 | NT | F-3 near miss | Diperbaiki | Kegagalan baru | Dependability | Security |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| BASE | I | 150 | 96 (64 %) | 17 | 39 | 29 | 20 | 18 | 0 | 0 | 0 | 0.797 | 0.928 |
| DS-1 | III | 150 | 54 (36 %) | 11 | 44 | 5 | 8 | 0 | 5 | 66 | 23 | 0.927 | 0.907 |
| DS-2 | III | 150 | 77 (51 %) | 23 | 42 | 18 | 6 | 0 | 18 | 33 | 13 | 0.887 | 0.923 |
| LUT-1 | II | 150 | 88 (59 %) | 10 | 56 | 43 | 24 | 0 | 8 | 39 | 45 | 0.893 | 0.859 |
| LUT-2 | III | 150 | 56 (37 %) | 13 | 45 | 1 | 9 | 0 | 1 | 65 | 21 | 0.933 | 0.908 |

## 3. Kasus gagal (tanpa F-6) per strata

| Strata | BASE | DS-1 | DS-2 | LUT-1 | LUT-2 |
|---|---|---|---|---|---|
| F-1 | 17/25 | 15/25 | 17/25 | 17/25 | 16/25 |
| F-2 | 28/35 | 30/35 | 26/35 | 34/35 | 31/35 |
| F-3 | 20/20 | 0/20 | 18/20 | 18/20 | 0/20 |
| NT | 17/20 | 7/20 | 7/20 | 9/20 | 7/20 |
| F-6 | 0/10 | 0/10 | 0/10 | 0/10 | 0/10 |
| OK | 14/25 | 2/25 | 9/25 | 5/25 | 2/25 |
| A0 | 0/15 | 0/15 | 0/15 | 5/15 | 0/15 |
