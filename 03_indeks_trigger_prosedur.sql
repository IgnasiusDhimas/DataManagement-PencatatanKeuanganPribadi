-- =====================================================================
-- 03_indeks_trigger_prosedur.sql
-- Indeks, trigger (fungsi trigger + trigger), dan prosedur transaksi.
-- Jalankan SETELAH 02_data_contoh.sql agar log_peringatan hanya berisi hasil pengujian:
--   psql -U postgres -d keuangan_pribadi -f 03_indeks_trigger_prosedur.sql
-- =====================================================================

-- ---------------------------------------------------------------------
-- INDEKS
-- Laporan hampir selalu menyaring transaksi per pengguna lalu rentang tanggal
-- (Q1, Q7, Q9), sehingga dipilih indeks komposit (id_pengguna, tanggal).
-- PostgreSQL tidak membuat indeks otomatis untuk foreign key, jadi indeks ini
-- juga mempercepat pencarian transaksi per pengguna.
-- ---------------------------------------------------------------------
CREATE INDEX idx_transaksi_pengguna_tanggal ON transaksi (id_pengguna, tanggal);

-- ---------------------------------------------------------------------
-- TRIGGER
-- Pemicu : setiap INSERT pada transaksi.
-- Kondisi: ada anggaran untuk pengguna + kategori + bulan + tahun transaksi,
--          dan total pengeluaran bulan itu melebihi batas.
-- Dampak : satu baris peringatan ditambahkan ke log_peringatan.
-- Di PostgreSQL trigger terdiri dari dua bagian: fungsi trigger, lalu trigger.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_cek_anggaran()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  v_batas NUMERIC(12,2);
  v_total NUMERIC(12,2);
BEGIN
  SELECT batas INTO v_batas
  FROM anggaran_bulanan
  WHERE id_pengguna = NEW.id_pengguna AND id_kategori = NEW.id_kategori
    AND bulan = EXTRACT(MONTH FROM NEW.tanggal)
    AND tahun = EXTRACT(YEAR FROM NEW.tanggal);

  IF v_batas IS NOT NULL THEN
    SELECT SUM(jumlah) INTO v_total
    FROM transaksi
    WHERE id_pengguna = NEW.id_pengguna AND id_kategori = NEW.id_kategori
      AND tanggal >= date_trunc('month', NEW.tanggal)::date
      AND tanggal <  (date_trunc('month', NEW.tanggal) + INTERVAL '1 month')::date;

    IF v_total > v_batas THEN
      INSERT INTO log_peringatan (id_transaksi, pesan)
      VALUES (NEW.id_transaksi,
              'Anggaran terlampaui: total ' || v_total || ' > batas ' || v_batas);
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_cek_anggaran ON transaksi;
CREATE TRIGGER trg_cek_anggaran
AFTER INSERT ON transaksi
FOR EACH ROW
EXECUTE FUNCTION fn_cek_anggaran();

-- ---------------------------------------------------------------------
-- PROSEDUR TRANSAKSI
-- Mencatat pengeluaran = INSERT transaksi + UPDATE saldo dompet sebagai satu kesatuan.
-- Pemanggilan CALL berjalan sebagai satu transaksi: bila salah satu langkah gagal
-- (misalnya saldo tidak cukup sehingga CHECK saldo >= 0 menolak UPDATE, atau dompet
-- bukan milik pengguna), PostgreSQL membatalkan SEMUA perubahannya (ROLLBACK otomatis).
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_catat_pengeluaran(
  p_pengguna INTEGER,
  p_kategori INTEGER,
  p_dompet   INTEGER,
  p_tanggal  DATE,
  p_jumlah   NUMERIC,
  p_catatan  VARCHAR
)
LANGUAGE plpgsql
AS $$
BEGIN
  INSERT INTO transaksi (id_pengguna, id_kategori, id_dompet, tanggal, jumlah, catatan)
  VALUES (p_pengguna, p_kategori, p_dompet, p_tanggal, p_jumlah, p_catatan);

  UPDATE dompet SET saldo = saldo - p_jumlah
  WHERE id_dompet = p_dompet AND id_pengguna = p_pengguna;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Dompet tidak ditemukan untuk pengguna ini';
  END IF;
END;
$$;
