-- =====================================================================
-- 04_query_laporan.sql
-- 11 query: pencarian/penyaringan, pengurutan, agregasi, JOIN, dan laporan.
-- Catatan: baris \echo hanya dikenali psql (tidak di pgAdmin; hapus baris tersebut bila memakai pgAdmin).
-- Jalankan sebelum 05_transaksi_pengujian.sql agar hasilnya sama dengan laporan:
--   psql -U postgres -d keuangan_pribadi -f 04_query_laporan.sql
-- =====================================================================

\echo
\echo '=== Q1. Transaksi pengguna 1 pada November 2026 ==='
\echo 'Fungsi    : pencarian dan penyaringan (WHERE + BETWEEN)'
\echo 'Diharapkan: 8 baris milik pengguna 1'
-- Q1. Pencarian dan penyaringan: transaksi pengguna 1 pada November 2026
SELECT * FROM transaksi
WHERE id_pengguna = 1 AND tanggal BETWEEN '2026-11-01' AND '2026-11-30';

\echo
\echo '=== Q2. Transaksi di atas Rp100.000 ==='
\echo 'Fungsi    : penyaringan nominal besar (WHERE)'
\echo 'Diharapkan: 5 baris'
-- Q2. Penyaringan: transaksi di atas Rp100.000
SELECT id_transaksi, id_pengguna, jumlah, catatan FROM transaksi WHERE jumlah > 100000;

\echo
\echo '=== Q3. Semua transaksi dari terbesar ke terkecil ==='
\echo 'Fungsi    : pengurutan (ORDER BY ... DESC)'
\echo 'Diharapkan: 15 baris, teratas 275000 Belanja bulanan'
-- Q3. Pengurutan: transaksi dari terbesar
SELECT id_transaksi, tanggal, jumlah, catatan FROM transaksi ORDER BY jumlah DESC;

\echo
\echo '=== Q4. Total pengeluaran per kategori ==='
\echo 'Fungsi    : agregasi (SUM + GROUP BY) dengan JOIN ke tabel kategori'
\echo 'Diharapkan: Belanja 425000 paling besar, Kesehatan 85000 paling kecil'
-- Q4. Agregasi: total pengeluaran per kategori
SELECT k.nama_kategori, SUM(t.jumlah) AS total
FROM transaksi t JOIN kategori k ON k.id_kategori = t.id_kategori
GROUP BY k.nama_kategori ORDER BY total DESC;

\echo
\echo '=== Q5. Rata-rata dan jumlah transaksi per pengguna ==='
\echo 'Fungsi    : agregasi (AVG, COUNT, GROUP BY)'
\echo 'Diharapkan: pengguna 1: rata-rata 64375 dari 8 transaksi'
-- Q5. Agregasi: rata-rata nilai transaksi per pengguna
SELECT id_pengguna, ROUND(AVG(jumlah),0) AS rata_rata, COUNT(*) AS jumlah_transaksi
FROM transaksi GROUP BY id_pengguna ORDER BY id_pengguna;

\echo
\echo '=== Q6. Daftar transaksi lengkap dengan nama pengguna, kategori, dan dompet ==='
\echo 'Fungsi    : JOIN 4 tabel agar id diganti nama yang mudah dibaca'
\echo 'Diharapkan: 15 baris'
-- Q6. JOIN: transaksi lengkap dengan nama pengguna, kategori, dan dompet
SELECT p.nama, t.tanggal, k.nama_kategori, d.nama_dompet, t.jumlah, t.catatan
FROM transaksi t
JOIN pengguna p ON p.id_pengguna = t.id_pengguna
JOIN kategori k ON k.id_kategori = t.id_kategori
JOIN dompet d   ON d.id_dompet   = t.id_dompet
ORDER BY t.tanggal;

\echo
\echo '=== Q7. LAPORAN UTAMA: pengeluaran vs anggaran Andi, November 2026 ==='
\echo 'Fungsi    : membandingkan terpakai dengan batas, menghitung sisa dan persen'
\echo 'Diharapkan: Makan 12.5 | Transport 18.3 | Hiburan 105.0 (melebihi anggaran, sisa minus)'
-- Q7. LAPORAN UTAMA: pengeluaran vs anggaran pengguna 1, November 2026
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

\echo
\echo '=== Q8. Kategori yang melebihi anggaran (semua pengguna) ==='
\echo 'Fungsi    : HAVING membandingkan total pengeluaran dengan batas anggaran'
\echo 'Diharapkan: 1 baris: pengguna 1, Hiburan, terpakai 210000 dari batas 200000'
-- Q8. HAVING: kategori yang melebihi anggaran (semua pengguna)
SELECT a.id_pengguna, k.nama_kategori, a.batas, SUM(t.jumlah) AS terpakai
FROM anggaran_bulanan a
JOIN kategori k ON k.id_kategori = a.id_kategori
JOIN transaksi t ON t.id_pengguna = a.id_pengguna AND t.id_kategori = a.id_kategori
  AND EXTRACT(MONTH FROM t.tanggal) = a.bulan AND EXTRACT(YEAR FROM t.tanggal) = a.tahun
GROUP BY a.id_pengguna, k.nama_kategori, a.batas
HAVING SUM(t.jumlah) > a.batas;

\echo
\echo '=== Q9. Lima pengeluaran terbesar November 2026 ==='
\echo 'Fungsi    : ORDER BY + LIMIT'
\echo 'Diharapkan: 275000, 200000, 150000, 150000, 120000'
-- Q9. LIMIT: 5 pengeluaran terbesar bulan November 2026
SELECT tanggal, jumlah, catatan FROM transaksi
WHERE tanggal BETWEEN '2026-11-01' AND '2026-11-30'
ORDER BY jumlah DESC LIMIT 5;

\echo
\echo '=== Q10. Total saldo semua dompet per pengguna ==='
\echo 'Fungsi    : agregasi saldo dari tabel dompet digabung dengan pengguna'
\echo 'Diharapkan: Budi 3000000 tertinggi, Citra 300000 terendah'
-- Q10. Agregasi + JOIN: total saldo semua dompet per pengguna
SELECT p.nama, SUM(d.saldo) AS total_saldo
FROM pengguna p JOIN dompet d ON d.id_pengguna = p.id_pengguna
GROUP BY p.nama ORDER BY p.nama;

\echo
\echo '=== Q11. Pengguna yang belum memiliki transaksi ==='
\echo 'Fungsi    : LEFT JOIN + IS NULL untuk mencari data tanpa pasangan'
\echo 'Diharapkan: 1 baris: Eko Wijaya'
-- Q11. LEFT JOIN: pengguna yang belum memiliki transaksi
SELECT p.nama FROM pengguna p
LEFT JOIN transaksi t ON t.id_pengguna = p.id_pengguna
WHERE t.id_transaksi IS NULL;
