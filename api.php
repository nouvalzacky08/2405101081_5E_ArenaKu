<?php
/* ArenaKu - api.php
   Satu pintu JSON antara frontend (js/app.js) dan database PostgreSQL.
     GET  api.php?a=boot   -> semua data yang dibutuhkan halaman (venue, booking, sparring, ulasan, dst.)
     POST api.php?a=login | daftar | logout | profil | sandi
     POST api.php?a=sync   -> simpan perubahan satu jenis data (booking, ulasan, joins, sparring, chat, pesan)
   Hak akses diperiksa di sini (server), bukan di JavaScript: user hanya dapat mengubah miliknya sendiri,
   admin dapat mengelola semuanya. Kata sandi disimpan dengan password_hash (bcrypt). */
declare(strict_types=1);
date_default_timezone_set('Asia/Jakarta');
require __DIR__ . '/config.php';                      // menyediakan $koneksi (PDO PostgreSQL)

session_set_cookie_params(['httponly' => true, 'samesite' => 'Lax']);
session_start();
header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

$db = $koneksi;
$db->setAttribute(PDO::ATTR_DEFAULT_FETCH_MODE, PDO::FETCH_ASSOC);
$db->exec("SET TIME ZONE 'UTC'");                     // semua timestamp disimpan & dikirim dalam UTC

class ApiErr extends Exception
{
    public ?string $field;
    public function __construct(string $msg, ?string $field = null) { parent::__construct($msg); $this->field = $field; }
}

function out(array $a): never
{
    echo json_encode($a, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_INVALID_UTF8_SUBSTITUTE);
    exit;
}
function fail(string $msg, ?string $field = null): never { out(['ok' => false, 'error' => $msg, 'field' => $field]); }

/* ---------- Pembantu kecil ---------- */
function pgb($v): bool { return $v === true || $v === 't' || $v === '1' || $v === 1; }
function sqlbool(bool $b): string { return $b ? 'true' : 'false'; }
function iso(string $col): string { return "to_char($col,'YYYY-MM-DD\"T\"HH24:MI:SS.MS\"Z\"')"; }
function numId($v, string $prefix): ?int
{
    return is_string($v) && preg_match('/^' . preg_quote($prefix, '/') . '(\d{1,9})$/', $v, $m) ? (int)$m[1] : null;
}
function utc(?string $isoStr): ?string
{
    if (!$isoStr) return null;
    $t = strtotime($isoStr);
    return $t === false ? null : gmdate('Y-m-d H:i:s', $t);
}
function tglSparring(array $r): string
{
    return $r['hari_offset'] !== null ? date('Y-m-d', strtotime('+' . (int)$r['hari_offset'] . ' day')) : $r['tanggal'];
}
function q(PDO $db, string $sql, array $p = []): PDOStatement { $st = $db->prepare($sql); $st->execute($p); return $st; }
function hpOk(string $v): bool { return (bool)preg_match('/^(08|\+628)\d{8,11}$/', $v); }
function cekSandi(array $u, string $pw): bool
{
    $h = (string)$u['password_hash'];
    if (strlen($h) === 64) return hash_equals($h, hash('sha256', 'arenaku|' . strtolower($u['email']) . '|' . $pw)); // akun contoh dari skrip SQL
    return password_verify($pw, $h);
}

/* ---------- Pengguna yang sedang login ---------- */
function sessionUser(PDO $db): ?array
{
    $id = $_SESSION['user']['id'] ?? null;
    if (!$id) return null;
    $u = q($db, 'SELECT id,nama,email,hp,role FROM pengguna WHERE id=?', [$id])->fetch();
    return $u ?: null;
}
function userOut(?array $u): ?array
{
    return $u ? ['nama' => $u['nama'], 'email' => $u['email'], 'hp' => (string)($u['hp'] ?? ''), 'role' => $u['role']] : null;
}
function startSession(array $u): void
{
    session_regenerate_id(true);
    $_SESSION['user'] = ['id' => (int)$u['id']];
}
function isAdmin(?array $me): bool { return $me !== null && $me['role'] === 'admin'; }

/* =====================================================================
   PEMBANGUN DATA (dibaca frontend lewat "boot" dan setelah "sync")
   ===================================================================== */
function buildVenues(PDO $db): array
{
    $rows = q($db, "SELECT v.id,v.nama,p.nama provinsi,k.nama kota,v.alamat,v.harga_mulai harga,v.rating_awal rating,
                           v.jumlah_ulasan_awal ulasan,v.badge,v.coming_soon,v.jam_buka,v.jam_tutup,v.deskripsi
                    FROM venue v JOIN kota k ON k.id=v.kota_id JOIN provinsi p ON p.id=k.provinsi_id ORDER BY v.id")->fetchAll();
    $or = []; $fs = []; $ft = []; $lp = [];
    foreach (q($db, 'SELECT vo.venue_id,o.nama FROM venue_olahraga vo JOIN olahraga o ON o.id=vo.olahraga_id ORDER BY vo.venue_id,vo.urutan')->fetchAll() as $r) $or[$r['venue_id']][] = $r['nama'];
    foreach (q($db, 'SELECT vf.venue_id,f.nama FROM venue_fasilitas vf JOIN fasilitas f ON f.id=vf.fasilitas_id ORDER BY vf.venue_id,vf.urutan')->fetchAll() as $r) $fs[$r['venue_id']][] = $r['nama'];
    foreach (q($db, 'SELECT venue_id,path FROM venue_foto ORDER BY venue_id,urutan')->fetchAll() as $r) $ft[$r['venue_id']][] = $r['path'];
    foreach (q($db, 'SELECT l.kode,l.venue_id,l.nama,o.nama olahraga,l.harga FROM lapangan l JOIN olahraga o ON o.id=l.olahraga_id ORDER BY l.id')->fetchAll() as $r)
        $lp[$r['venue_id']][] = ['id' => $r['kode'], 'nama' => $r['nama'], 'olahraga' => $r['olahraga'], 'harga' => (int)$r['harga']];
    $res = [];
    foreach ($rows as $r) {
        $id = (int)$r['id'];
        $res[] = [
            'id' => $id, 'nama' => $r['nama'], 'provinsi' => $r['provinsi'], 'kota' => $r['kota'], 'alamat' => $r['alamat'],
            'olahraga' => $or[$id] ?? [], 'harga' => (int)$r['harga'], 'rating' => (float)$r['rating'], 'ulasan' => (int)$r['ulasan'],
            'badge' => $r['badge'], 'coming_soon' => pgb($r['coming_soon']), 'jam_buka' => (int)$r['jam_buka'], 'jam_tutup' => (int)$r['jam_tutup'],
            'fasilitas' => $fs[$id] ?? [], 'deskripsi' => (string)$r['deskripsi'], 'foto' => $ft[$id] ?? [], 'lapangan' => $lp[$id] ?? []
        ];
    }
    return $res;
}

function buildBookings(PDO $db, ?array $me): array
{
    $sql = "SELECT b.id,b.kode,to_char(b.tanggal,'YYYY-MM-DD') tanggal,b.total,b.metode,b.status,b.bayar,b.hadir,b.hidden_user,
                   " . iso('b.dibuat') . " dibuat,b.pengguna_id,p.email,p.nama,p.hp,l.kode lap_kode,l.nama lap_nama,l.venue_id,v.nama venue_nama,
                   (SELECT json_agg(j.jam ORDER BY j.jam) FROM booking_jam j WHERE j.booking_id=b.id) jam
            FROM booking b JOIN pengguna p ON p.id=b.pengguna_id JOIN lapangan l ON l.id=b.lapangan_id JOIN venue v ON v.id=l.venue_id";
    if (isAdmin($me)) {
        $rows = q($db, $sql . ' ORDER BY b.dibuat,b.id')->fetchAll();
    } else {
        // Milik sendiri (lengkap) + booking aktif orang lain (disamarkan, hanya untuk menandai slot yang sudah terisi)
        $rows = q($db, $sql . " WHERE b.pengguna_id=:me OR (b.status<>'Dibatalkan' AND b.tanggal>=:min) ORDER BY b.dibuat,b.id",
            ['me' => $me['id'] ?? 0, 'min' => date('Y-m-d', strtotime('-1 day'))])->fetchAll();
    }
    $res = [];
    foreach ($rows as $r) {
        $milik = isAdmin($me) || ($me && (int)$r['pengguna_id'] === (int)$me['id']);
        $res[] = [
            'kode' => $milik ? $r['kode'] : '~' . $r['id'], 'venueId' => (int)$r['venue_id'], 'venueNama' => $milik ? $r['venue_nama'] : '',
            'lapId' => $r['lap_kode'], 'lapNama' => $milik ? $r['lap_nama'] : '', 'tanggal' => $r['tanggal'],
            'jam' => array_map('intval', json_decode((string)$r['jam'], true) ?: []), 'total' => $milik ? (int)$r['total'] : 0,
            'metode' => $milik ? (string)$r['metode'] : '', 'email' => $milik ? $r['email'] : '', 'nama' => $milik ? $r['nama'] : '',
            'hp' => $milik ? (string)$r['hp'] : '', 'status' => $r['status'], 'bayar' => $milik ? $r['bayar'] : '',
            'hadir' => $milik && pgb($r['hadir']), 'hiddenUser' => $milik && pgb($r['hidden_user']), 'dibuat' => $milik ? $r['dibuat'] : ''
        ];
    }
    return $res;
}

function buildUlasan(PDO $db, ?array $me): array
{
    $rows = q($db, 'SELECT u.id,b.kode,u.venue_id,v.nama venue_nama,u.pengguna_id,p.email,p.nama,u.bintang,u.teks,' . iso('u.waktu') . ' waktu
                    FROM ulasan u JOIN booking b ON b.id=u.booking_id JOIN venue v ON v.id=u.venue_id JOIN pengguna p ON p.id=u.pengguna_id
                    ORDER BY u.waktu,u.id')->fetchAll();
    $res = [];
    foreach ($rows as $r) {
        $milik = isAdmin($me) || ($me && (int)$r['pengguna_id'] === (int)$me['id']);
        $res[] = ['id' => 'u' . $r['id'], 'kode' => $milik ? $r['kode'] : '', 'venueId' => (int)$r['venue_id'], 'venueNama' => $r['venue_nama'],
                  'email' => $milik ? $r['email'] : '', 'nama' => $r['nama'], 'bintang' => (int)$r['bintang'], 'teks' => (string)$r['teks'], 'waktu' => $r['waktu']];
    }
    return $res;
}

function buildJoins(PDO $db, ?array $me): array
{
    $rows = q($db, "SELECT j.id,j.sparring_id,j.pengguna_id,j.hidden_user," . iso('j.dibuat') . " dibuat,s.tim,s.pic,s.kontak,s.venue_id,o.nama olahraga,
                           to_char(s.tanggal,'YYYY-MM-DD') tanggal,s.hari_offset,to_char(s.jam_mulai,'HH24:MI') jam_mulai,s.durasi,s.pembuat_id,p.email,p.nama
                    FROM sparring_join j JOIN sparring s ON s.id=j.sparring_id JOIN olahraga o ON o.id=s.olahraga_id JOIN pengguna p ON p.id=j.pengguna_id
                    ORDER BY j.dibuat,j.id")->fetchAll();
    $res = [];
    foreach ($rows as $r) {
        $boleh = isAdmin($me) || ($me && ((int)$r['pengguna_id'] === (int)$me['id'] || (int)$r['pembuat_id'] === (int)$me['id']));
        $res[] = ['id' => 'j' . $r['id'], 'sparId' => 's' . $r['sparring_id'], 'tim' => $r['tim'], 'pic' => $r['pic'], 'kontak' => (string)$r['kontak'],
                  'venue_id' => $r['venue_id'] !== null ? (int)$r['venue_id'] : null, 'olahraga' => $r['olahraga'], 'tanggal' => tglSparring($r),
                  'jam_mulai' => $r['jam_mulai'], 'durasi' => (int)$r['durasi'], 'email' => $boleh ? $r['email'] : '',
                  'nama' => $boleh ? $r['nama'] : explode(' ', $r['nama'])[0], 'dibuat' => $r['dibuat'], 'hiddenUser' => pgb($r['hidden_user'])];
    }
    return $res;
}

function buildSparring(PDO $db, ?array $me): array
{
    $rows = q($db, "SELECT s.id,s.tim,s.pic,s.kontak,s.venue_id,o.nama olahraga,to_char(s.tanggal,'YYYY-MM-DD') tanggal,s.hari_offset,
                           to_char(s.jam_mulai,'HH24:MI') jam_mulai,s.durasi,s.level,s.biaya,s.catatan,s.pembuat_id,s.hidden_user," . iso('s.dibuat') . " dibuat,p.email,p.nama
                    FROM sparring s JOIN olahraga o ON o.id=s.olahraga_id LEFT JOIN pengguna p ON p.id=s.pembuat_id ORDER BY s.id")->fetchAll();
    $res = [];
    foreach ($rows as $r) {
        $item = ['id' => 's' . $r['id'], 'tim' => $r['tim'], 'pic' => $r['pic'], 'kontak' => (string)$r['kontak'],
                 'venue_id' => $r['venue_id'] !== null ? (int)$r['venue_id'] : null, 'olahraga' => $r['olahraga'], 'tanggal' => tglSparring($r),
                 'jam_mulai' => $r['jam_mulai'], 'durasi' => (int)$r['durasi'], 'level' => $r['level'], 'biaya' => $r['biaya'],
                 'catatan' => (string)$r['catatan'], 'dibuat' => $r['dibuat'], 'hiddenUser' => pgb($r['hidden_user'])];
        if ($r['pembuat_id'] !== null) {                      // postingan buatan user (bukan data contoh)
            $milik = isAdmin($me) || ($me && (int)$r['pembuat_id'] === (int)$me['id']);
            $item['email'] = $milik ? $r['email'] : 'anonim';  // hanya dipakai untuk membandingkan kepemilikan di frontend
            $item['nama'] = $r['nama'];
        }
        $res[] = $item;
    }
    return $res;
}

function buildChat(PDO $db, ?array $me): array
{
    if (!$me) return [];
    $sql = 'SELECT c.id,c.sparring_id,c.teks,' . iso('c.waktu') . ' waktu,pt.email pen_email,pk.email kirim_email,pk.nama kirim_nama,s.pic
            FROM chat_sparring c JOIN sparring s ON s.id=c.sparring_id JOIN pengguna pt ON pt.id=c.penantang_id LEFT JOIN pengguna pk ON pk.id=c.pengirim_id';
    $rows = isAdmin($me)
        ? q($db, $sql . ' ORDER BY c.waktu,c.id')->fetchAll()
        : q($db, $sql . ' WHERE c.penantang_id=:me OR s.pembuat_id=:me ORDER BY c.waktu,c.id', ['me' => $me['id']])->fetchAll();
    return array_map(fn($r) => [
        'id' => 'c' . $r['id'], 'sparId' => 's' . $r['sparring_id'], 'pen' => $r['pen_email'],
        'dari' => $r['kirim_email'] ?? 'pic', 'nama' => $r['kirim_nama'] ?? $r['pic'], 'teks' => $r['teks'], 'waktu' => $r['waktu']
    ], $rows);
}

function buildPesan(PDO $db, ?array $me): array
{
    if (!isAdmin($me)) return [];
    return array_map(fn($r) => ['id' => 'p' . $r['id'], 'waktu' => $r['waktu'], 'nama' => $r['nama'], 'email' => $r['email'],
                                'hp' => (string)$r['hp'], 'domisili' => (string)$r['domisili'], 'subjek' => $r['subjek'], 'pesan' => $r['pesan'],
                                'balasan' => (string)($r['balasan'] ?? ''), 'balasanWaktu' => $r['balasan_waktu'] ?? ''],
        q($db, 'SELECT id,nama,email,hp,domisili,subjek,pesan,balasan,' . iso('balasan_waktu') . ' balasan_waktu,' . iso('waktu') . ' waktu FROM pesan_kontak ORDER BY waktu,id')->fetchAll());
}

function buildUsers(PDO $db, ?array $me): array
{
    if (!isAdmin($me)) return [];
    return array_map(fn($r) => ['nama' => $r['nama'], 'email' => $r['email'], 'hp' => (string)$r['hp'], 'dibuat' => $r['dibuat']],
        q($db, "SELECT nama,email,hp," . iso('dibuat') . " dibuat FROM pengguna WHERE role='user' ORDER BY id")->fetchAll());
}

function buildKey(PDO $db, ?array $me, string $key): array
{
    return match ($key) {
        'bookings' => buildBookings($db, $me), 'ulasan' => buildUlasan($db, $me), 'joins' => buildJoins($db, $me),
        'sparring' => buildSparring($db, $me), 'chat' => buildChat($db, $me), 'pesan' => buildPesan($db, $me),
        default => throw new ApiErr('Jenis data tidak dikenal.')
    };
}

function boot(PDO $db): array
{
    $me = sessionUser($db);
    return ['ok' => true, 'user' => userOut($me), 'venues' => buildVenues($db), 'bookings' => buildBookings($db, $me),
            'ulasan' => buildUlasan($db, $me), 'joins' => buildJoins($db, $me), 'sparring' => buildSparring($db, $me),
            'chat' => buildChat($db, $me), 'pesan' => buildPesan($db, $me), 'users' => buildUsers($db, $me)];
}

/* =====================================================================
   SINKRONISASI (simpan perubahan). Urutan: hapus -> tambah -> ubah.
   ===================================================================== */
function needUser(?array $me): array
{
    if (!$me) throw new ApiErr('Silakan masuk dulu.');
    return $me;
}
function needAdmin(?array $me): array
{
    if (!isAdmin($me)) throw new ApiErr('Hanya admin yang dapat melakukan ini.');
    return $me;
}
function sp(PDO $db, string $name): void { $db->exec("SAVEPOINT $name"); }
function spBack(PDO $db, string $name): void { $db->exec("ROLLBACK TO SAVEPOINT $name"); }

function kodeBooking(PDO $db, ?string $minta): string
{
    $ada = fn(string $k): bool => (bool)q($db, 'SELECT 1 FROM booking WHERE kode=?', [$k])->fetch();
    if ($minta && preg_match('/^ARK-[A-Z0-9]{6}$/', $minta) && !$ada($minta)) return $minta;
    $abjad = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    do {
        $k = 'ARK-';
        for ($i = 0; $i < 6; $i++) $k .= $abjad[random_int(0, strlen($abjad) - 1)];
    } while ($ada($k));
    return $k;
}

function syncBookings(PDO $db, ?array $me, array $add, array $upd, array $del): array
{
    $map = [];
    foreach ($del as $kode) {                                   // hanya admin
        if (isAdmin($me) && is_string($kode)) q($db, 'DELETE FROM booking WHERE kode=?', [$kode]);
    }
    foreach ($add as $it) {
        needUser($me);
        $lap = q($db, 'SELECT l.id,l.harga,l.venue_id,v.jam_buka,v.jam_tutup,v.coming_soon FROM lapangan l JOIN venue v ON v.id=l.venue_id WHERE l.kode=?',
            [(string)($it['lapId'] ?? '')])->fetch();
        if (!$lap || (int)$lap['venue_id'] !== (int)($it['venueId'] ?? 0)) throw new ApiErr('Lapangan tidak ditemukan.');
        $tanggal = (string)($it['tanggal'] ?? '');
        if (!preg_match('/^\d{4}-\d{2}-\d{2}$/', $tanggal) || !strtotime($tanggal)) throw new ApiErr('Tanggal tidak valid.');
        $jam = array_values(array_unique(array_map('intval', (array)($it['jam'] ?? []))));
        sort($jam);
        if (!$jam) throw new ApiErr('Pilih minimal satu jam.');
        $kodeAwal = (string)($it['kode'] ?? '');

        if (isAdmin($me)) {                                     // admin: data contoh dari dashboard (boleh tanggal lampau)
            $email = strtolower(trim((string)($it['email'] ?? '')));
            if (!filter_var($email, FILTER_VALIDATE_EMAIL)) throw new ApiErr('Email contoh tidak valid.');
            $u = q($db, 'SELECT id FROM pengguna WHERE lower(email)=?', [$email])->fetch();
            if (!$u) {
                $u = q($db, "INSERT INTO pengguna (nama,email,hp,password_hash,role) VALUES (?,?,?,?, 'user') RETURNING id",
                    [mb_substr((string)($it['nama'] ?? 'Pengguna Contoh'), 0, 100), $email, mb_substr((string)($it['hp'] ?? ''), 0, 20), '!' . bin2hex(random_bytes(16))])->fetch();
            }
            $status = in_array($it['status'] ?? '', ['Pending', 'Selesai', 'Dibatalkan'], true) ? $it['status'] : 'Pending';
            $bayar = in_array($it['bayar'] ?? '', ['Menunggu verifikasi', 'Lunas'], true) ? $it['bayar'] : 'Menunggu verifikasi';
            $dibuat = utc($it['dibuat'] ?? null) ?? gmdate('Y-m-d H:i:s');
            sp($db, 'sp_add');
            try {
                $kode = kodeBooking($db, $kodeAwal);
                $b = q($db, 'INSERT INTO booking (kode,pengguna_id,lapangan_id,tanggal,total,metode,status,bayar,hadir,dibuat) VALUES (?,?,?,?,?,?,?,?,?,?) RETURNING id',
                    [$kode, $u['id'], $lap['id'], $tanggal, max(0, (int)($it['total'] ?? 0)), mb_substr((string)($it['metode'] ?? ''), 0, 30), $status, $bayar,
                     sqlbool(!empty($it['hadir'])), $dibuat])->fetch();
                foreach ($jam as $h) q($db, 'INSERT INTO booking_jam (booking_id,lapangan_id,tanggal,jam,aktif) VALUES (?,?,?,?,?)',
                    [$b['id'], $lap['id'], $tanggal, $h, sqlbool($status !== 'Dibatalkan')]);
                if ($kode !== $kodeAwal) $map[$kodeAwal] = $kode;
            } catch (PDOException $e) {
                if ($e->getCode() !== '23505') throw $e;
                spBack($db, 'sp_add');                          // slot bentrok: lewati contoh ini
            }
            continue;
        }

        // ----- user biasa -----
        if ($me['role'] !== 'user') throw new ApiErr('Akun ini tidak dapat memesan.');
        if (pgb($lap['coming_soon'])) throw new ApiErr('Venue ini belum dibuka.');
        $hariIni = date('Y-m-d');
        if ($tanggal < $hariIni || $tanggal > date('Y-m-d', strtotime('+365 day'))) throw new ApiErr('Tanggal di luar rentang pemesanan.');
        for ($i = 0; $i < count($jam); $i++) {
            if ($jam[$i] < (int)$lap['jam_buka'] || $jam[$i] >= (int)$lap['jam_tutup']) throw new ApiErr('Jam di luar jam operasional venue.');
            if ($i > 0 && $jam[$i] !== $jam[$i - 1] + 1) throw new ApiErr('Jam yang dipilih harus berurutan.');
        }
        if ($tanggal === $hariIni && $jam[0] <= (int)date('G')) throw new ApiErr('Jam yang dipilih sudah lewat.');
        $w = (int)date('w', strtotime($tanggal));
        $harga = in_array($w, [0, 6], true) ? (int)(ceil($lap['harga'] * 1.25 / 5000) * 5000) : (int)$lap['harga'];
        $metode = in_array($it['metode'] ?? '', ['Transfer Bank', 'QRIS', 'E-Wallet'], true) ? $it['metode'] : 'Transfer Bank';
        $kode = kodeBooking($db, $kodeAwal);
        sp($db, 'sp_add');
        try {
            $b = q($db, 'INSERT INTO booking (kode,pengguna_id,lapangan_id,tanggal,total,metode) VALUES (?,?,?,?,?,?) RETURNING id',
                [$kode, $me['id'], $lap['id'], $tanggal, $harga * count($jam), $metode])->fetch();
            foreach ($jam as $h) q($db, 'INSERT INTO booking_jam (booking_id,lapangan_id,tanggal,jam) VALUES (?,?,?,?)', [$b['id'], $lap['id'], $tanggal, $h]);
        } catch (PDOException $e) {
            if ($e->getCode() !== '23505') throw $e;
            throw new ApiErr('Maaf, ada slot yang baru saja dipesan orang lain. Silakan pilih ulang.');
        }
        if ($kode !== $kodeAwal) $map[$kodeAwal] = $kode;
    }
    foreach ($upd as $it) {
        $r = q($db, 'SELECT id,pengguna_id,status,bayar,hadir,hidden_user FROM booking WHERE kode=?', [(string)($it['kode'] ?? '')])->fetch();
        if (!$r) continue;
        $status = $r['status']; $bayar = $r['bayar']; $hadir = pgb($r['hadir']); $hid = pgb($r['hidden_user']);
        if (isAdmin($me)) {
            if (in_array($it['status'] ?? '', ['Pending', 'Selesai', 'Dibatalkan'], true)) $status = $it['status'];
            if (in_array($it['bayar'] ?? '', ['Menunggu verifikasi', 'Lunas'], true)) $bayar = $it['bayar'];
            if (isset($it['hadir'])) $hadir = (bool)$it['hadir'];
            if (isset($it['hiddenUser'])) $hid = (bool)$it['hiddenUser'];
        } elseif ($me && (int)$r['pengguna_id'] === (int)$me['id']) {
            if (isset($it['hiddenUser'])) $hid = (bool)$it['hiddenUser'];
            if (($it['status'] ?? '') === 'Dibatalkan' && $r['status'] === 'Pending') $status = 'Dibatalkan';
        } else {
            continue;                                            // bukan miliknya: abaikan
        }
        q($db, 'UPDATE booking SET status=?,bayar=?,hadir=?,hidden_user=? WHERE id=?', [$status, $bayar, sqlbool($hadir), sqlbool($hid), $r['id']]);
    }
    return ['map' => $map];
}

function syncUlasan(PDO $db, ?array $me, array $add, array $upd, array $del): array
{
    foreach ($del as $id) {
        $n = numId($id, 'u');
        if ($n === null) continue;
        if (isAdmin($me)) q($db, 'DELETE FROM ulasan WHERE id=?', [$n]);
        elseif ($me) q($db, 'DELETE FROM ulasan WHERE id=? AND pengguna_id=?', [$n, $me['id']]);
    }
    foreach ($add as $it) {
        needUser($me);
        $b = q($db, 'SELECT b.id,b.pengguna_id,b.status,l.venue_id FROM booking b JOIN lapangan l ON l.id=b.lapangan_id WHERE b.kode=?', [(string)($it['kode'] ?? '')])->fetch();
        if (!$b || $b['status'] !== 'Selesai') throw new ApiErr('Ulasan hanya untuk booking yang sudah selesai.');
        if (!isAdmin($me) && (int)$b['pengguna_id'] !== (int)$me['id']) throw new ApiErr('Booking ini bukan milikmu.');
        $bintang = (int)($it['bintang'] ?? 0);
        if ($bintang < 1 || $bintang > 5) throw new ApiErr('Pilih 1 sampai 5 bintang.');
        $teks = mb_substr(trim((string)($it['teks'] ?? '')), 0, 500);
        $waktu = isAdmin($me) ? (utc($it['waktu'] ?? null) ?? gmdate('Y-m-d H:i:s')) : gmdate('Y-m-d H:i:s');
        q($db, 'INSERT INTO ulasan (booking_id,pengguna_id,venue_id,bintang,teks,waktu) VALUES (?,?,?,?,?,?)
                ON CONFLICT (booking_id) DO UPDATE SET bintang=EXCLUDED.bintang,teks=EXCLUDED.teks,waktu=EXCLUDED.waktu',
            [$b['id'], $b['pengguna_id'], $b['venue_id'], $bintang, $teks, $waktu]);
    }
    foreach ($upd as $it) {
        $n = numId($it['id'] ?? null, 'u');
        $bintang = (int)($it['bintang'] ?? 0);
        if ($n === null || $bintang < 1 || $bintang > 5) continue;
        $teks = mb_substr(trim((string)($it['teks'] ?? '')), 0, 500);
        if (isAdmin($me)) q($db, 'UPDATE ulasan SET bintang=?,teks=? WHERE id=?', [$bintang, $teks, $n]);
        elseif ($me) q($db, 'UPDATE ulasan SET bintang=?,teks=? WHERE id=? AND pengguna_id=?', [$bintang, $teks, $n, $me['id']]);
    }
    return [];
}

function syncJoins(PDO $db, ?array $me, array $add, array $upd, array $del): array
{
    foreach ($del as $id) {
        if (isAdmin($me) && ($n = numId($id, 'j')) !== null) q($db, 'DELETE FROM sparring_join WHERE id=?', [$n]);
    }
    foreach ($add as $it) {
        needUser($me);
        if ($me['role'] !== 'user') throw new ApiErr('Akun admin tidak dapat menantang.');
        $s = numId($it['sparId'] ?? null, 's');
        if ($s === null || !q($db, 'SELECT 1 FROM sparring WHERE id=?', [$s])->fetch()) throw new ApiErr('Postingan sparring tidak ditemukan.');
        q($db, 'INSERT INTO sparring_join (sparring_id,pengguna_id) VALUES (?,?) ON CONFLICT (sparring_id,pengguna_id) DO NOTHING', [$s, $me['id']]);
    }
    foreach ($upd as $it) {
        $n = numId($it['id'] ?? null, 'j');
        if ($n === null || !$me || !isset($it['hiddenUser'])) continue;
        q($db, 'UPDATE sparring_join SET hidden_user=? WHERE id=?' . (isAdmin($me) ? '' : ' AND pengguna_id=?'),
            isAdmin($me) ? [sqlbool((bool)$it['hiddenUser']), $n] : [sqlbool((bool)$it['hiddenUser']), $n, $me['id']]);
    }
    return [];
}

function syncSparring(PDO $db, ?array $me, array $add, array $upd, array $del): array
{
    foreach ($del as $id) {                                      // hanya postingan buatan user (data contoh tidak ikut terhapus)
        if (isAdmin($me) && ($n = numId($id, 's')) !== null) q($db, 'DELETE FROM sparring WHERE id=? AND pembuat_id IS NOT NULL', [$n]);
    }
    foreach ($add as $it) {
        needUser($me);
        if ($me['role'] !== 'user') throw new ApiErr('Akun admin tidak dapat membuat postingan.');
        $tim = trim((string)($it['tim'] ?? '')); $pic = trim((string)($it['pic'] ?? '')); $kontak = preg_replace('/[\s-]/', '', (string)($it['kontak'] ?? ''));
        $tanggal = (string)($it['tanggal'] ?? ''); $jamMulai = (string)($it['jam_mulai'] ?? ''); $durasi = (int)($it['durasi'] ?? 0);
        if (mb_strlen($tim) < 3 || mb_strlen($pic) < 2) throw new ApiErr('Nama tim dan PIC wajib diisi.');
        if (!hpOk($kontak)) throw new ApiErr('Kontak PIC tidak valid.');
        if (!preg_match('/^\d{4}-\d{2}-\d{2}$/', $tanggal) || $tanggal < date('Y-m-d')) throw new ApiErr('Tanggal sparring tidak valid.');
        if (!preg_match('/^([01]\d|2[0-3]):[0-5]\d$/', $jamMulai) || $durasi < 1 || $durasi > 6) throw new ApiErr('Jam atau durasi tidak valid.');
        if (!in_array($it['level'] ?? '', ['Pemula', 'Menengah', 'Lanjutan'], true)) throw new ApiErr('Level tidak valid.');
        if (!in_array($it['biaya'] ?? '', ['Patungan', 'Gratis', 'Ditanggung Pembuat Listing'], true)) throw new ApiErr('Skema biaya tidak valid.');
        $o = q($db, 'SELECT id FROM olahraga WHERE nama=?', [(string)($it['olahraga'] ?? '')])->fetch();
        if (!$o) throw new ApiErr('Cabang olahraga tidak valid.');
        $vid = (int)($it['venue_id'] ?? 0);
        if (!q($db, 'SELECT 1 FROM venue WHERE id=?', [$vid])->fetch()) throw new ApiErr('Venue tidak ditemukan.');
        q($db, 'INSERT INTO sparring (tim,pic,kontak,venue_id,olahraga_id,tanggal,jam_mulai,durasi,level,biaya,catatan,pembuat_id) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)',
            [mb_substr($tim, 0, 100), mb_substr($pic, 0, 60), $kontak, $vid, $o['id'], $tanggal, $jamMulai, $durasi, $it['level'], $it['biaya'],
             mb_substr(trim((string)($it['catatan'] ?? '')), 0, 300), $me['id']]);
    }
    foreach ($upd as $it) {
        $n = numId($it['id'] ?? null, 's');
        if ($n === null || !$me || !isset($it['hiddenUser'])) continue;
        q($db, 'UPDATE sparring SET hidden_user=? WHERE id=? AND pembuat_id=?', [sqlbool((bool)$it['hiddenUser']), $n, $me['id']]);
    }
    return [];
}

function syncChat(PDO $db, ?array $me, array $add, array $upd, array $del): array
{
    foreach ($del as $id) {
        if (isAdmin($me) && ($n = numId($id, 'c')) !== null) q($db, 'DELETE FROM chat_sparring WHERE id=?', [$n]);
    }
    foreach ($add as $it) {
        needUser($me);
        if ($me['role'] !== 'user') throw new ApiErr('Akun admin tidak dapat mengirim chat.');
        $sid = numId($it['sparId'] ?? null, 's');
        $s = $sid !== null ? q($db, 'SELECT id,pembuat_id FROM sparring WHERE id=?', [$sid])->fetch() : false;
        if (!$s) throw new ApiErr('Postingan sparring tidak ditemukan.');
        $pen = q($db, 'SELECT id FROM pengguna WHERE lower(email)=?', [strtolower((string)($it['pen'] ?? ''))])->fetch();
        if (!$pen) throw new ApiErr('Penantang tidak ditemukan.');
        $pembuat = $s['pembuat_id'] !== null && (int)$s['pembuat_id'] === (int)$me['id'];
        if ((int)$pen['id'] !== (int)$me['id'] && !$pembuat) throw new ApiErr('Kamu tidak terlibat dalam percakapan ini.');
        $teks = mb_substr(trim((string)($it['teks'] ?? '')), 0, 300);
        if ($teks === '') continue;
        if (($it['dari'] ?? '') === 'pic') {                     // balasan otomatis PIC, hanya untuk postingan contoh
            if ($s['pembuat_id'] !== null || (int)$pen['id'] !== (int)$me['id']) throw new ApiErr('Balasan PIC tidak diizinkan.');
            $kirim = null;
        } else {
            $kirim = $me['id'];
        }
        q($db, 'INSERT INTO chat_sparring (sparring_id,penantang_id,pengirim_id,teks) VALUES (?,?,?,?)', [$s['id'], $pen['id'], $kirim, $teks]);
    }
    return [];
}

function syncPesan(PDO $db, ?array $me, array $add, array $upd, array $del): array
{
    foreach ($del as $id) {
        if (isAdmin($me) && ($n = numId($id, 'p')) !== null) q($db, 'DELETE FROM pesan_kontak WHERE id=?', [$n]);
    }
    foreach ($upd as $it) {                                      // hanya admin: menulis / mengubah balasan
        if (!isAdmin($me) || ($n = numId($it['id'] ?? null, 'p')) === null) continue;
        $balasan = trim((string)($it['balasan'] ?? ''));
        if ($balasan === '') q($db, 'UPDATE pesan_kontak SET balasan=NULL, balasan_waktu=NULL WHERE id=?', [$n]);
        else q($db, "UPDATE pesan_kontak SET balasan=?, balasan_waktu=(now() AT TIME ZONE 'UTC') WHERE id=?", [mb_substr($balasan, 0, 2000), $n]);
    }
    foreach ($add as $it) {                                      // formulir Kontak Kami boleh dikirim tanpa login
        $nama = trim((string)($it['nama'] ?? '')); $email = trim((string)($it['email'] ?? '')); $subjek = trim((string)($it['subjek'] ?? ''));
        $pesan = trim((string)($it['pesan'] ?? '')); $hp = preg_replace('/[\s-]/', '', (string)($it['hp'] ?? ''));
        if (mb_strlen($nama) < 3 || !filter_var($email, FILTER_VALIDATE_EMAIL) || !hpOk($hp) || mb_strlen($subjek) < 3 || mb_strlen($pesan) < 10)
            throw new ApiErr('Data formulir belum lengkap.');
        q($db, 'INSERT INTO pesan_kontak (nama,email,hp,domisili,subjek,pesan) VALUES (?,?,?,?,?,?)',
            [mb_substr($nama, 0, 100), mb_substr($email, 0, 120), $hp, mb_substr(trim((string)($it['domisili'] ?? '')), 0, 100), mb_substr($subjek, 0, 150), mb_substr($pesan, 0, 2000)]);
    }
    return [];
}

/* =====================================================================
   ROUTER
   ===================================================================== */
try {
    $aksi = $_GET['a'] ?? 'boot';
    if ($aksi === 'boot') out(boot($db));

    if ($_SERVER['REQUEST_METHOD'] !== 'POST') fail('Metode tidak diizinkan.');
    if (stripos($_SERVER['CONTENT_TYPE'] ?? '', 'application/json') === false) fail('Permintaan tidak valid.');
    $in = json_decode((string)file_get_contents('php://input'), true);
    if (!is_array($in)) fail('Permintaan tidak valid.');
    $me = sessionUser($db);

    switch ($aksi) {
        case 'login': {
            $ident = strtolower(trim((string)($in['id'] ?? ''))); $pw = (string)($in['password'] ?? '');
            if ($ident === '') fail('Isi email atau username.', 'id');
            if ($pw === '') fail('Isi kata sandi.', 'sandi');
            $u = q($db, 'SELECT * FROM pengguna WHERE lower(email)=? OR lower(username)=?', [$ident, $ident])->fetch();
            if (!$u) fail('Akun belum terdaftar. Silakan daftar dulu.', 'id');
            if (!cekSandi($u, $pw)) fail('Kata sandi salah.', 'sandi');
            if (strlen((string)$u['password_hash']) === 64)      // naikkan hash lama (SHA-256) ke bcrypt
                q($db, 'UPDATE pengguna SET password_hash=? WHERE id=?', [password_hash($pw, PASSWORD_DEFAULT), $u['id']]);
            startSession($u);
            out(['ok' => true, 'user' => userOut($u)]);
        }
        case 'daftar': {
            $nama = trim((string)($in['nama'] ?? '')); $email = strtolower(trim((string)($in['email'] ?? '')));
            $hp = preg_replace('/[\s-]/', '', (string)($in['hp'] ?? '')); $pw = (string)($in['password'] ?? '');
            if (mb_strlen($nama) < 3) fail('Nama minimal 3 karakter.', 'nama');
            if (!filter_var($email, FILTER_VALIDATE_EMAIL)) fail('Format email tidak valid.', 'email');
            if (!hpOk($hp)) fail('Nomor HP tidak valid (contoh: 081234567890).', 'hp');
            if (strlen($pw) < 6) fail('Kata sandi minimal 6 karakter.', 'sandi');
            if (q($db, 'SELECT 1 FROM pengguna WHERE lower(email)=?', [$email])->fetch()) fail('Email sudah terdaftar. Silakan masuk.', 'email');
            $u = q($db, "INSERT INTO pengguna (nama,email,hp,password_hash,role) VALUES (?,?,?,?, 'user') RETURNING id,nama,email,hp,role",
                [mb_substr($nama, 0, 100), $email, $hp, password_hash($pw, PASSWORD_DEFAULT)])->fetch();
            startSession($u);
            out(['ok' => true, 'user' => userOut($u)]);
        }
        case 'logout': {
            unset($_SESSION['user']);
            session_regenerate_id(true);
            out(['ok' => true]);
        }
        case 'profil': {
            needUser($me);
            $nama = trim((string)($in['nama'] ?? '')); $hp = preg_replace('/[\s-]/', '', (string)($in['hp'] ?? ''));
            if (mb_strlen($nama) < 3) fail('Nama minimal 3 karakter.', 'nama');
            if (!hpOk($hp)) fail('Nomor HP tidak valid (contoh: 081234567890).', 'hp');
            q($db, 'UPDATE pengguna SET nama=?,hp=? WHERE id=?', [mb_substr($nama, 0, 100), $hp, $me['id']]);
            out(['ok' => true, 'user' => userOut(sessionUser($db))]);
        }
        case 'sandi': {
            needUser($me);
            $u = q($db, 'SELECT * FROM pengguna WHERE id=?', [$me['id']])->fetch();
            if (!cekSandi($u, (string)($in['lama'] ?? ''))) fail('Kata sandi lama salah.', 'lama');
            if (strlen((string)($in['baru'] ?? '')) < 6) fail('Kata sandi baru minimal 6 karakter.', 'baru');
            q($db, 'UPDATE pengguna SET password_hash=? WHERE id=?', [password_hash((string)$in['baru'], PASSWORD_DEFAULT), $me['id']]);
            out(['ok' => true]);
        }
        case 'sync': {
            $key = (string)($in['key'] ?? '');
            $add = (array)($in['add'] ?? []); $upd = (array)($in['upd'] ?? []); $del = (array)($in['del'] ?? []);
            $fn = ['bookings' => 'syncBookings', 'ulasan' => 'syncUlasan', 'joins' => 'syncJoins', 'sparring' => 'syncSparring',
                   'chat' => 'syncChat', 'pesan' => 'syncPesan'][$key] ?? null;
            if (!$fn) fail('Jenis data tidak dikenal.');
            $db->beginTransaction();
            try {
                $extra = $fn($db, $me, $add, $upd, $del);
                $db->commit();
            } catch (Throwable $e) {
                if ($db->inTransaction()) $db->rollBack();
                throw $e;
            }
            out(['ok' => true, 'data' => buildKey($db, $me, $key)] + $extra);
        }
        default:
            fail('Aksi tidak dikenal.');
    }
} catch (ApiErr $e) {
    fail($e->getMessage(), $e->field);
} catch (Throwable $e) {
    fail('Kesalahan server: ' . $e->getMessage());
}
