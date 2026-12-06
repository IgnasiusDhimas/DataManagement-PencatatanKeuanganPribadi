<?php
declare(strict_types=1);
session_start();
date_default_timezone_set('Asia/Jakarta');

// ---------------------------------------------------------------------
// Antarmuka web sederhana untuk database keuangan_pribadi (PostgreSQL).
// Koneksi memakai role web_app (anggota pengguna_app), bukan postgres, sehingga
// hak akses per kolom dan row-level security dari 06_keamanan_backup.sql berlaku.
// Semua query memakai prepared statement.
// ---------------------------------------------------------------------

function e($s): string
{
    return htmlspecialchars((string)$s, ENT_QUOTES, 'UTF-8');
}

function rupiah($v): string
{
    return 'Rp ' . number_format((float)$v, 0, ',', '.');
}

function q(PDO $pdo, string $sql, array $params = []): array
{
    $st = $pdo->prepare($sql);
    $st->execute($params);
    return $st->fetchAll();
}

function flash(string $tipe, string $pesan, string $detail = ''): void
{
    $_SESSION['flash'] = ['tipe' => $tipe, 'pesan' => $pesan, 'detail' => $detail];
}

function csrf_ok(): bool
{
    return isset($_POST['csrf'], $_SESSION['csrf'])
        && hash_equals((string)$_SESSION['csrf'], (string)$_POST['csrf']);
}

function angka_valid(string $v, bool $harusPositif): bool
{
    if (!preg_match('/^\d{1,10}(\.\d{1,2})?$/', $v)) {
        return false;
    }
    return $harusPositif ? (float)$v > 0 : true;
}

function tanggal_valid(string $tgl): bool
{
    $d = DateTime::createFromFormat('Y-m-d', $tgl);
    return $d !== false && $d->format('Y-m-d') === $tgl;
}

// Bulan terakhir yang memiliki anggaran atau transaksi; jika kosong, bulan berjalan.
function bulan_default(PDO $pdo, int $uid): array
{
    $a = q($pdo, 'SELECT MAX(tahun * 100 + bulan) AS ym FROM anggaran_bulanan WHERE id_pengguna = ?', [$uid])[0]['ym'];
    $b = q(
        $pdo,
        'SELECT MAX(EXTRACT(YEAR FROM tanggal) * 100 + EXTRACT(MONTH FROM tanggal)) AS ym FROM transaksi WHERE id_pengguna = ?',
        [$uid]
    )[0]['ym'];
    $ym = max((int)$a, (int)$b);
    if ($ym === 0) {
        return [(int)date('n'), (int)date('Y')];
    }
    return [$ym % 100, intdiv($ym, 100)];
}

$NAMA_BULAN = [
    1 => 'Januari', 2 => 'Februari', 3 => 'Maret', 4 => 'April', 5 => 'Mei', 6 => 'Juni',
    7 => 'Juli', 8 => 'Agustus', 9 => 'September', 10 => 'Oktober', 11 => 'November', 12 => 'Desember',
];

// ---- Konfigurasi koneksi (config.local.php, tidak ikut dikumpulkan) ----
$fileKonfig = __DIR__ . '/config.local.php';
if (!is_file($fileKonfig)) {
    http_response_code(500);
    exit('<p style="font-family:sans-serif">Berkas <b>config.local.php</b> belum ada. '
        . 'Salin <b>config.example.php</b> menjadi <b>config.local.php</b>, lalu isi kata sandi role web_app.</p>');
}
$cfg = require $fileKonfig;

try {
    $pdo = new PDO(
        sprintf('pgsql:host=%s;port=%d;dbname=%s', $cfg['host'], (int)$cfg['port'], $cfg['dbname']),
        $cfg['user'],
        $cfg['password'],
        [
            PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES   => false,
        ]
    );
} catch (PDOException $ex) {
    http_response_code(500);
    exit('<p style="font-family:sans-serif">Gagal terhubung ke database: ' . e($ex->getMessage()) . '</p>');
}

if (empty($_SESSION['csrf'])) {
    $_SESSION['csrf'] = bin2hex(random_bytes(16));
}
$csrf = (string)$_SESSION['csrf'];
$hariIni = date('Y-m-d');

// ---- Daftar pengguna (kolom yang boleh dibaca: tanpa password_hash) ----
$users = q($pdo, 'SELECT id_pengguna, nama FROM pengguna ORDER BY id_pengguna');
$idsPengguna = array_map(static fn($r) => (int)$r['id_pengguna'], $users);

// ---- Pilih pengguna (simulasi login) ----
if ($_SERVER['REQUEST_METHOD'] === 'POST' && ($_POST['aksi'] ?? '') === 'pilih_pengguna') {
    if (!csrf_ok()) {
        http_response_code(400);
        exit('Token tidak valid.');
    }
    $pid = (int)($_POST['uid'] ?? 0);
    if (in_array($pid, $idsPengguna, true)) {
        $_SESSION['uid'] = $pid;
    }
    header('Location: index.php');
    exit;
}

$uid = (int)($_SESSION['uid'] ?? 0);
if (!in_array($uid, $idsPengguna, true)) {
    $uid = 0;
}
$namaPengguna = '';
foreach ($users as $u) {
    if ((int)$u['id_pengguna'] === $uid) {
        $namaPengguna = (string)$u['nama'];
    }
}

// ---- Aktifkan row-level security untuk pengguna ini (per koneksi) ----
if ($uid > 0) {
    q($pdo, "SELECT set_config('app.id_pengguna', ?, false)", [(string)$uid]);
}

// ---- Bulan dan tahun yang dilihat ----
if (isset($_POST['bulan'], $_POST['tahun'])) {
    $bulan = (int)$_POST['bulan'];
    $tahun = (int)$_POST['tahun'];
} elseif (isset($_GET['bulan'], $_GET['tahun'])) {
    $bulan = (int)$_GET['bulan'];
    $tahun = (int)$_GET['tahun'];
} elseif ($uid > 0) {
    [$bulan, $tahun] = bulan_default($pdo, $uid);
} else {
    $bulan = (int)date('n');
    $tahun = (int)date('Y');
}
if ($bulan < 1 || $bulan > 12) {
    $bulan = (int)date('n');
}
if ($tahun < 2000 || $tahun > 2100) {
    $tahun = (int)date('Y');
}
$kembali = 'index.php?bulan=' . $bulan . '&tahun=' . $tahun;
$awal = sprintf('%04d-%02d-01', $tahun, $bulan);
$akhir = date('Y-m-d', strtotime($awal . ' +1 month'));
$bulanLalu = $bulan === 1 ? 12 : $bulan - 1;
$tahunLalu = $bulan === 1 ? $tahun - 1 : $tahun;
$bulanDepan = $bulan === 12 ? 1 : $bulan + 1;
$tahunDepan = $bulan === 12 ? $tahun + 1 : $tahun;
$tgl20 = sprintf('%04d-%02d-20', $tahun, $bulan);
$tglDefault = $tgl20 > $hariIni ? $hariIni : $tgl20;

$kategori = [];
$dompet = [];
if ($uid > 0) {
    $kategori = q($pdo, 'SELECT id_kategori, nama_kategori FROM kategori ORDER BY id_kategori');
    $dompet = q($pdo, 'SELECT id_dompet, nama_dompet, saldo FROM dompet WHERE id_pengguna = ? ORDER BY id_dompet', [$uid]);
}
$katIds = array_map(static fn($r) => (int)$r['id_kategori'], $kategori);
$domIds = array_map(static fn($r) => (int)$r['id_dompet'], $dompet);

// ---- Semua aksi tulis ----
if ($uid > 0 && $_SERVER['REQUEST_METHOD'] === 'POST') {
    if (!csrf_ok()) {
        http_response_code(400);
        exit('Token tidak valid.');
    }
    $aksi = (string)($_POST['aksi'] ?? '');

    if ($aksi === 'catat') {
        // Catat pengeluaran lewat prosedur sp_catat_pengeluaran
        $idKat = (int)($_POST['id_kategori'] ?? 0);
        $idDom = (int)($_POST['id_dompet'] ?? 0);
        $tgl = trim((string)($_POST['tanggal'] ?? ''));
        $jml = str_replace(',', '.', trim((string)($_POST['jumlah'] ?? '')));
        $cat = trim((string)($_POST['catatan'] ?? ''));
        $err = [];
        if (!tanggal_valid($tgl)) {
            $err[] = 'Tanggal tidak valid.';
        } elseif ($tgl > $hariIni) {
            $err[] = 'Tanggal pengeluaran tidak boleh di masa depan.';
        }
        if (!angka_valid($jml, true)) {
            $err[] = 'Jumlah harus berupa angka lebih dari 0.';
        }
        if (strlen($cat) > 200) {
            $err[] = 'Catatan maksimal 200 karakter.';
        }
        if (!in_array($idKat, $katIds, true)) {
            $err[] = 'Kategori tidak valid.';
        }
        if (!in_array($idDom, $domIds, true)) {
            $err[] = 'Dompet tidak valid.';
        }
        if ($err) {
            flash('gagal', implode(' ', $err));
        } else {
            $sqlLog = 'SELECT COUNT(*) AS n FROM log_peringatan l '
                . 'JOIN transaksi t ON t.id_transaksi = l.id_transaksi WHERE t.id_pengguna = ?';
            $sebelum = (int)q($pdo, $sqlLog, [$uid])[0]['n'];
            try {
                $st = $pdo->prepare(
                    'CALL sp_catat_pengeluaran(CAST(? AS integer), CAST(? AS integer), CAST(? AS integer), '
                    . 'CAST(? AS date), CAST(? AS numeric), CAST(? AS varchar))'
                );
                $st->execute([$uid, $idKat, $idDom, $tgl, $jml, $cat === '' ? null : $cat]);
                $sesudah = (int)q($pdo, $sqlLog, [$uid])[0]['n'];
                if ($sesudah > $sebelum) {
                    flash('peringatan', 'Pengeluaran dicatat (COMMIT), tetapi trigger mendeteksi anggaran terlampaui. '
                        . 'Lihat panel Peringatan anggaran.');
                } else {
                    flash('sukses', 'Pengeluaran dicatat dan saldo dompet berkurang (COMMIT).');
                }
            } catch (PDOException $ex) {
                $pesan = match ((string)$ex->getCode()) {
                    '23514' => 'Ditolak oleh aturan CHECK, misalnya saldo dompet tidak cukup.',
                    '23503' => 'Ditolak oleh foreign key: data rujukan tidak ada.',
                    '42501' => 'Ditolak oleh hak akses atau row-level security.',
                    'P0001' => 'Ditolak oleh prosedur: dompet tidak ditemukan untuk pengguna ini.',
                    default => 'Transaksi gagal.',
                };
                flash('gagal', $pesan . ' Semua perubahan dibatalkan (ROLLBACK): transaksi tidak tercatat dan saldo tidak berubah.', $ex->getMessage());
            }
        }
    } elseif ($aksi === 'tambah_dompet') {
        $namaDompet = trim((string)($_POST['nama_dompet'] ?? ''));
        $saldoAwal = str_replace(',', '.', trim((string)($_POST['saldo_awal'] ?? '0')));
        $err = [];
        if ($namaDompet === '' || strlen($namaDompet) > 50) {
            $err[] = 'Nama dompet wajib diisi (maksimal 50 karakter).';
        }
        if (!angka_valid($saldoAwal, false)) {
            $err[] = 'Saldo awal harus berupa angka 0 atau lebih.';
        }
        if ($err) {
            flash('gagal', implode(' ', $err));
        } else {
            try {
                $st = $pdo->prepare('INSERT INTO dompet (id_pengguna, nama_dompet, saldo) VALUES (?, ?, CAST(? AS numeric))');
                $st->execute([$uid, $namaDompet, $saldoAwal]);
                flash('sukses', 'Dompet ' . $namaDompet . ' ditambahkan.');
            } catch (PDOException $ex) {
                if ((string)$ex->getCode() === '23505') {
                    flash('gagal', 'Dompet bernama ' . $namaDompet . ' sudah ada. Dompet berlaku terus dan tidak dibuat per bulan; '
                        . 'nama dompet harus unik untuk tiap pengguna (aturan UNIQUE).', $ex->getMessage());
                } else {
                    flash('gagal', 'Dompet gagal ditambahkan.', $ex->getMessage());
                }
            }
        }
    } elseif ($aksi === 'atur_anggaran') {
        $idKat = (int)($_POST['id_kategori'] ?? 0);
        $batas = str_replace(',', '.', trim((string)($_POST['batas'] ?? '')));
        $err = [];
        if (!in_array($idKat, $katIds, true)) {
            $err[] = 'Kategori tidak valid.';
        }
        if (!angka_valid($batas, true)) {
            $err[] = 'Batas anggaran harus berupa angka lebih dari 0.';
        }
        if ($err) {
            flash('gagal', implode(' ', $err));
        } else {
            try {
                $st = $pdo->prepare(
                    'INSERT INTO anggaran_bulanan (id_pengguna, id_kategori, bulan, tahun, batas) '
                    . 'VALUES (?, ?, ?, ?, CAST(? AS numeric)) '
                    . 'ON CONFLICT (id_pengguna, id_kategori, bulan, tahun) DO UPDATE SET batas = EXCLUDED.batas'
                );
                $st->execute([$uid, $idKat, $bulan, $tahun, $batas]);
                flash('sukses', 'Anggaran disimpan untuk ' . $NAMA_BULAN[$bulan] . ' ' . $tahun . '.');
            } catch (PDOException $ex) {
                flash('gagal', 'Anggaran gagal disimpan.', $ex->getMessage());
            }
        }
    } elseif ($aksi === 'salin_anggaran') {
        // Salin anggaran bulan sebelumnya (yang sudah ada pada bulan ini tidak diubah)
        try {
            $st = $pdo->prepare(
                'INSERT INTO anggaran_bulanan (id_pengguna, id_kategori, bulan, tahun, batas) '
                . 'SELECT id_pengguna, id_kategori, CAST(? AS smallint), CAST(? AS smallint), batas '
                . 'FROM anggaran_bulanan WHERE id_pengguna = ? AND bulan = ? AND tahun = ? '
                . 'ON CONFLICT (id_pengguna, id_kategori, bulan, tahun) DO NOTHING'
            );
            $st->execute([$bulan, $tahun, $uid, $bulanLalu, $tahunLalu]);
            $n = $st->rowCount();
            if ($n > 0) {
                flash('sukses', $n . ' anggaran disalin dari ' . $NAMA_BULAN[$bulanLalu] . ' ' . $tahunLalu . '.');
            } else {
                flash('gagal', 'Tidak ada anggaran baru yang disalin: bulan sebelumnya kosong atau semua kategori sudah punya anggaran.');
            }
        } catch (PDOException $ex) {
            flash('gagal', 'Anggaran gagal disalin.', $ex->getMessage());
        }
    }
    header('Location: ' . $kembali);
    exit;
}

// ---- Data untuk ditampilkan ----
$laporan = [];
$transaksiBulan = [];
$peringatan = [];
$info = ['u' => '', 'a' => ''];
$totalSaldo = 0.0;
foreach ($dompet as $d) {
    $totalSaldo += (float)$d['saldo'];
}
if ($uid > 0) {
    $laporan = q(
        $pdo,
        'SELECT k.nama_kategori, a.batas, '
        . 'COALESCE(SUM(t.jumlah), 0) AS terpakai, '
        . 'a.batas - COALESCE(SUM(t.jumlah), 0) AS sisa, '
        . 'ROUND(COALESCE(SUM(t.jumlah), 0) / a.batas * 100, 1) AS persen '
        . 'FROM anggaran_bulanan a '
        . 'JOIN kategori k ON k.id_kategori = a.id_kategori '
        . 'LEFT JOIN transaksi t ON t.id_pengguna = a.id_pengguna AND t.id_kategori = a.id_kategori '
        . 'AND EXTRACT(MONTH FROM t.tanggal) = a.bulan AND EXTRACT(YEAR FROM t.tanggal) = a.tahun '
        . 'WHERE a.id_pengguna = ? AND a.bulan = ? AND a.tahun = ? '
        . 'GROUP BY k.nama_kategori, a.batas ORDER BY MIN(a.id_anggaran)',
        [$uid, $bulan, $tahun]
    );
    $transaksiBulan = q(
        $pdo,
        'SELECT t.id_transaksi, t.tanggal, k.nama_kategori, d.nama_dompet, t.jumlah, t.catatan '
        . 'FROM transaksi t '
        . 'JOIN kategori k ON k.id_kategori = t.id_kategori '
        . 'JOIN dompet d ON d.id_dompet = t.id_dompet '
        . 'WHERE t.id_pengguna = ? AND t.tanggal >= CAST(? AS date) AND t.tanggal < CAST(? AS date) '
        . 'ORDER BY t.tanggal DESC, t.id_transaksi DESC',
        [$uid, $awal, $akhir]
    );
    $peringatan = q(
        $pdo,
        'SELECT l.id_log, l.waktu, l.pesan FROM log_peringatan l '
        . 'JOIN transaksi t ON t.id_transaksi = l.id_transaksi '
        . 'WHERE t.id_pengguna = ? AND t.tanggal >= CAST(? AS date) AND t.tanggal < CAST(? AS date) '
        . 'ORDER BY l.id_log DESC',
        [$uid, $awal, $akhir]
    );
    $info = q($pdo, "SELECT current_user AS u, current_setting('app.id_pengguna', true) AS a")[0];
}

$flash = $_SESSION['flash'] ?? null;
unset($_SESSION['flash']);
?>
<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Keuangan Pribadi</title>
<style>
  :root { --bg:#f4f6fb; --kartu:#fff; --teks:#1e293b; --muted:#64748b; --garis:#e2e8f0;
          --biru:#2563eb; --hijau:#16a34a; --kuning:#d97706; --merah:#dc2626; }
  * { box-sizing: border-box; }
  body { margin:0; font-family: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;
         background:var(--bg); color:var(--teks); }
  header { background:#1e3a8a; color:#fff; padding:14px 24px; display:flex; flex-wrap:wrap;
           gap:12px; align-items:center; justify-content:space-between; }
  header h1 { font-size:18px; margin:0; }
  header form { display:flex; gap:8px; align-items:center; margin:0; }
  main { max-width:1100px; margin:20px auto; padding:0 16px; }
  .grid { display:grid; grid-template-columns: 1.4fr 1fr; gap:16px; }
  @media (max-width: 860px) { .grid { grid-template-columns: 1fr; } }
  .kartu { background:var(--kartu); border:1px solid var(--garis); border-radius:12px;
           padding:16px 18px; margin-bottom:16px; }
  .kartu h2 { font-size:15px; margin:0 0 12px; }
  table { width:100%; border-collapse:collapse; font-size:14px; }
  th, td { text-align:left; padding:7px 6px; border-bottom:1px solid var(--garis); vertical-align:top; }
  th { color:var(--muted); font-weight:600; font-size:12px; text-transform:uppercase; letter-spacing:.03em; }
  td.angka, th.angka { text-align:right; white-space:nowrap; }
  .bar { height:8px; background:#e5e7eb; border-radius:6px; overflow:hidden; margin-top:4px; }
  .bar > span { display:block; height:100%; }
  .hijau > span { background:var(--hijau); } .kuning > span { background:var(--kuning); }
  .merah > span { background:var(--merah); }
  .lencana { display:inline-block; font-size:11px; padding:1px 7px; border-radius:99px;
             background:#fee2e2; color:var(--merah); margin-left:6px; font-weight:600; }
  label { display:block; font-size:13px; color:var(--muted); margin:10px 0 4px; }
  input, select, button { font:inherit; }
  input[type=text], input[type=number], input[type=date], select {
    width:100%; padding:8px 10px; border:1px solid var(--garis); border-radius:8px; background:#fff; }
  button { padding:8px 14px; border:0; border-radius:8px; background:var(--biru); color:#fff; cursor:pointer; }
  button.kecil { padding:5px 10px; font-size:13px; }
  button.merah-tipis { background:#fee2e2; color:var(--merah); padding:3px 9px; font-size:12px; }
  button.abu { background:#e2e8f0; color:#334155; }
  .nav { display:flex; gap:8px; align-items:center; flex-wrap:wrap; margin-bottom:10px; }
  .nav a { text-decoration:none; background:#eef2ff; color:#3730a3; padding:5px 10px; border-radius:8px; font-size:13px; }
  .nav strong { font-size:15px; }
  .info { font-size:12px; color:var(--muted); }
  .pesan { padding:12px 14px; border-radius:10px; margin-bottom:16px; font-size:14px; }
  .pesan.sukses { background:#dcfce7; color:#14532d; } .pesan.gagal { background:#fee2e2; color:#7f1d1d; }
  .pesan.peringatan { background:#fef3c7; color:#78350f; }
  details { margin-top:6px; font-size:12px; } code { font-family: ui-monospace, Consolas, monospace; }
  .kosong { color:var(--muted); font-size:14px; }
  form.baris { display:inline; margin:0; }
</style>
</head>
<body>
<header>
  <h1>Keuangan Pribadi &middot; Pencatatan Pengeluaran dan Anggaran</h1>
  <form method="post" action="index.php">
    <input type="hidden" name="csrf" value="<?= e($csrf) ?>">
    <input type="hidden" name="aksi" value="pilih_pengguna">
    <label for="uid" style="margin:0;color:#c7d2fe">Pengguna (simulasi login):</label>
    <select name="uid" id="uid" style="width:auto">
      <option value="0">Pilih pengguna...</option>
      <?php foreach ($users as $u): ?>
        <option value="<?= (int)$u['id_pengguna'] ?>" <?= (int)$u['id_pengguna'] === $uid ? 'selected' : '' ?>>
          <?= e($u['nama']) ?>
        </option>
      <?php endforeach; ?>
    </select>
    <button type="submit" class="kecil">Masuk</button>
  </form>
</header>
<main>
<?php if ($flash): ?>
  <div class="pesan <?= e($flash['tipe']) ?>">
    <?= e($flash['pesan']) ?>
    <?php if ($flash['detail'] !== ''): ?>
      <details><summary>Detail teknis dari PostgreSQL</summary><code><?= e($flash['detail']) ?></code></details>
    <?php endif; ?>
  </div>
<?php endif; ?>

<?php if ($uid === 0): ?>
  <div class="kartu"><p class="kosong">Pilih pengguna di pojok kanan atas untuk melihat dashboard. Aplikasi ini
    berjalan sebagai role <code>web_app</code>, dan baris yang terlihat dibatasi oleh row-level security.</p></div>
<?php else: ?>
<div class="grid">
  <div>
    <div class="kartu">
      <h2><?= e($namaPengguna) ?> &middot; anggaran vs pengeluaran</h2>
      <div class="nav">
        <a href="index.php?bulan=<?= $bulanLalu ?>&amp;tahun=<?= $tahunLalu ?>">&laquo; <?= e($NAMA_BULAN[$bulanLalu]) ?></a>
        <strong><?= e($NAMA_BULAN[$bulan]) ?> <?= $tahun ?></strong>
        <a href="index.php?bulan=<?= $bulanDepan ?>&amp;tahun=<?= $tahunDepan ?>"><?= e($NAMA_BULAN[$bulanDepan]) ?> &raquo;</a>
      </div>
      <?php if (!$laporan): ?>
        <p class="kosong">Belum ada anggaran untuk <?= e($NAMA_BULAN[$bulan]) ?> <?= $tahun ?>.
          Atur anggaran di panel kanan, atau salin dari bulan sebelumnya.</p>
      <?php else: ?>
        <table>
          <tr><th>Kategori</th><th class="angka">Batas</th><th class="angka">Terpakai</th><th class="angka">Sisa</th></tr>
          <?php foreach ($laporan as $r):
              $p = (float)$r['persen'];
              $lebar = max(0, min(100, $p));
              $kelas = $p > 100 ? 'merah' : ($p >= 80 ? 'kuning' : 'hijau'); ?>
            <tr>
              <td>
                <?= e($r['nama_kategori']) ?>
                <?php if ($p > 100): ?><span class="lencana">Melebihi anggaran</span><?php endif; ?>
                <div class="bar <?= $kelas ?>"><span style="width:<?= $lebar ?>%"></span></div>
                <span class="info"><?= e(number_format($p, 1, ',', '.')) ?>% terpakai</span>
              </td>
              <td class="angka"><?= e(rupiah($r['batas'])) ?></td>
              <td class="angka"><?= e(rupiah($r['terpakai'])) ?></td>
              <td class="angka" style="color:<?= (float)$r['sisa'] < 0 ? 'var(--merah)' : 'inherit' ?>"><?= e(rupiah($r['sisa'])) ?></td>
            </tr>
          <?php endforeach; ?>
        </table>
      <?php endif; ?>
      <form method="post" action="index.php" style="margin-top:12px">
        <input type="hidden" name="csrf" value="<?= e($csrf) ?>">
        <input type="hidden" name="aksi" value="salin_anggaran">
        <input type="hidden" name="bulan" value="<?= $bulan ?>">
        <input type="hidden" name="tahun" value="<?= $tahun ?>">
        <button type="submit" class="kecil abu">Salin anggaran dari <?= e($NAMA_BULAN[$bulanLalu]) ?> <?= $tahunLalu ?></button>
        <span class="info">Kategori yang sudah punya anggaran bulan ini tidak diubah.</span>
      </form>
    </div>

    <div class="kartu">
      <h2>Pengeluaran &middot; <?= e($NAMA_BULAN[$bulan]) ?> <?= $tahun ?></h2>
      <?php if (!$transaksiBulan): ?>
        <p class="kosong">Belum ada pengeluaran pada bulan ini.</p>
      <?php else: ?>
        <table>
          <tr><th>Tanggal</th><th>Kategori</th><th>Dompet</th><th>Catatan</th><th class="angka">Jumlah</th></tr>
          <?php foreach ($transaksiBulan as $t): ?>
            <tr>
              <td><?= e($t['tanggal']) ?></td>
              <td><?= e($t['nama_kategori']) ?></td>
              <td><?= e($t['nama_dompet']) ?></td>
              <td><?= e($t['catatan']) ?></td>
              <td class="angka"><?= e(rupiah($t['jumlah'])) ?></td>
            </tr>
          <?php endforeach; ?>
        </table>
      <?php endif; ?>
    </div>

    <div class="kartu">
      <h2>Peringatan anggaran (trigger) &middot; <?= e($NAMA_BULAN[$bulan]) ?> <?= $tahun ?></h2>
      <?php if (!$peringatan): ?>
        <p class="kosong">Belum ada peringatan pada bulan ini.</p>
      <?php else: ?>
        <table>
          <?php foreach ($peringatan as $p): ?>
            <tr><td><span class="info"><?= e($p['waktu']) ?></span><br><?= e($p['pesan']) ?></td></tr>
          <?php endforeach; ?>
        </table>
      <?php endif; ?>
    </div>
  </div>

  <div>
    <div class="kartu">
      <h2>Saldo dompet</h2>
      <?php if (!$dompet): ?>
        <p class="kosong">Belum ada dompet. Tambahkan di bawah.</p>
      <?php else: ?>
        <table>
          <?php foreach ($dompet as $d): ?>
            <tr><td><?= e($d['nama_dompet']) ?></td><td class="angka"><?= e(rupiah($d['saldo'])) ?></td></tr>
          <?php endforeach; ?>
          <tr><td><strong>Total</strong></td><td class="angka"><strong><?= e(rupiah($totalSaldo)) ?></strong></td></tr>
        </table>
      <?php endif; ?>
    </div>

    <div class="kartu">
      <h2>Catat pengeluaran</h2>
      <?php if (!$dompet): ?>
        <p class="kosong">Tambahkan dompet terlebih dahulu.</p>
      <?php else: ?>
      <form method="post" action="index.php">
        <input type="hidden" name="csrf" value="<?= e($csrf) ?>">
        <input type="hidden" name="aksi" value="catat">
        <input type="hidden" name="bulan" value="<?= $bulan ?>">
        <input type="hidden" name="tahun" value="<?= $tahun ?>">
        <label for="id_kategori">Kategori</label>
        <select name="id_kategori" id="id_kategori" required>
          <?php foreach ($kategori as $k): ?>
            <option value="<?= (int)$k['id_kategori'] ?>"><?= e($k['nama_kategori']) ?></option>
          <?php endforeach; ?>
        </select>
        <label for="id_dompet">Dompet</label>
        <select name="id_dompet" id="id_dompet" required>
          <?php foreach ($dompet as $d): ?>
            <option value="<?= (int)$d['id_dompet'] ?>"><?= e($d['nama_dompet']) ?> (<?= e(rupiah($d['saldo'])) ?>)</option>
          <?php endforeach; ?>
        </select>
        <label for="tanggal">Tanggal</label>
        <input type="date" name="tanggal" id="tanggal" value="<?= e($tglDefault) ?>" max="<?= e($hariIni) ?>" required>
        <label for="jumlah">Jumlah (Rp)</label>
        <input type="number" name="jumlah" id="jumlah" min="1" step="1" placeholder="contoh: 25000" required>
        <label for="catatan">Catatan (opsional)</label>
        <input type="text" name="catatan" id="catatan" maxlength="200">
        <p style="margin:14px 0 0"><button type="submit">Simpan pengeluaran</button></p>
        <p class="info">Disimpan lewat prosedur <code>sp_catat_pengeluaran</code>: tambah transaksi dan kurangi saldo
          sebagai satu kesatuan. Jika salah satu gagal, keduanya dibatalkan.</p>
      </form>
      <?php endif; ?>
    </div>

    <div class="kartu">
      <h2>Atur anggaran &middot; <?= e($NAMA_BULAN[$bulan]) ?> <?= $tahun ?></h2>
      <form method="post" action="index.php">
        <input type="hidden" name="csrf" value="<?= e($csrf) ?>">
        <input type="hidden" name="aksi" value="atur_anggaran">
        <input type="hidden" name="bulan" value="<?= $bulan ?>">
        <input type="hidden" name="tahun" value="<?= $tahun ?>">
        <label for="ang_kategori">Kategori</label>
        <select name="id_kategori" id="ang_kategori" required>
          <?php foreach ($kategori as $k): ?>
            <option value="<?= (int)$k['id_kategori'] ?>"><?= e($k['nama_kategori']) ?></option>
          <?php endforeach; ?>
        </select>
        <label for="batas">Batas anggaran (Rp)</label>
        <input type="number" name="batas" id="batas" min="1" step="1" placeholder="contoh: 500000" required>
        <p style="margin:14px 0 0"><button type="submit">Simpan anggaran</button></p>
        <p class="info">Jika kategori itu sudah punya anggaran pada bulan ini, batasnya diperbarui.</p>
      </form>
    </div>

    <div class="kartu">
      <h2>Tambah dompet baru</h2>
      <form method="post" action="index.php">
        <input type="hidden" name="csrf" value="<?= e($csrf) ?>">
        <input type="hidden" name="aksi" value="tambah_dompet">
        <input type="hidden" name="bulan" value="<?= $bulan ?>">
        <input type="hidden" name="tahun" value="<?= $tahun ?>">
        <label for="nama_dompet">Nama dompet</label>
        <input type="text" name="nama_dompet" id="nama_dompet" maxlength="50" placeholder="contoh: Rekening" required>
        <label for="saldo_awal">Saldo awal (Rp)</label>
        <input type="number" name="saldo_awal" id="saldo_awal" min="0" step="1" value="0" required>
        <p style="margin:14px 0 0"><button type="submit">Tambah dompet</button></p>
        <p class="info">Dompet berlaku terus, tidak dibuat per bulan, dan namanya unik untuk tiap pengguna
          (aturan UNIQUE pada tabel dompet).</p>
      </form>
    </div>

    <div class="kartu">
      <h2>Informasi sesi</h2>
      <p class="info" style="margin:0">Aplikasi terhubung ke database sebagai role <code><?= e($info['u']) ?></code>
        dengan <code>app.id_pengguna = <?= e($info['a']) ?></code>. Database hanya memperlihatkan dan mengizinkan
        perubahan data milik pengguna ini. Pengujian keamanan (hak akses, RLS, DROP ditolak) dilakukan di
        psql dan terdokumentasi pada laporan.</p>
    </div>
  </div>
</div>
<?php endif; ?>
</main>
</body>
</html>
