-- =====================================================================
-- 06_keamanan_backup.sql
-- Role, hak akses (termasuk per kolom), row-level security, dan view anonim.
-- Jalankan sebagai administrator (postgres) terhubung ke keuangan_pribadi:
--   psql -U postgres -d keuangan_pribadi -f 06_keamanan_backup.sql
-- Tidak ada kata sandi di berkas ini. Pembuatan akun demonstrasi dibiarkan sebagai
-- komentar: ganti <ganti_kata_sandi> dengan kata sandi yang kuat, aktifkan hanya di
-- komputer sendiri, dan jangan dikumpulkan.
-- =====================================================================

-- Role bersifat global di server PostgreSQL, jadi dibuat hanya bila belum ada.
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'pengguna_app')    THEN CREATE ROLE pengguna_app NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'admin_db')        THEN CREATE ROLE admin_db NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'analis_readonly') THEN CREATE ROLE analis_readonly NOLOGIN; END IF;
END
$$;

-- Hak koneksi dan skema
GRANT CONNECT ON DATABASE keuangan_pribadi TO pengguna_app, admin_db, analis_readonly;
GRANT USAGE ON SCHEMA public TO pengguna_app, admin_db, analis_readonly;

-- View dibuat ulang di bawah. Dihapus lebih dulu agar GRANT ... ON ALL TABLES berikut
-- tidak ikut mencakup view saat skrip ini dijalankan ulang.
DROP VIEW IF EXISTS v_ringkasan_kategori;

-- Aplikasi: operasi harian saja (tidak boleh DROP/ALTER/GRANT)
GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA public TO pengguna_app;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA public TO pengguna_app;
GRANT EXECUTE ON PROCEDURE sp_catat_pengeluaran(INTEGER, INTEGER, INTEGER, DATE, NUMERIC, VARCHAR) TO pengguna_app;

-- Perbaikan temuan: akun aplikasi tidak boleh membaca password_hash.
-- Hak SELECT pada tabel pengguna dicabut lalu diberikan hanya untuk kolom yang perlu.
REVOKE SELECT ON pengguna FROM pengguna_app;
GRANT SELECT (id_pengguna, nama, email, dibuat_pada) ON pengguna TO pengguna_app;

-- Administrator: pemeliharaan, backup, dan restore
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO admin_db;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO admin_db;
-- admin_db melewati row-level security agar dapat membaca seluruh baris (backup dan pemeliharaan).
-- Mengubah atau menghapus struktur tabel (DROP/ALTER) tetap hak pemilik tabel (postgres).
ALTER ROLE admin_db BYPASSRLS;

-- Analis: hanya ringkasan agregat tanpa identitas dan catatan
CREATE OR REPLACE VIEW v_ringkasan_kategori AS
SELECT k.nama_kategori AS kategori, SUM(t.jumlah) AS total
FROM transaksi t JOIN kategori k ON k.id_kategori = t.id_kategori
GROUP BY k.nama_kategori;

GRANT SELECT ON v_ringkasan_kategori TO analis_readonly;

-- Row-level security: pengguna_app hanya melihat dan mengubah baris milik pengguna
-- yang sedang aktif. Aplikasi menetapkannya per sesi dengan:
--   SET app.id_pengguna = '1';
-- Bila belum ditetapkan, tidak ada baris yang terlihat. Superuser dan pemilik tabel
-- (postgres) tidak terkena RLS, sehingga skrip 01 sampai 05 tetap berjalan normal.
ALTER TABLE transaksi        ENABLE ROW LEVEL SECURITY;
ALTER TABLE dompet           ENABLE ROW LEVEL SECURITY;
ALTER TABLE anggaran_bulanan ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS p_transaksi_milik_sendiri ON transaksi;
CREATE POLICY p_transaksi_milik_sendiri ON transaksi TO pengguna_app
  USING (id_pengguna = NULLIF(current_setting('app.id_pengguna', true), '')::INTEGER);

DROP POLICY IF EXISTS p_dompet_milik_sendiri ON dompet;
CREATE POLICY p_dompet_milik_sendiri ON dompet TO pengguna_app
  USING (id_pengguna = NULLIF(current_setting('app.id_pengguna', true), '')::INTEGER);

DROP POLICY IF EXISTS p_anggaran_milik_sendiri ON anggaran_bulanan;
CREATE POLICY p_anggaran_milik_sendiri ON anggaran_bulanan TO pengguna_app
  USING (id_pengguna = NULLIF(current_setting('app.id_pengguna', true), '')::INTEGER);

-- Akun demonstrasi (aktifkan secara lokal setelah mengganti kata sandi)
-- CREATE ROLE demo_app LOGIN PASSWORD '<ganti_kata_sandi>' IN ROLE pengguna_app;
-- Uji role lain tanpa login, sebagai postgres:
--   SET ROLE analis_readonly;  SELECT * FROM v_ringkasan_kategori;  -- berhasil
--                              SELECT * FROM transaksi;             -- ERROR permission denied
--   RESET ROLE;  SET ROLE admin_db;  SELECT COUNT(*) FROM transaksi; -- seluruh baris (bypass RLS)
--                                    DROP TABLE log_peringatan;      -- ERROR must be owner of table
--   RESET ROLE;
-- Uji sebagai demo_app (psql -U demo_app -d keuangan_pribadi):
--   SELECT COUNT(*) FROM transaksi;                 -- 0 baris (app.id_pengguna belum diset)
--   SET app.id_pengguna = '1';
--   SELECT COUNT(*) FROM transaksi;                 -- hanya baris milik pengguna 1
--   SELECT * FROM pengguna;                         -- ERROR permission denied (kolom password_hash)
--   SELECT id_pengguna, nama, email FROM pengguna;  -- berhasil
--   DROP TABLE log_peringatan;                      -- ERROR must be owner of table
-- Hapus setelah selesai: DROP OWNED BY demo_app; DROP ROLE demo_app;

-- Bukti hak akses (baris \echo hanya dikenali psql)
\echo
\echo '=== Hak akses tabel untuk pengguna_app dan analis_readonly ==='
\echo 'Diharapkan: pengguna_app = SELECT/INSERT/UPDATE (pengguna hanya per kolom); analis_readonly = SELECT pada v_ringkasan_kategori saja'
SELECT grantee, table_name, privilege_type
FROM information_schema.role_table_grants
WHERE grantee IN ('pengguna_app', 'analis_readonly') AND table_schema = 'public'
ORDER BY grantee, table_name, privilege_type;

\echo
\echo '=== Kolom tabel pengguna yang boleh dibaca pengguna_app ==='
\echo 'Diharapkan: id_pengguna, nama, email, dibuat_pada (TANPA password_hash)'
SELECT grantee, column_name, privilege_type
FROM information_schema.role_column_grants
WHERE grantee = 'pengguna_app' AND table_name = 'pengguna' AND privilege_type = 'SELECT'
ORDER BY column_name;

\echo
\echo '=== Policy row-level security (pembatas baris per pengguna) ==='
\echo 'Diharapkan: 3 policy, pada transaksi, dompet, dan anggaran_bulanan'
SELECT tablename, policyname, roles FROM pg_policies WHERE schemaname = 'public' ORDER BY tablename;

\echo
\echo '=== Ringkasan per kategori untuk analis (tanpa identitas dan catatan) ==='
SELECT * FROM v_ringkasan_kategori;

-- ---------------------------------------------------------------------
-- BACKUP DAN RECOVERY (dijalankan dari terminal, bukan dari psql)
--   Backup  : pg_dump -U postgres -f backup_keuangan_AAAAMMDD.sql keuangan_pribadi
--   Recovery: psql -U postgres -c "DROP DATABASE keuangan_pribadi;"       (simulasi data hilang)
--             psql -U postgres -c "CREATE DATABASE keuangan_pribadi;"
--             psql -U postgres -d keuangan_pribadi -f backup_keuangan_AAAAMMDD.sql
--   Verifikasi: SELECT COUNT(*) FROM transaksi;  (harus sama dengan sebelum backup)
-- Catatan: role bersifat global dan tidak ikut dalam dump satu database. Bila perlu,
-- simpan juga:  pg_dumpall -U postgres --globals-only -f roles_AAAAMMDD.sql
-- ---------------------------------------------------------------------
