-- =====================================================================
-- 02_data_contoh.sql
-- Jalankan: psql -U postgres -d keuangan_pribadi -f 02_data_contoh.sql
-- Data contoh (buatan). Tidak ada data pribadi nyata.
-- Nilai password_hash adalah placeholder, bukan hash dari password sungguhan.
-- Saldo dompet = saldo saat ini; transaksi contoh adalah riwayat yang
-- dimasukkan langsung sehingga tidak mengubah saldo.
-- =====================================================================

INSERT INTO pengguna (nama, email, password_hash) VALUES
('Andi Pratama','andi@contoh.id','$2b$12$HASH_CONTOH_ANDI'),
('Budi Santoso','budi@contoh.id','$2b$12$HASH_CONTOH_BUDI'),
('Citra Dewi','citra@contoh.id','$2b$12$HASH_CONTOH_CITRA'),
('Dina Lestari','dina@contoh.id','$2b$12$HASH_CONTOH_DINA'),
('Eko Wijaya','eko@contoh.id','$2b$12$HASH_CONTOH_EKO');

INSERT INTO kategori (nama_kategori) VALUES
('Makan'),('Transport'),('Hiburan'),('Belanja'),('Pendidikan'),('Kesehatan');

INSERT INTO dompet (id_pengguna, nama_dompet, saldo) VALUES
(1,'Tunai',500000),(1,'E-Wallet',1200000),(2,'Rekening',3000000),
(3,'Tunai',300000),(4,'E-Wallet',800000),(5,'Rekening',2000000);

INSERT INTO anggaran_bulanan (id_pengguna, id_kategori, bulan, tahun, batas) VALUES
(1,1,11,2026,800000),(1,2,11,2026,300000),(1,3,11,2026,200000),
(2,1,11,2026,700000),(2,2,11,2026,250000),(2,4,11,2026,300000),
(3,1,11,2026,600000),(3,5,11,2026,500000);

INSERT INTO transaksi (id_pengguna, id_kategori, id_dompet, tanggal, jumlah, catatan) VALUES
(1,1,1,'2026-11-02',25000,'Makan siang'),
(1,1,2,'2026-11-05',45000,'Makan malam'),
(1,1,1,'2026-11-09',30000,'Sarapan'),
(1,2,2,'2026-11-03',20000,'Ojek online'),
(1,2,2,'2026-11-10',35000,'Bensin'),
(1,3,2,'2026-11-08',120000,'Nonton dan jajan'),
(1,3,2,'2026-11-15',90000,'Langganan streaming'),
(1,4,1,'2026-11-12',150000,'Perlengkapan kos'),
(2,1,3,'2026-11-04',60000,'Makan bersama'),
(2,2,3,'2026-11-06',40000,'Tiket kereta'),
(2,4,3,'2026-11-11',275000,'Belanja bulanan'),
(2,5,3,'2026-11-13',150000,'Buku kuliah'),
(3,1,4,'2026-11-07',35000,'Makan siang'),
(3,5,4,'2026-11-14',200000,'Kursus online'),
(4,6,5,'2026-11-16',85000,'Obat flu');

-- Verifikasi jumlah baris (minimal 5 per tabel utama)
\echo
\echo '=== Jumlah baris data contoh per tabel (syarat: minimal 5 baris per tabel utama) ==='
\echo 'Diharapkan: pengguna 5, kategori 6, dompet 6, anggaran_bulanan 8, transaksi 15'
SELECT 'pengguna' AS tabel, COUNT(*) AS jumlah_baris FROM pengguna
UNION ALL SELECT 'kategori', COUNT(*) FROM kategori
UNION ALL SELECT 'dompet', COUNT(*) FROM dompet
UNION ALL SELECT 'anggaran_bulanan', COUNT(*) FROM anggaran_bulanan
UNION ALL SELECT 'transaksi', COUNT(*) FROM transaksi;
