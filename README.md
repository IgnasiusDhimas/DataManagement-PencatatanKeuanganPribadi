# Sistem Basis Data Pencatatan Pengeluaran dan Anggaran Pribadi

![PostgreSQL](https://img.shields.io/badge/PostgreSQL-12%2B-336791?logo=postgresql&logoColor=white)
![PHP](https://img.shields.io/badge/PHP-8.1%2B-777BB4?logo=php&logoColor=white)

Proyek akhir mata kuliah **Data Management** (pengganti UAS). Basis data relasional untuk mencatat
pengeluaran harian, mengelola dompet, dan membandingkan pengeluaran dengan anggaran bulanan, lengkap dengan
trigger peringatan, transaksi basis data, indeks, pengaturan hak akses, row-level security, serta backup dan recovery.
Sebuah antarmuka web sederhana (opsional) disediakan untuk keperluan demonstrasi.

> Nama: Ignasius Dhimas Panji Utomo
> NIM: 24.K1.0030
> Seluruh data pada repositori ini adalah **data buatan**.

## Daftar isi
1. [Masalah yang diselesaikan](#1-masalah-yang-diselesaikan)
2. [Struktur repositori](#2-struktur-repositori)
3. [Menjalankan proyek](#3-menjalankan-proyek)
4. [Rancangan basis data](#4-rancangan-basis-data)
5. [Fitur basis data](#5-fitur-basis-data)
6. [Query dan laporan](#6-query-dan-laporan)
7. [Pengujian](#7-pengujian)
8. [Keamanan dan privasi](#8-keamanan-dan-privasi)
9. [Backup dan recovery](#9-backup-dan-recovery)
10. [Antarmuka web (opsional)](#10-antarmuka-web-opsional)
11. [Batasan dan pengembangan lanjutan](#11-batasan-dan-pengembangan-lanjutan)
12. [Pemecahan masalah](#12-pemecahan-masalah)
13. [Catatan akademik](#13-catatan-akademik)

## 1. Masalah yang diselesaikan
Banyak orang tidak tahu uangnya habis ke mana, dan anggaran bulanan terlampaui tanpa disadari. Pencatatan manual sulit
diringkas dan tidak memberi peringatan. Basis data ini mencatat setiap pengeluaran per kategori dan dompet, menjaga
saldo tetap konsisten dengan riwayat, menampilkan laporan **pengeluaran vs anggaran**, dan menulis peringatan
otomatis saat anggaran suatu kategori terlampaui.

**Pengguna sistem:** pemilik catatan keuangan (aplikasi), analis (hanya ringkasan agregat), dan administrator database.

## 2. Struktur repositori
```
.
├── 00_buat_database.sql              Membuat database keuangan_pribadi
├── 01_skema.sql                      6 tabel, kunci, dan aturan integritas
├── 02_data_contoh.sql                Data contoh buatan
├── 03_indeks_trigger_prosedur.sql    Indeks, trigger, dan prosedur transaksi
├── 04_query_laporan.sql              11 query dan laporan
├── 05_transaksi_pengujian.sql        7 skenario pengujian
├── 06_keamanan_backup.sql            Role, hak akses, row-level security, view
├── ERD.png / ERD.pdf                 Diagram ERD
├── web/                              Antarmuka web opsional (PHP)
│   ├── index.php
│   ├── config.example.php
│   └── README.md
└── bukti/                            Tangkapan layar dan hasil pengujian
```

## 3. Menjalankan proyek
### Prasyarat
- **PostgreSQL 12 atau lebih baru** beserta klien `psql` (diuji dengan psql 16.15 di Windows).
- Untuk antarmuka web: PHP 8.1+ dengan ekstensi `pdo_pgsql`.

### Urutan menjalankan
Buka terminal di folder proyek. Jika `psql` tidak dikenali, pakai path lengkapnya, misalnya
`"C:\Program Files\PostgreSQL\<versi>\bin\psql.exe"`. Kata sandi pengguna `postgres` diminta saat dijalankan
(tidak disimpan di repositori).

```bash
psql -U postgres -f 00_buat_database.sql
psql -U postgres -d keuangan_pribadi -f 01_skema.sql
psql -U postgres -d keuangan_pribadi -f 02_data_contoh.sql
psql -U postgres -d keuangan_pribadi -f 03_indeks_trigger_prosedur.sql
psql -U postgres -d keuangan_pribadi -f 04_query_laporan.sql
psql -U postgres -d keuangan_pribadi -f 05_transaksi_pengujian.sql > hasil_pengujian.txt 2>&1
psql -U postgres -d keuangan_pribadi -f 06_keamanan_backup.sql
```

### Peta berkas: apa fungsi masing-masing
| Berkas | Fungsi | Hasil yang terlihat |
|---|---|---|
| `00` | Membuat database kosong (menghapus yang lama bila ada) | `DROP DATABASE`, `CREATE DATABASE` |
| `01` | **Rancangan**: tabel, PK, FK, NOT NULL, UNIQUE, CHECK | 6 kali `CREATE TABLE` |
| `02` | **Data contoh** buatan | Jumlah baris: 5, 6, 6, 8, 15 |
| `03` | **Otomatisasi**: indeks, trigger, prosedur transaksi | `CREATE INDEX`, `TRIGGER`, `PROCEDURE` |
| `04` | **Laporan**: 11 query | 11 tabel hasil; Q7 adalah laporan utama |
| `05` | **Pengujian**: 7 skenario | Hasil diharapkan dan diperoleh per skenario |
| `06` | **Keamanan**: role, hak per kolom, RLS, view | Tabel hak akses, kolom, dan policy |

### Catatan penting
- Jalankan **berurutan**, dan berkas **05 hanya sekali**: skenarionya menambah data. Untuk mengulang dari awal,
  jalankan lagi `00` sampai `03` (lalu `06` bila memakai role atau web).
- Skenario 2 dan 3 pada berkas 05 **sengaja menghasilkan error** (CHECK dan foreign key). Itu hasil yang diharapkan.
- Baris `\echo` pada berkas 02, 04, 05, dan 06 menampilkan judul dan hasil yang diharapkan; perintah ini hanya
  dikenali **psql**. Pada pgAdmin, hapus baris `\echo` dan jalankan berkas lewat Query Tool.
- Trigger sengaja dibuat **setelah** data contoh dimasukkan (berkas 03 setelah 02), sehingga `log_peringatan`
  hanya berisi hasil pengujian.

## 4. Rancangan basis data
![ERD](ERD.png)

| Tabel | Isi | Kunci dan aturan |
|---|---|---|
| `pengguna` | Pemilik catatan | PK `id_pengguna`; `email` UNIQUE; `password_hash` NOT NULL (hash, bukan kata sandi asli) |
| `kategori` | Jenis pengeluaran | PK `id_kategori`; `nama_kategori` UNIQUE |
| `dompet` | Tunai, e-wallet, rekening | PK `id_dompet`; FK ke `pengguna`; UNIQUE (`id_pengguna`, `nama_dompet`); CHECK `saldo >= 0` |
| `anggaran_bulanan` | Batas anggaran per kategori per bulan | PK `id_anggaran`; FK ke `pengguna` dan `kategori`; UNIQUE (pengguna, kategori, bulan, tahun); CHECK bulan 1 sampai 12 dan `batas > 0` |
| `transaksi` | Pengeluaran | PK `id_transaksi`; FK ke `pengguna`, `kategori`, `dompet`; CHECK `jumlah > 0` |
| `log_peringatan` | Peringatan anggaran terlampaui (diisi trigger) | PK `id_log`; FK ke `transaksi` |

Semua relasi bersifat satu-ke-banyak. Data disusun hingga bentuk normal ketiga: nama kategori disimpan sekali dan
dirujuk lewat id, dompet dan anggaran dipisah dari transaksi, dan constraint menjaga data tidak yatim atau tidak masuk akal.
Uang disimpan sebagai `NUMERIC(12,2)` agar tidak ada galat pembulatan seperti pada `FLOAT`.

### Aturan bisnis
1. Email pengguna unik.
2. Nama dompet unik untuk setiap pengguna; dompet berlaku terus (bukan per bulan).
3. Saldo dompet tidak boleh negatif.
4. Jumlah transaksi harus lebih dari 0.
5. Transaksi wajib punya pengguna, kategori, dompet, dan tanggal.
6. Satu pengguna hanya punya satu anggaran per kategori per bulan.
7. Mencatat pengeluaran mengurangi saldo dompet dalam satu kesatuan (transaksi basis data).
8. Bila total pengeluaran suatu kategori pada satu bulan melebihi batasnya, sistem mencatat peringatan otomatis.

## 5. Fitur basis data
### Indeks
```sql
CREATE INDEX idx_transaksi_pengguna_tanggal ON transaksi (id_pengguna, tanggal);
```
Laporan hampir selalu menyaring transaksi per pengguna lalu rentang tanggal (Q1, Q7, Q9). Karena tabel contoh hanya
berisi belasan baris, pengujian indeks (skenario 7) memakai salinan 100.000 baris buatan. Contoh hasil pengukuran:

| | Rencana | Waktu eksekusi |
|---|---|---|
| Tanpa indeks | `Seq Scan` (99.879 baris dibuang filter) | ± 4,6 ms |
| Dengan indeks | `Bitmap Index Scan` pada `idx_uji_pengguna_tanggal` | ± 0,14 ms |

Angka waktu berbeda di tiap komputer; yang penting rencana eksekusinya berubah dan waktunya turun jauh.

### Trigger
`trg_cek_anggaran` (fungsi `fn_cek_anggaran`) berjalan **setelah setiap `INSERT` pada `transaksi`**. Bila ada
anggaran untuk pengguna, kategori, dan bulan transaksi itu, dan total pengeluaran bulan itu melebihi batas, satu baris
ditambahkan ke `log_peringatan`, misalnya: `Anggaran terlampaui: total 220000.00 > batas 200000.00`.
Log mencatat **peristiwa** (kapan dan karena transaksi mana); keadaan saat ini terlihat pada laporan Q7 dan Q8.

### Transaksi basis data
`sp_catat_pengeluaran` menambah baris `transaksi` dan mengurangi saldo `dompet` sebagai satu kesatuan. Bila salah satu
gagal (misalnya `CHECK saldo >= 0` menolak karena saldo tidak cukup), PostgreSQL membatalkan seluruh perubahan
(ROLLBACK otomatis). Skenario 4 menguji `BEGIN`/`COMMIT`, `BEGIN`/`ROLLBACK` manual, dan pemanggilan prosedur yang gagal.

```sql
CALL sp_catat_pengeluaran(1, 1, 1, DATE '2026-11-26', 25000, 'Makan siang');
```

## 6. Query dan laporan
Berkas `04_query_laporan.sql` berisi 11 query:

| No | Fungsi | Teknik |
|---|---|---|
| Q1 | Transaksi satu pengguna pada satu bulan | `WHERE`, `BETWEEN` |
| Q2 | Transaksi di atas Rp100.000 | `WHERE` |
| Q3 | Semua transaksi dari terbesar | `ORDER BY ... DESC` |
| Q4 | Total pengeluaran per kategori | `SUM`, `GROUP BY`, `JOIN` |
| Q5 | Rata-rata dan jumlah transaksi per pengguna | `AVG`, `COUNT`, `GROUP BY` |
| Q6 | Daftar transaksi lengkap (nama pengguna, kategori, dompet) | `JOIN` 4 tabel |
| **Q7** | **Laporan utama: pengeluaran vs anggaran** | `JOIN`, `LEFT JOIN`, agregasi |
| Q8 | Kategori yang melebihi anggaran | `HAVING` |
| Q9 | Lima pengeluaran terbesar bulan ini | `ORDER BY`, `LIMIT` |
| Q10 | Total saldo semua dompet per pengguna | `SUM`, `JOIN` |
| Q11 | Pengguna yang belum punya transaksi | `LEFT JOIN`, `IS NULL` |

Hasil laporan utama (Q7, pengguna 1, November 2026, data awal):

| Kategori | Batas | Terpakai | Sisa | Persen |
|---|---|---|---|---|
| Makan | 800.000 | 100.000 | 700.000 | 12,5 |
| Transport | 300.000 | 55.000 | 245.000 | 18,3 |
| Hiburan | 200.000 | 210.000 | −10.000 | 105,0 |

## 7. Pengujian
Berkas `05_transaksi_pengujian.sql` menjalankan 7 skenario dan mencetak hasil yang diharapkan di atas hasil sebenarnya.

| No | Skenario | Hasil yang diharapkan |
|---|---|---|
| 1 | Data valid | `INSERT 0 1`, baris ditambahkan |
| 2 | Jumlah negatif | Ditolak: `violates check constraint "chk_jumlah"` |
| 3 | Kategori tidak ada | Ditolak: `violates foreign key constraint "fk_trx_kategori"` |
| 4 | Transaksi COMMIT dan ROLLBACK | Saldo dompet 1: 500.000 → 450.000; pada kegagalan saldo dompet 5 tetap 800.000 dan tidak ada baris tersisa |
| 5 | Trigger anggaran | `log_peringatan` bertambah satu baris |
| 6 | Laporan lintas tabel | Sama dengan Q7 (dijalankan sebelum skenario yang mengubah data) |
| 7 | Indeks | `Seq Scan` berubah menjadi `Bitmap Index Scan` dengan waktu jauh lebih kecil |

Setelah berkas 05, tabel `transaksi` berisi 18 baris. Tangkapan layar hasil nyata ada di folder `bukti/`.

## 8. Keamanan dan privasi
**Data sensitif dan minimisasi.** Nominal keuangan, catatan transaksi, dan email dianggap sensitif. Sistem tidak menyimpan nomor
rekening atau kartu (cukup nama dompet), catatan transaksi opsional, dan kata sandi tidak disimpan dalam bentuk asli
(hanya `password_hash`; pada data contoh berupa placeholder).

**Role.** Tiga role grup (tanpa login) mewakili tiga jenis akses; `postgres` adalah pemilik database dan menjalankan semua skrip.

| Role | Hak | Dipakai untuk |
|---|---|---|
| `pengguna_app` | `SELECT`/`INSERT`/`UPDATE`; tidak bisa DROP atau ALTER; **tidak bisa membaca `password_hash`**; baris dibatasi RLS per pengguna | Aplikasi |
| `analis_readonly` | `SELECT` pada view `v_ringkasan_kategori` saja | Ringkasan agregat tanpa identitas |
| `admin_db` | Hak penuh atas data dan melewati RLS; DROP/ALTER tetap oleh pemilik tabel | Pemeliharaan, backup, restore |

> Perhatikan bedanya: **role** (`pengguna_app`, dan seterusnya) mengatur *apa yang boleh dilakukan*, sedangkan
> **pengguna** (tabel `pengguna`: Andi, Budi, ...) menentukan *milik siapa sebuah data*. Keduanya dihubungkan oleh RLS.

**Hak per kolom.** Pada tabel `pengguna`, `pengguna_app` hanya boleh membaca `id_pengguna`, `nama`, `email`, dan `dibuat_pada`.

**Row-level security.** Policy pada `transaksi`, `dompet`, dan `anggaran_bulanan` hanya mengizinkan baris dengan
`id_pengguna` sama dengan `app.id_pengguna`, yang ditetapkan aplikasi per sesi (`SET app.id_pengguna = '1';`). Bila belum
ditetapkan, tidak ada baris yang terlihat.

**Kualitas data.** `NOT NULL`, `UNIQUE`, `CHECK`, foreign key, tipe `NUMERIC` untuk uang, dan transaksi basis data.

### Mencoba pembatasan akses di psql
Sebagai `postgres`, tanpa perlu membuat akun login:

```sql
SET ROLE pengguna_app;
SET app.id_pengguna = '1';
SELECT COUNT(*) FROM transaksi;      -- hanya milik pengguna 1
SELECT * FROM pengguna;              -- ERROR: permission denied (kolom password_hash)
SELECT id_pengguna, nama, email FROM pengguna;   -- berhasil
RESET ROLE;

SET ROLE analis_readonly;
SELECT * FROM v_ringkasan_kategori;  -- ringkasan per kategori
SELECT * FROM transaksi;             -- ERROR: permission denied
RESET ROLE;

SET ROLE admin_db;
SELECT COUNT(*) FROM transaksi;      -- seluruh baris (melewati RLS)
DROP TABLE log_peringatan;           -- ERROR: must be owner of table
RESET ROLE;
```

Setelah berkas 05 dijalankan, tabel `transaksi` memuat 18 baris, 11 di antaranya milik pengguna 1.
Pada data awal (sebelum 05) angkanya 15 dan 8.

### Akun login demonstrasi (opsional)
Untuk mencoba lewat login sungguhan, buat akun anggota `pengguna_app` secara lokal. Kata sandi dipilih sendiri dan
**tidak boleh dimasukkan ke repositori**:

```sql
CREATE ROLE demo_app LOGIN PASSWORD '<ganti_kata_sandi>' IN ROLE pengguna_app;
-- psql -U demo_app -d keuangan_pribadi
-- Hapus setelah selesai (sebagai postgres): DROP OWNED BY demo_app; DROP ROLE demo_app;
```

## 9. Backup dan recovery
```bash
pg_dump -U postgres -f backup_keuangan_AAAAMMDD.sql keuangan_pribadi          # backup
psql -U postgres -c "DROP DATABASE keuangan_pribadi;"                         # simulasi data hilang
psql -U postgres -c "CREATE DATABASE keuangan_pribadi;"
psql -U postgres -d keuangan_pribadi -f backup_keuangan_AAAAMMDD.sql          # recovery
psql -U postgres -d keuangan_pribadi -t -c "SELECT COUNT(*) FROM transaksi;"  # verifikasi
```
Ganti `AAAAMMDD` dengan tanggal backup, dan pastikan berkas backup tidak kosong sebelum `DROP DATABASE`. Backup memuat tabel,
data, indeks, trigger, prosedur, policy, dan hak akses. **Role bersifat global** di server dan tidak ikut dalam dump satu
database; simpan juga dengan `pg_dumpall -U postgres --globals-only -f roles_AAAAMMDD.sql` bila perlu. Berkas backup
tidak boleh di-commit (sudah diabaikan oleh `.gitignore`).

## 10. Antarmuka web (opsional)
Folder [`web/`](web/) berisi satu halaman PHP yang memperlihatkan laporan anggaran, pencatatan pengeluaran (trigger
dan ROLLBACK terlihat langsung), pengaturan anggaran, penambahan dompet, dan pembatasan per pengguna. Halaman ini
hanya memakai objek dari berkas 00 sampai 06 dan terhubung sebagai role `web_app` (anggota `pengguna_app`), bukan `postgres`.

```bash
# 1. Buat role login untuk web (pilih sendiri kata sandinya)
psql -U postgres -d keuangan_pribadi -c "CREATE ROLE web_app LOGIN PASSWORD '<ganti_kata_sandi>' IN ROLE pengguna_app;"
# 2. Salin web/config.example.php menjadi web/config.local.php lalu isi kata sandinya
# 3. Jalankan dari folder web
php -S localhost:8000
```
Buka `http://localhost:8000`. Panduan lengkap dan alur demonstrasi ada di [`web/README.md`](web/README.md).
`config.local.php` berisi kata sandi dan **tidak boleh di-commit**.

## 11. Batasan dan pengembangan lanjutan
- **Hanya pengeluaran.** Model belum mengenal pemasukan, sehingga saldo dompet tidak bisa ditambah setelah dibuat, dan
  pengeluaran yang salah input tidak bisa dibatalkan. Pengembangan: tabel `pemasukan` dan prosedur isi saldo serta pembatalan.
- **Login hanya simulasi** pada antarmuka web, karena hash pada data contoh adalah placeholder. Pada sistem nyata,
  autentikasi memakai akun terpisah yang boleh memverifikasi hash.
- **RLS bergantung pada aplikasi** menetapkan `app.id_pengguna` dengan benar; role `pengguna_app` sendiri secara teknis
  dapat mengubah nilainya. Nilai itu seharusnya ditetapkan oleh lapisan autentikasi yang tepercaya.
- **Hak `pengguna_app` masih luas:** `INSERT`/`UPDATE` pada semua tabel (termasuk `kategori` dan `log_peringatan`).
  Pengetatan: `kategori` hanya baca dan `log_peringatan` hanya diisi trigger.
- **Trigger hanya pada `INSERT`.** Perubahan atau penghapusan transaksi belum menyesuaikan saldo dan log.
- **Anggaran dan dompet** belum bisa dihapus atau diganti namanya.
- Peringatan anggaran hanya muncul saat ada transaksi baru; mengubah batas anggaran tidak mengevaluasi ulang.

## 12. Pemecahan masalah
| Gejala | Penyebab dan solusi |
|---|---|
| `password authentication failed for user "postgres"` | Kata sandi salah ketik (ketikan di prompt tidak terlihat). Atur sementara `set PGPASSWORD=...` (Windows) di jendela yang sama; jangan dimasukkan ke berkas |
| `psql` tidak dikenali | Pakai path lengkap `...\PostgreSQL\<versi>\bin\psql.exe` atau tambahkan folder `bin` ke PATH |
| `database "keuangan_pribadi" does not exist` | Berkas 00 belum berhasil dijalankan |
| `already exists` saat menjalankan ulang 03 | Objek sudah ada; jalankan ulang dari 00 untuk mengulang dari awal |
| Hasil berkas 05 berbeda (angka bertumpuk) | Berkas 05 dijalankan lebih dari sekali; ulangi dari 00 sampai 03 dan 06 |
| `DROP DATABASE` ditolak: "being accessed by other users" | Tutup pgAdmin dan jendela psql lain yang masih terhubung |
| Baris `\echo` menyebabkan error | Anda memakai pgAdmin; hapus baris `\echo` atau gunakan psql |
| Halaman web gagal terhubung | Periksa `web/config.local.php`, role `web_app` sudah dibuat, dan ekstensi `pdo_pgsql` aktif (`php -m`) |

## 13. Catatan akademik
Proyek individu untuk memenuhi tugas akhir pengganti ujian akhir semester mata kuliah Data Management. Bantuan AI
(Claude, Anthropic) digunakan untuk berdiskusi tentang rancangan, contoh skrip SQL, dan antarmuka web;
seluruh skrip dijalankan, diuji, dan dipahami oleh penulis. Referensi: dokumentasi resmi PostgreSQL
(`CREATE TABLE`, constraint, PL/pgSQL, trigger, row-level security, `pg_dump`).

Seluruh data pada repositori ini adalah data buatan; tidak ada data pribadi nyata yang digunakan.
