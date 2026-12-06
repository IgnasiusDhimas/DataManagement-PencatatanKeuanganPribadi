-- =====================================================================
-- 05_transaksi_pengujian.sql
-- 7 skenario uji: laporan lintas tabel, indeks, data valid, data tidak valid
-- (CHECK, FK), transaksi COMMIT/ROLLBACK, prosedur, dan trigger.
--
-- Catatan: baris \echo hanya dikenali psql (tidak di pgAdmin).
-- CARA MENJALANKAN (skenario 2 dan 3 sengaja menghasilkan error; psql tetap
-- melanjutkan ke perintah berikutnya karena ON_ERROR_STOP tidak diaktifkan):
--   psql -U postgres -d keuangan_pribadi -f 05_transaksi_pengujian.sql > hasil_pengujian.txt 2>&1
-- Opsi "> hasil_pengujian.txt 2>&1" menyimpan hasil dan pesan error ke satu berkas;
-- hilangkan bagian itu bila ingin melihat keluarannya langsung di layar.
-- Jalankan 01, 02, 03, dan 04 terlebih dahulu.
--
-- URUTAN: skenario 6 dan 7 (tidak mengubah data utama) dijalankan lebih dulu agar
-- hasil laporan sama dengan tabel Q7 di laporan. Skenario 1 sampai 5 mengubah data.
-- =====================================================================

-- ---------------------------------------------------------------------
-- SKENARIO 6: laporan lintas tabel (Q7)
-- Diharapkan: 3 baris -> Makan 800000/100000/700000/12.5 ;
--             Transport 300000/55000/245000/18.3 ; Hiburan 200000/210000/-10000/105.0
-- ---------------------------------------------------------------------
\echo
\echo '=== SKENARIO 6: laporan lintas tabel ==='
\echo 'Diharapkan: Makan 12.5 | Transport 18.3 | Hiburan 105.0 (sisa minus)'
SELECT k.nama_kategori, a.batas,
       COALESCE(SUM(t.jumlah),0) AS terpakai,
       a.batas - COALESCE(SUM(t.jumlah),0) AS sisa,
       ROUND(COALESCE(SUM(t.jumlah),0) / a.batas * 100, 1) AS persen
FROM anggaran_bulanan a
JOIN kategori k ON k.id_kategori = a.id_kategori
LEFT JOIN transaksi t ON t.id_pengguna = a.id_pengguna
  AND t.id_kategori = a.id_kategori
  AND EXTRACT(MONTH FROM t.tanggal) = a.bulan AND EXTRACT(YEAR FROM t.tanggal) = a.tahun
WHERE a.id_pengguna = 1 AND a.bulan = 11 AND a.tahun = 2026
GROUP BY k.nama_kategori, a.batas
ORDER BY MIN(a.id_anggaran);

-- ---------------------------------------------------------------------
-- SKENARIO 7: indeks (EXPLAIN ANALYZE tanpa dan dengan indeks)
-- Tabel transaksi hanya berisi belasan baris, sehingga PostgreSQL selalu memilih
-- membaca seluruh tabel (Seq Scan) karena memang lebih murah. Agar pengaruh indeks
-- terlihat, pengujian memakai salinan tabel berisi 100.000 baris buatan
-- (transaksi_uji) yang dihapus kembali di akhir skenario.
-- Diharapkan: tanpa indeks -> Seq Scan; dengan indeks -> Index/Bitmap Scan
--             memakai idx_uji_pengguna_tanggal, dan waktu eksekusi jauh lebih kecil.
-- ---------------------------------------------------------------------
\echo
\echo '=== SKENARIO 7: siapkan 100.000 baris uji ==='
\echo 'Diharapkan: membuat salinan transaksi_uji 100.000 baris agar pengaruh indeks terlihat'
DROP TABLE IF EXISTS transaksi_uji;
CREATE TABLE transaksi_uji AS
SELECT g AS id_transaksi,
       (g % 50 + 1) AS id_pengguna,
       (g % 6 + 1) AS id_kategori,
       DATE '2026-01-01' + (g % 330) AS tanggal,
       (1000 + g % 500)::NUMERIC(12,2) AS jumlah
FROM generate_series(1, 100000) AS g;
ANALYZE transaksi_uji;

\echo
\echo '=== SKENARIO 7: TANPA indeks ==='
\echo 'Diharapkan: Seq Scan (membaca seluruh tabel)'
EXPLAIN ANALYZE
SELECT * FROM transaksi_uji
WHERE id_pengguna = 1 AND tanggal BETWEEN '2026-11-01' AND '2026-11-30';

CREATE INDEX idx_uji_pengguna_tanggal ON transaksi_uji (id_pengguna, tanggal);
ANALYZE transaksi_uji;

\echo
\echo '=== SKENARIO 7: DENGAN indeks ==='
\echo 'Diharapkan: Index Scan / Bitmap Index Scan pada idx_uji_pengguna_tanggal dan Execution Time lebih kecil'
EXPLAIN ANALYZE
SELECT * FROM transaksi_uji
WHERE id_pengguna = 1 AND tanggal BETWEEN '2026-11-01' AND '2026-11-30';

DROP TABLE transaksi_uji;

-- ---------------------------------------------------------------------
-- SKENARIO 1: data valid
-- Diharapkan: INSERT 0 1 (berhasil, 1 baris ditambahkan, tanpa peringatan anggaran)
-- ---------------------------------------------------------------------
\echo
\echo '=== SKENARIO 1: data valid ==='
\echo 'Diharapkan: INSERT 0 1 dan 1 baris "Kopi" tampil'
INSERT INTO transaksi (id_pengguna, id_kategori, id_dompet, tanggal, jumlah, catatan)
VALUES (1, 1, 1, '2026-11-27', 20000, 'Kopi');
SELECT * FROM transaksi WHERE catatan = 'Kopi';

-- ---------------------------------------------------------------------
-- SKENARIO 2: jumlah negatif
-- Diharapkan: ERROR ... violates check constraint "chk_jumlah", 0 baris masuk
-- ---------------------------------------------------------------------
\echo
\echo '=== SKENARIO 2: jumlah negatif (harus ditolak) ==='
\echo 'Diharapkan: ERROR check constraint chk_jumlah, lalu baris_jumlah_negatif = 0'
INSERT INTO transaksi (id_pengguna, id_kategori, id_dompet, tanggal, jumlah, catatan)
VALUES (1, 1, 1, '2026-11-27', -5000, 'Uji jumlah negatif');
SELECT COUNT(*) AS baris_jumlah_negatif FROM transaksi WHERE jumlah < 0;

-- ---------------------------------------------------------------------
-- SKENARIO 3: kategori tidak ada
-- Diharapkan: ERROR ... violates foreign key constraint "fk_trx_kategori", 0 baris masuk
-- ---------------------------------------------------------------------
\echo
\echo '=== SKENARIO 3: kategori tidak ada (harus ditolak) ==='
\echo 'Diharapkan: ERROR foreign key fk_trx_kategori, lalu baris_kategori_99 = 0'
INSERT INTO transaksi (id_pengguna, id_kategori, id_dompet, tanggal, jumlah, catatan)
VALUES (1, 99, 1, '2026-11-27', 10000, 'Uji kategori tidak ada');
SELECT COUNT(*) AS baris_kategori_99 FROM transaksi WHERE id_kategori = 99;

-- ---------------------------------------------------------------------
-- SKENARIO 4: transaksi basis data
-- 4a diharapkan: COMMIT berhasil, saldo dompet 1 turun dari 500000 menjadi 450000
-- 4b diharapkan: UPDATE gagal (chk_saldo), ROLLBACK; saldo dompet 5 tetap 800000
--                dan tidak ada baris transaksi 'Pengeluaran besar'
-- 4c diharapkan: CALL prosedur gagal dengan error; hasilnya sama dengan 4b
--                (seluruh perubahan dibatalkan otomatis)
-- ---------------------------------------------------------------------
\echo
\echo '=== SKENARIO 4a: COMMIT ==='
\echo 'Diharapkan: saldo dompet 1 turun dari 500000.00 menjadi 450000.00'
SELECT id_dompet, saldo AS saldo_sebelum FROM dompet WHERE id_dompet = 1;
BEGIN;
INSERT INTO transaksi (id_pengguna, id_kategori, id_dompet, tanggal, jumlah, catatan)
VALUES (1, 1, 1, '2026-11-26', 50000, 'Makan malam');
UPDATE dompet SET saldo = saldo - 50000 WHERE id_dompet = 1;
COMMIT;
SELECT id_dompet, saldo AS saldo_sesudah FROM dompet WHERE id_dompet = 1;

\echo
\echo '=== SKENARIO 4b: ROLLBACK (saldo tidak cukup) ==='
\echo 'Diharapkan: ERROR chk_saldo pada UPDATE lalu ROLLBACK; saldo dompet 5 tetap 800000.00 dan 0 baris "Pengeluaran besar"'
SELECT id_dompet, saldo AS saldo_sebelum FROM dompet WHERE id_dompet = 5;
BEGIN;
INSERT INTO transaksi (id_pengguna, id_kategori, id_dompet, tanggal, jumlah, catatan)
VALUES (4, 1, 5, '2026-11-26', 5000000, 'Pengeluaran besar');
UPDATE dompet SET saldo = saldo - 5000000 WHERE id_dompet = 5;   -- ERROR: chk_saldo
ROLLBACK;
SELECT id_dompet, saldo AS saldo_sesudah FROM dompet WHERE id_dompet = 5;
SELECT COUNT(*) AS baris_pengeluaran_besar FROM transaksi WHERE catatan = 'Pengeluaran besar';

\echo
\echo '=== SKENARIO 4c: prosedur sp_catat_pengeluaran gagal ==='
\echo 'Diharapkan: ERROR dari prosedur; hasil sama dengan 4b (dibatalkan otomatis)'
CALL sp_catat_pengeluaran(4, 1, 5, DATE '2026-11-26', 5000000, 'Pengeluaran besar');
SELECT id_dompet, saldo AS saldo_sesudah FROM dompet WHERE id_dompet = 5;
SELECT COUNT(*) AS baris_pengeluaran_besar FROM transaksi WHERE catatan = 'Pengeluaran besar';

-- ---------------------------------------------------------------------
-- SKENARIO 5: trigger anggaran
-- Total Hiburan pengguna 1 November 2026 menjadi 120000+90000+10000 = 220000 > 200000.
-- Diharapkan: log_peringatan berisi 1 baris:
--   'Anggaran terlampaui: total 220000.00 > batas 200000.00'
-- ---------------------------------------------------------------------
\echo
\echo '=== SKENARIO 5: trigger anggaran ==='
\echo 'Diharapkan: log_peringatan berisi 1 baris: Anggaran terlampaui: total 220000.00 > batas 200000.00'
SELECT COUNT(*) AS log_sebelum FROM log_peringatan;
INSERT INTO transaksi (id_pengguna, id_kategori, id_dompet, tanggal, jumlah, catatan)
VALUES (1, 3, 2, '2026-11-20', 10000, 'Kopi dan kue');
SELECT * FROM log_peringatan;
