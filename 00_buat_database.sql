-- =====================================================================
-- 00_buat_database.sql
-- Proyek Akhir Data Management: Pencatatan Pengeluaran dan Anggaran Pribadi
-- DBMS: PostgreSQL 12 atau lebih baru
-- Jalankan sekali, TERHUBUNG KE DATABASE "postgres" (bukan keuangan_pribadi):
--   psql -U postgres -f 00_buat_database.sql
-- (Di pgAdmin: klik kanan Databases > Create > Database, nama: keuangan_pribadi.)
-- PERINGATAN: menghapus database keuangan_pribadi bila sudah ada.
-- =====================================================================
DROP DATABASE IF EXISTS keuangan_pribadi;
CREATE DATABASE keuangan_pribadi;
