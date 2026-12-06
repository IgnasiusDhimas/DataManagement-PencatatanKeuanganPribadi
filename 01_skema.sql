-- =====================================================================
-- 01_skema.sql
-- Membuat tabel, kunci, dan aturan integritas.
-- Jalankan terhubung ke database keuangan_pribadi:
--   psql -U postgres -d keuangan_pribadi -f 01_skema.sql
-- =====================================================================

CREATE TABLE pengguna (
  id_pengguna   INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nama          VARCHAR(100) NOT NULL,
  email         VARCHAR(100) NOT NULL UNIQUE,
  password_hash VARCHAR(255) NOT NULL,           -- hash bcrypt/Argon2, bukan password asli
  dibuat_pada   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE kategori (
  id_kategori   INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nama_kategori VARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE dompet (
  id_dompet   INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_pengguna INTEGER NOT NULL,
  nama_dompet VARCHAR(50) NOT NULL,
  saldo       NUMERIC(12,2) NOT NULL DEFAULT 0,
  CONSTRAINT chk_saldo CHECK (saldo >= 0),
  CONSTRAINT uq_dompet UNIQUE (id_pengguna, nama_dompet),
  CONSTRAINT fk_dompet_pengguna FOREIGN KEY (id_pengguna)
    REFERENCES pengguna(id_pengguna)
);

CREATE TABLE anggaran_bulanan (
  id_anggaran INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_pengguna INTEGER NOT NULL,
  id_kategori INTEGER NOT NULL,
  bulan       SMALLINT NOT NULL,
  tahun       SMALLINT NOT NULL,
  batas       NUMERIC(12,2) NOT NULL,
  CONSTRAINT chk_bulan CHECK (bulan BETWEEN 1 AND 12),
  CONSTRAINT chk_batas CHECK (batas > 0),
  CONSTRAINT uq_anggaran UNIQUE (id_pengguna, id_kategori, bulan, tahun),
  CONSTRAINT fk_ang_pengguna FOREIGN KEY (id_pengguna) REFERENCES pengguna(id_pengguna),
  CONSTRAINT fk_ang_kategori FOREIGN KEY (id_kategori) REFERENCES kategori(id_kategori)
);

CREATE TABLE transaksi (
  id_transaksi INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_pengguna  INTEGER NOT NULL,
  id_kategori  INTEGER NOT NULL,
  id_dompet    INTEGER NOT NULL,
  tanggal      DATE NOT NULL,
  jumlah       NUMERIC(12,2) NOT NULL,
  catatan      VARCHAR(200),
  CONSTRAINT chk_jumlah CHECK (jumlah > 0),
  CONSTRAINT fk_trx_pengguna FOREIGN KEY (id_pengguna) REFERENCES pengguna(id_pengguna),
  CONSTRAINT fk_trx_kategori FOREIGN KEY (id_kategori) REFERENCES kategori(id_kategori),
  CONSTRAINT fk_trx_dompet   FOREIGN KEY (id_dompet)   REFERENCES dompet(id_dompet)
);

CREATE TABLE log_peringatan (
  id_log       INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_transaksi INTEGER NOT NULL,
  pesan        VARCHAR(255) NOT NULL,
  waktu        TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_log_trx FOREIGN KEY (id_transaksi) REFERENCES transaksi(id_transaksi)
);
