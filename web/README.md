# Antarmuka web (opsional) untuk demonstrasi

Satu halaman PHP yang terhubung ke database `keuangan_pribadi` (PostgreSQL) untuk memperlihatkan
laporan anggaran, pencatatan pengeluaran, trigger, rollback, dan pembatasan akses.
Penilaian proyek berfokus pada basis data; halaman ini hanya alat bantu demonstrasi.
Halaman ini hanya memakai objek dari berkas 00 sampai 06; tidak ada berkas tambahan.

## Yang diperlukan
- PHP 8.1 atau lebih baru dengan ekstensi `pdo_pgsql` (cek: `php -m | findstr pgsql`).
- Database sudah dibuat dengan berkas 00 sampai 03 dan **06** (role dan row-level security).

## Langkah menjalankan
1. Buat role login untuk web (pilih sendiri kata sandinya; jangan dicantumkan di laporan atau dikumpulkan):
   ```
   psql -U postgres -d keuangan_pribadi -c "CREATE ROLE web_app LOGIN PASSWORD '<ganti_kata_sandi>' IN ROLE pengguna_app;"
   ```
2. Salin `config.example.php` menjadi `config.local.php`, lalu isi `password` dengan kata sandi `web_app`.
3. Dari folder `web`, jalankan server bawaan PHP:
   ```
   php -S localhost:8000
   ```
4. Buka `http://localhost:8000` di peramban. Hentikan server dengan Ctrl+C.

## Fitur halaman
- **Anggaran vs pengeluaran** per bulan (seperti Q7), dengan batang dan lencana bila melebihi anggaran.
  Navigasi bulan sebelum dan sesudahnya tersedia, dan bulan yang dibuka pertama adalah bulan terakhir yang ada datanya.
- **Atur anggaran** (tambah baru atau ubah batas) dan **Salin anggaran dari bulan sebelumnya**.
- **Catat pengeluaran** lewat prosedur `sp_catat_pengeluaran` (COMMIT bila berhasil, ROLLBACK bila gagal);
  tanggal di masa depan ditolak.
- **Tambah dompet baru**. Dompet berlaku terus (tidak dibuat per bulan) dan namanya unik untuk tiap pengguna
  (aturan UNIQUE).
- Daftar pengeluaran dan peringatan trigger mengikuti bulan yang sedang dilihat.
- Setiap pengguna hanya melihat dan mengubah datanya sendiri (row-level security di database).

Data contoh hanya memuat anggaran November 2026 untuk Andi, Budi, dan Citra. Dina dan Eko belum punya
anggaran: tambahkan lewat formulir *Atur anggaran*.

## Alur demonstrasi yang disarankan
1. Pilih **Andi Pratama**: halaman terbuka di November 2026, kategori Hiburan berwarna merah (105%, melebihi anggaran).
2. Catat pengeluaran kategori **Makan**, dompet Tunai, Rp25.000: berhasil (COMMIT), saldo Tunai berkurang.
3. Catat pengeluaran kategori **Hiburan** Rp10.000: berhasil, lalu panel *Peringatan anggaran* terisi oleh trigger.
4. Catat pengeluaran Rp5.000.000 dari dompet **E-Wallet**: ditolak (saldo tidak cukup), perubahan dibatalkan
   (ROLLBACK), saldo dan daftar transaksi tidak berubah. Buka *Detail teknis* untuk melihat pesan PostgreSQL.
5. Coba **Tambah dompet baru** bernama Tunai: ditolak karena aturan UNIQUE (nama dompet unik per pengguna).
6. Buka bulan Desember 2026, lalu klik **Salin anggaran dari November**: anggaran Andi muncul di bulan baru.
7. Ganti ke **Dina Lestari**: data Andi tidak ikut terlihat. Atur anggaran Kesehatan, lalu tambah dompet baru.

## Cara kerja keamanannya
- Koneksi memakai role `web_app` (anggota `pengguna_app`), bukan `postgres`: tidak bisa DROP/ALTER dan tidak bisa membaca `password_hash`.
- Setiap koneksi menjalankan `set_config('app.id_pengguna', <id>, false)` sehingga policy RLS hanya
  memperlihatkan dan mengizinkan perubahan baris milik pengguna yang dipilih.
- Semua query memakai prepared statement, input divalidasi, output di-escape, dan formulir dilindungi token CSRF.
- **Batasan:** pemilihan pengguna hanyalah simulasi login, karena hash pada data contoh adalah placeholder dan
  tidak ada verifikasi kata sandi. Pada sistem nyata, autentikasi memakai akun terpisah yang boleh membaca hash.
- **Batasan:** model data hanya mengenal pengeluaran, jadi saldo dompet tidak bisa ditambah setelah dibuat
  (selain lewat saldo awal) dan pengeluaran tidak bisa dibatalkan. Itu pengembangan lanjutan: tabel pemasukan
  dan prosedur pembatalan.
- Pengujian keamanan (SELECT password_hash ditolak, RLS, DROP ditolak) dilakukan di psql dan didokumentasikan pada laporan.

## Mengulang demonstrasi dari awal
Jalankan ulang `00` sampai `03`, lalu **`06`** (database yang dibuat ulang kehilangan hak akses dan RLS-nya;
role `web_app` tetap ada karena role bersifat global). Jangan menjalankan `05` sebelum merekam.

## Berkas
| Berkas | Fungsi |
|---|---|
| `index.php` | Seluruh halaman: logika, query, dan tampilan |
| `config.example.php` | Contoh konfigurasi koneksi (tanpa kata sandi) |
| `config.local.php` | Konfigurasi lokal berisi kata sandi; **jangan dikumpulkan** |
