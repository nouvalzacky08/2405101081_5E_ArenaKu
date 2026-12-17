-- =====================================================================
-- ArenaKu - Database PostgreSQL (pgAdmin 4)
-- Aplikasi : Booking Lapangan Olahraga Online
-- Pembuat  : Muhammad Nouval Zacky | NIM 2405101081 | Kelas 5E
-- Isi      : tabel, relasi, indeks, trigger, view, dan data awal
--            (40 venue, 96 lapangan, 16 sparring) dari data/venues.json & sparring.json
-- Dipakai oleh website ArenaKu (PHP) lewat api.php. Buat database lalu jalankan file ini di Query Tool pgAdmin.
-- Aman dijalankan ulang: semua tabel lama dihapus dulu (DROP ... CASCADE).
-- =====================================================================

DROP VIEW  IF EXISTS v_booking_admin, v_rating_venue, v_pendapatan_bulanan CASCADE;
DROP TABLE IF EXISTS chat_sparring, sparring_join, sparring, ulasan, pesan_kontak,
                     booking_jam, booking, lapangan, venue_foto, venue_fasilitas,
                     venue_olahraga, venue, fasilitas, olahraga, kota, provinsi, pengguna CASCADE;
DROP FUNCTION IF EXISTS sinkron_booking_aktif() CASCADE;

-- ---------------------------------------------------------------------
-- 1. TABEL
-- ---------------------------------------------------------------------
CREATE TABLE pengguna (
    id            SERIAL PRIMARY KEY,
    username      VARCHAR(50)  UNIQUE,                    -- dipakai admin (admin_arenaku)
    nama          VARCHAR(100) NOT NULL,
    email         VARCHAR(120) NOT NULL UNIQUE,
    hp            VARCHAR(20),
    password_hash VARCHAR(255) NOT NULL,                  -- bcrypt (password_hash PHP); akun contoh memakai SHA-256 lalu otomatis dinaikkan saat login
    role          VARCHAR(10)  NOT NULL DEFAULT 'user' CHECK (role IN ('user','admin')),
    dibuat        TIMESTAMP    NOT NULL DEFAULT (now() AT TIME ZONE 'UTC')
);

CREATE TABLE provinsi (
    id   SERIAL PRIMARY KEY,
    nama VARCHAR(60) NOT NULL UNIQUE
);

CREATE TABLE kota (
    id          SERIAL PRIMARY KEY,
    provinsi_id INT NOT NULL REFERENCES provinsi(id) ON DELETE CASCADE,
    nama        VARCHAR(80) NOT NULL,
    UNIQUE (provinsi_id, nama)
);

CREATE TABLE olahraga (
    id   SERIAL PRIMARY KEY,
    nama VARCHAR(40) NOT NULL UNIQUE
);

CREATE TABLE fasilitas (
    id   SERIAL PRIMARY KEY,
    nama VARCHAR(40) NOT NULL UNIQUE
);

CREATE TABLE venue (
    id            INT PRIMARY KEY,                        -- sama dengan "id" di venues.json
    nama          VARCHAR(120) NOT NULL,
    kota_id       INT NOT NULL REFERENCES kota(id),
    alamat        TEXT NOT NULL,
    deskripsi     TEXT,
    harga_mulai   INT  NOT NULL CHECK (harga_mulai >= 0),
    rating_awal   NUMERIC(3,2) NOT NULL DEFAULT 0 CHECK (rating_awal BETWEEN 0 AND 5),
    jumlah_ulasan_awal INT NOT NULL DEFAULT 0,
    badge         VARCHAR(20) NOT NULL DEFAULT '',        -- '', 'PROMO', 'COMING SOON'
    coming_soon   BOOLEAN NOT NULL DEFAULT FALSE,
    jam_buka      SMALLINT NOT NULL CHECK (jam_buka  BETWEEN 0 AND 23),
    jam_tutup     SMALLINT NOT NULL CHECK (jam_tutup BETWEEN 1 AND 24),
    CHECK (jam_tutup > jam_buka)
);

CREATE TABLE venue_olahraga (
    venue_id    INT NOT NULL REFERENCES venue(id)    ON DELETE CASCADE,
    olahraga_id INT NOT NULL REFERENCES olahraga(id) ON DELETE CASCADE,
    urutan      SMALLINT NOT NULL DEFAULT 0,
    PRIMARY KEY (venue_id, olahraga_id)
);

CREATE TABLE venue_fasilitas (
    venue_id     INT NOT NULL REFERENCES venue(id)     ON DELETE CASCADE,
    fasilitas_id INT NOT NULL REFERENCES fasilitas(id) ON DELETE CASCADE,
    urutan       SMALLINT NOT NULL DEFAULT 0,
    PRIMARY KEY (venue_id, fasilitas_id)
);

CREATE TABLE venue_foto (
    id       SERIAL PRIMARY KEY,
    venue_id INT NOT NULL REFERENCES venue(id) ON DELETE CASCADE,
    urutan   SMALLINT NOT NULL,
    path     VARCHAR(255) NOT NULL,
    UNIQUE (venue_id, urutan)
);

CREATE TABLE lapangan (
    id          SERIAL PRIMARY KEY,
    kode        VARCHAR(20) NOT NULL UNIQUE,              -- mis. l1-1 (id di venues.json)
    venue_id    INT NOT NULL REFERENCES venue(id)    ON DELETE CASCADE,
    olahraga_id INT NOT NULL REFERENCES olahraga(id),
    nama        VARCHAR(80) NOT NULL,
    harga       INT NOT NULL CHECK (harga >= 0)           -- harga per jam hari biasa (akhir pekan +25%)
);

CREATE TABLE booking (
    id          SERIAL PRIMARY KEY,
    kode        VARCHAR(12) NOT NULL UNIQUE CHECK (kode ~ '^ARK-[A-Z0-9]{6}$'),
    pengguna_id INT NOT NULL REFERENCES pengguna(id),
    lapangan_id INT NOT NULL REFERENCES lapangan(id),
    tanggal     DATE NOT NULL,
    total       INT  NOT NULL CHECK (total >= 0),
    metode      VARCHAR(30),
    status      VARCHAR(12) NOT NULL DEFAULT 'Pending'
                CHECK (status IN ('Pending','Selesai','Dibatalkan')),
    bayar       VARCHAR(25) NOT NULL DEFAULT 'Menunggu verifikasi'
                CHECK (bayar IN ('Menunggu verifikasi','Lunas')),
    hadir       BOOLEAN NOT NULL DEFAULT FALSE,
    hidden_user BOOLEAN NOT NULL DEFAULT FALSE,           -- riwayat disembunyikan user
    dibuat      TIMESTAMP NOT NULL DEFAULT (now() AT TIME ZONE 'UTC')
);

-- Satu baris per jam yang dipesan. Index unik parsial mencegah double booking.
CREATE TABLE booking_jam (
    id          SERIAL PRIMARY KEY,
    booking_id  INT      NOT NULL REFERENCES booking(id) ON DELETE CASCADE,
    lapangan_id INT      NOT NULL REFERENCES lapangan(id),
    tanggal     DATE     NOT NULL,
    jam         SMALLINT NOT NULL CHECK (jam BETWEEN 0 AND 23),
    aktif       BOOLEAN  NOT NULL DEFAULT TRUE,           -- FALSE jika booking dibatalkan
    UNIQUE (booking_id, jam)
);
CREATE UNIQUE INDEX uq_slot_aktif ON booking_jam (lapangan_id, tanggal, jam) WHERE aktif;

CREATE TABLE ulasan (
    id          SERIAL PRIMARY KEY,
    booking_id  INT NOT NULL UNIQUE REFERENCES booking(id) ON DELETE CASCADE,  -- 1 ulasan per booking
    pengguna_id INT NOT NULL REFERENCES pengguna(id) ON DELETE CASCADE,
    venue_id    INT NOT NULL REFERENCES venue(id)    ON DELETE CASCADE,
    bintang     SMALLINT NOT NULL CHECK (bintang BETWEEN 1 AND 5),
    teks        TEXT NOT NULL DEFAULT '',
    waktu       TIMESTAMP NOT NULL DEFAULT (now() AT TIME ZONE 'UTC')
);

CREATE TABLE sparring (
    id          SERIAL PRIMARY KEY,
    tim         VARCHAR(100) NOT NULL,
    pic         VARCHAR(60)  NOT NULL,
    kontak      VARCHAR(30),
    venue_id    INT REFERENCES venue(id) ON DELETE SET NULL,
    olahraga_id INT NOT NULL REFERENCES olahraga(id),
    tanggal     DATE NOT NULL,
    jam_mulai   TIME NOT NULL,
    durasi      SMALLINT NOT NULL CHECK (durasi BETWEEN 1 AND 6),   -- jam
    level       VARCHAR(10) NOT NULL CHECK (level IN ('Pemula','Menengah','Lanjutan')),
    biaya       VARCHAR(40) NOT NULL CHECK (biaya IN ('Patungan','Gratis','Ditanggung Pembuat Listing')),
    catatan     TEXT,
    pembuat_id  INT REFERENCES pengguna(id) ON DELETE SET NULL,     -- NULL = data contoh
    hari_offset SMALLINT,                                           -- data contoh: tanggal = hari ini + N (selalu jadwal ke depan)
    hidden_user BOOLEAN NOT NULL DEFAULT FALSE,                     -- riwayat disembunyikan pembuat
    dibuat      TIMESTAMP NOT NULL DEFAULT (now() AT TIME ZONE 'UTC')
);

CREATE TABLE sparring_join (
    id          SERIAL PRIMARY KEY,
    sparring_id INT NOT NULL REFERENCES sparring(id) ON DELETE CASCADE,
    pengguna_id INT NOT NULL REFERENCES pengguna(id) ON DELETE CASCADE,
    hidden_user BOOLEAN NOT NULL DEFAULT FALSE,
    dibuat      TIMESTAMP NOT NULL DEFAULT (now() AT TIME ZONE 'UTC'),
    UNIQUE (sparring_id, pengguna_id)
);

CREATE TABLE chat_sparring (
    id          SERIAL PRIMARY KEY,
    sparring_id INT NOT NULL REFERENCES sparring(id) ON DELETE CASCADE,
    penantang_id INT NOT NULL REFERENCES pengguna(id) ON DELETE CASCADE,  -- utas chat per penantang
    pengirim_id INT REFERENCES pengguna(id) ON DELETE SET NULL,           -- NULL = PIC contoh (balasan otomatis)
    teks        TEXT NOT NULL,
    waktu       TIMESTAMP NOT NULL DEFAULT (now() AT TIME ZONE 'UTC')
);

CREATE TABLE pesan_kontak (
    id       SERIAL PRIMARY KEY,
    nama     VARCHAR(100) NOT NULL,
    email    VARCHAR(120) NOT NULL,
    hp       VARCHAR(20),
    domisili VARCHAR(100),
    subjek   VARCHAR(150) NOT NULL,
    pesan    TEXT NOT NULL CHECK (char_length(pesan) >= 10),
    waktu    TIMESTAMP NOT NULL DEFAULT (now() AT TIME ZONE 'UTC'),
    balasan       TEXT,                                   -- jawaban admin untuk pelanggan (NULL = belum dibalas)
    balasan_waktu TIMESTAMP
);

-- ---------------------------------------------------------------------
-- 2. INDEKS
-- ---------------------------------------------------------------------
CREATE INDEX idx_venue_kota        ON venue(kota_id);
CREATE INDEX idx_lapangan_venue    ON lapangan(venue_id);
CREATE INDEX idx_booking_pengguna  ON booking(pengguna_id);
CREATE INDEX idx_booking_tanggal   ON booking(tanggal);
CREATE INDEX idx_booking_lapangan  ON booking(lapangan_id);
CREATE INDEX idx_ulasan_venue      ON ulasan(venue_id);
CREATE INDEX idx_sparring_tanggal  ON sparring(tanggal);
CREATE INDEX idx_chat_utas         ON chat_sparring(sparring_id, penantang_id, waktu);

-- ---------------------------------------------------------------------
-- 3. TRIGGER: slot jam bebas lagi saat booking dibatalkan
-- ---------------------------------------------------------------------
CREATE FUNCTION sinkron_booking_aktif() RETURNS trigger AS $$
BEGIN
    UPDATE booking_jam SET aktif = (NEW.status <> 'Dibatalkan') WHERE booking_id = NEW.id;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_booking_status
AFTER UPDATE OF status ON booking
FOR EACH ROW WHEN (OLD.status IS DISTINCT FROM NEW.status)
EXECUTE FUNCTION sinkron_booking_aktif();

-- ---------------------------------------------------------------------
-- 4. DATA MASTER (dari venues.json)
-- ---------------------------------------------------------------------
INSERT INTO provinsi (nama) VALUES
  ('Jawa Timur'),
  ('Jawa Tengah'),
  ('Jawa Barat'),
  ('DKI Jakarta'),
  ('Banten'),
  ('DI Yogyakarta');
INSERT INTO kota (provinsi_id, nama) VALUES
  (1, 'Kota Madiun'),
  (1, 'Kabupaten Madiun'),
  (1, 'Kabupaten Magetan'),
  (1, 'Kabupaten Ngawi'),
  (2, 'Kota Surakarta'),
  (2, 'Kabupaten Sukoharjo'),
  (2, 'Kabupaten Karanganyar'),
  (2, 'Kabupaten Sragen'),
  (3, 'Kota Bandung'),
  (3, 'Kota Bekasi'),
  (3, 'Kota Bogor'),
  (4, 'Kota Jakarta Selatan'),
  (4, 'Kota Jakarta Barat'),
  (5, 'Kota Tangerang'),
  (5, 'Kota Tangerang Selatan'),
  (5, 'Kota Cilegon'),
  (4, 'Kota Jakarta Pusat'),
  (4, 'Kota Jakarta Timur'),
  (3, 'Kabupaten Karawang'),
  (3, 'Kabupaten Garut'),
  (2, 'Kota Pekalongan'),
  (2, 'Kabupaten Klaten'),
  (2, 'Kota Semarang'),
  (6, 'Kota Yogyakarta'),
  (6, 'Kabupaten Sleman'),
  (6, 'Kabupaten Bantul'),
  (1, 'Kota Surabaya'),
  (1, 'Kota Malang'),
  (1, 'Kabupaten Sidoarjo'),
  (1, 'Kabupaten Ponorogo');
INSERT INTO olahraga (nama) VALUES ('Futsal'), ('Mini Soccer'), ('Basketball'), ('Badminton'), ('Tennis'), ('Padel'), ('Pickleball');
INSERT INTO fasilitas (nama) VALUES ('Parkir'), ('Toilet'), ('Musala'), ('Kantin'), ('Ruang Ganti'), ('Wi-Fi'), ('Tribun');
INSERT INTO venue (id, nama, kota_id, alamat, deskripsi, harga_mulai, rating_awal, jumlah_ulasan_awal, badge, coming_soon, jam_buka, jam_tutup) VALUES
  (1, 'Pandawa Social Sport', 1, 'Jl. Contoh Raya No. 1, Kota Madiun, Jawa Timur (alamat dummy)', 'Pandawa Social Sport menyediakan lapangan padel, mini soccer di Kota Madiun. Data venue ini adalah data dummy untuk keperluan tugas.', 250000, 4.88, 214, '', FALSE, 8, 22),
  (2, 'PLN UPT Madiun Sport Centre', 1, 'Jl. Contoh Raya No. 2, Kota Madiun, Jawa Timur (alamat dummy)', 'PLN UPT Madiun Sport Centre menyediakan lapangan tennis, badminton di Kota Madiun. Data venue ini adalah data dummy untuk keperluan tugas.', 40000, 4.88, 187, 'PROMO', FALSE, 8, 22),
  (3, 'Madiun Soccer Field', 2, 'Jl. Contoh Raya No. 3, Kabupaten Madiun, Jawa Timur (alamat dummy)', 'Madiun Soccer Field menyediakan lapangan mini soccer di Kabupaten Madiun. Data venue ini adalah data dummy untuk keperluan tugas.', 500000, 5.0, 96, '', FALSE, 8, 22),
  (4, 'Pickleball Mojorayung', 2, 'Jl. Contoh Raya No. 4, Kabupaten Madiun, Jawa Timur (alamat dummy)', 'Pickleball Mojorayung menyediakan lapangan pickleball di Kabupaten Madiun. Data venue ini adalah data dummy untuk keperluan tugas.', 35000, 4.97, 74, '', FALSE, 8, 22),
  (5, 'Magetan Futsal Arena', 3, 'Jl. Contoh Raya No. 5, Kabupaten Magetan, Jawa Timur (alamat dummy)', 'Magetan Futsal Arena menyediakan lapangan futsal di Kabupaten Magetan. Data venue ini adalah data dummy untuk keperluan tugas.', 80000, 4.72, 58, '', FALSE, 8, 22),
  (7, 'Champion Futsal Arena', 4, 'Jl. Contoh Raya No. 7, Kabupaten Ngawi, Jawa Timur (alamat dummy)', 'Champion Futsal Arena menyediakan lapangan futsal di Kabupaten Ngawi. Data venue ini adalah data dummy untuk keperluan tugas.', 75000, 4.65, 49, '', FALSE, 8, 22),
  (9, 'Full House Padel Solo', 5, 'Jl. Contoh Raya No. 9, Kota Surakarta, Jawa Tengah (alamat dummy)', 'Full House Padel Solo menyediakan lapangan padel di Kota Surakarta. Data venue ini adalah data dummy untuk keperluan tugas.', 100000, 4.93, 162, '', FALSE, 8, 22),
  (10, 'Nawa Sport Club', 6, 'Jl. Contoh Raya No. 10, Kabupaten Sukoharjo, Jawa Tengah (alamat dummy)', 'Nawa Sport Club menyediakan lapangan tennis, padel di Kabupaten Sukoharjo. Data venue ini adalah data dummy untuk keperluan tugas.', 70000, 4.92, 131, '', FALSE, 8, 22),
  (11, 'GOR Badminton HTC', 6, 'Jl. Contoh Raya No. 11, Kabupaten Sukoharjo, Jawa Tengah (alamat dummy)', 'GOR Badminton HTC menyediakan lapangan badminton di Kabupaten Sukoharjo. Data venue ini adalah data dummy untuk keperluan tugas.', 79000, 5.0, 88, '', FALSE, 8, 22),
  (12, 'Sky Soccer Solobaru', 6, 'Jl. Contoh Raya No. 12, Kabupaten Sukoharjo, Jawa Tengah (alamat dummy)', 'Sky Soccer Solobaru menyediakan lapangan mini soccer di Kabupaten Sukoharjo. Data venue ini adalah data dummy untuk keperluan tugas.', 700000, 4.7, 120, '', FALSE, 8, 22),
  (13, 'Mamba 3x3 Basketball Court', 6, 'Jl. Contoh Raya No. 13, Kabupaten Sukoharjo, Jawa Tengah (alamat dummy)', 'Mamba 3x3 Basketball Court menyediakan lapangan basketball di Kabupaten Sukoharjo. Data venue ini adalah data dummy untuk keperluan tugas.', 75000, 5.0, 64, '', FALSE, 8, 22),
  (14, 'Padel One Karanganyar', 7, 'Jl. Contoh Raya No. 14, Kabupaten Karanganyar, Jawa Tengah (alamat dummy)', 'Padel One Karanganyar menyediakan lapangan padel di Kabupaten Karanganyar. Data venue ini adalah data dummy untuk keperluan tugas.', 110000, 4.8, 52, '', FALSE, 8, 22),
  (15, 'Padi Padel & Mini Soccer', 7, 'Jl. Contoh Raya No. 15, Kabupaten Karanganyar, Jawa Tengah (alamat dummy)', 'Padi Padel & Mini Soccer menyediakan lapangan padel, mini soccer di Kabupaten Karanganyar. Data venue ini adalah data dummy untuk keperluan tugas.', 105000, 4.75, 47, '', FALSE, 8, 22),
  (16, 'Ooma Padel Sragen', 8, 'Jl. Contoh Raya No. 16, Kabupaten Sragen, Jawa Tengah (alamat dummy)', 'Ooma Padel Sragen menyediakan lapangan padel di Kabupaten Sragen. Data venue ini adalah data dummy untuk keperluan tugas.', 100000, 0, 0, 'COMING SOON', TRUE, 8, 22),
  (17, 'Bandung Futsal Hub', 9, 'Jl. Contoh Raya No. 17, Kota Bandung, Jawa Barat (alamat dummy)', 'Bandung Futsal Hub menyediakan lapangan futsal di Kota Bandung. Data venue ini adalah data dummy untuk keperluan tugas.', 120000, 4.78, 205, '', FALSE, 8, 22),
  (18, 'Dago Mini Soccer Arena', 9, 'Jl. Contoh Raya No. 18, Kota Bandung, Jawa Barat (alamat dummy)', 'Dago Mini Soccer Arena menyediakan lapangan mini soccer di Kota Bandung. Data venue ini adalah data dummy untuk keperluan tugas.', 600000, 4.69, 98, '', FALSE, 8, 22),
  (19, 'Bekasi Futsal Arena', 10, 'Jl. Contoh Raya No. 19, Kota Bekasi, Jawa Barat (alamat dummy)', 'Bekasi Futsal Arena menyediakan lapangan futsal di Kota Bekasi. Data venue ini adalah data dummy untuk keperluan tugas.', 110000, 4.74, 143, '', FALSE, 8, 22),
  (20, 'Bogor Mini Soccer Park', 11, 'Jl. Contoh Raya No. 20, Kota Bogor, Jawa Barat (alamat dummy)', 'Bogor Mini Soccer Park menyediakan lapangan mini soccer di Kota Bogor. Data venue ini adalah data dummy untuk keperluan tugas.', 520000, 4.66, 77, '', FALSE, 8, 22),
  (21, 'Kuningan Futsal Court', 12, 'Jl. Contoh Raya No. 21, Kota Jakarta Selatan, DKI Jakarta (alamat dummy)', 'Kuningan Futsal Court menyediakan lapangan futsal di Kota Jakarta Selatan. Data venue ini adalah data dummy untuk keperluan tugas.', 200000, 4.81, 256, '', FALSE, 8, 22),
  (22, 'Jakarta Padel House', 13, 'Jl. Contoh Raya No. 22, Kota Jakarta Barat, DKI Jakarta (alamat dummy)', 'Jakarta Padel House menyediakan lapangan padel di Kota Jakarta Barat. Data venue ini adalah data dummy untuk keperluan tugas.', 280000, 4.86, 178, 'PROMO', FALSE, 8, 22),
  (23, 'Gor Futsal Garuda Tangerang', 14, 'Jl. Contoh Raya No. 23, Kota Tangerang, Banten (alamat dummy)', 'Gor Futsal Garuda Tangerang menyediakan lapangan futsal di Kota Tangerang. Data venue ini adalah data dummy untuk keperluan tugas.', 215000, 4.86, 237, '', FALSE, 8, 22),
  (24, 'Arena Badminton Jaya Selatan', 15, 'Jl. Contoh Raya No. 24, Kota Tangerang Selatan, Banten (alamat dummy)', 'Arena Badminton Jaya Selatan menyediakan lapangan badminton di Kota Tangerang Selatan. Data venue ini adalah data dummy untuk keperluan tugas.', 65000, 4.76, 158, '', FALSE, 8, 22),
  (26, 'GOR Basket Cakra Cilegon', 16, 'Jl. Contoh Raya No. 26, Kota Cilegon, Banten (alamat dummy)', 'GOR Basket Cakra Cilegon menyediakan lapangan basketball di Kota Cilegon. Data venue ini adalah data dummy untuk keperluan tugas.', 160000, 4.26, 95, 'PROMO', FALSE, 8, 22),
  (30, 'Court Tennis Cakra Pusat', 17, 'Jl. Contoh Raya No. 30, Kota Jakarta Pusat, DKI Jakarta (alamat dummy)', 'Court Tennis Cakra Pusat menyediakan lapangan tennis, mini soccer di Kota Jakarta Pusat. Data venue ini adalah data dummy untuk keperluan tugas.', 160000, 4.28, 167, '', FALSE, 8, 22),
  (32, 'Hoops Arena Mitra Timur', 18, 'Jl. Contoh Raya No. 32, Kota Jakarta Timur, DKI Jakarta (alamat dummy)', 'Hoops Arena Mitra Timur menyediakan lapangan basketball di Kota Jakarta Timur. Data venue ini adalah data dummy untuk keperluan tugas.', 165000, 4.8, 136, '', FALSE, 8, 22),
  (34, 'Hoops Arena Citra Selatan', 12, 'Jl. Contoh Raya No. 34, Kota Jakarta Selatan, DKI Jakarta (alamat dummy)', 'Hoops Arena Citra Selatan menyediakan lapangan basketball di Kota Jakarta Selatan. Data venue ini adalah data dummy untuk keperluan tugas.', 140000, 4.62, 240, 'PROMO', FALSE, 8, 22),
  (41, 'Basket Court Mitra Bandung', 9, 'Jl. Contoh Raya No. 41, Kota Bandung, Jawa Barat (alamat dummy)', 'Basket Court Mitra Bandung menyediakan lapangan basketball di Kota Bandung. Data venue ini adalah data dummy untuk keperluan tugas.', 100000, 4.81, 104, 'PROMO', FALSE, 8, 22),
  (45, 'Padel Club Prima Karawang', 19, 'Jl. Contoh Raya No. 45, Kabupaten Karawang, Jawa Barat (alamat dummy)', 'Padel Club Prima Karawang menyediakan lapangan padel di Kabupaten Karawang. Data venue ini adalah data dummy untuk keperluan tugas.', 210000, 4.69, 52, 'PROMO', FALSE, 8, 22),
  (48, 'Smash Hall Sentosa Garut', 20, 'Jl. Contoh Raya No. 48, Kabupaten Garut, Jawa Barat (alamat dummy)', 'Smash Hall Sentosa Garut menyediakan lapangan badminton di Kabupaten Garut. Data venue ini adalah data dummy untuk keperluan tugas.', 80000, 4.55, 91, '', FALSE, 8, 22),
  (53, 'Gor Futsal Mandala Pekalongan', 21, 'Jl. Contoh Raya No. 53, Kota Pekalongan, Jawa Tengah (alamat dummy)', 'Gor Futsal Mandala Pekalongan menyediakan lapangan futsal di Kota Pekalongan. Data venue ini adalah data dummy untuk keperluan tugas.', 185000, 4.68, 35, '', FALSE, 8, 22),
  (57, 'Hoops Arena Cakra Klaten', 22, 'Jl. Contoh Raya No. 57, Kabupaten Klaten, Jawa Tengah (alamat dummy)', 'Hoops Arena Cakra Klaten menyediakan lapangan basketball di Kabupaten Klaten. Data venue ini adalah data dummy untuk keperluan tugas.', 120000, 4.86, 183, '', FALSE, 8, 22),
  (60, 'Tennis Club Merdeka Semarang', 23, 'Jl. Contoh Raya No. 60, Kota Semarang, Jawa Tengah (alamat dummy)', 'Tennis Club Merdeka Semarang menyediakan lapangan tennis di Kota Semarang. Data venue ini adalah data dummy untuk keperluan tugas.', 70000, 4.95, 49, '', FALSE, 8, 22),
  (61, 'Futsal Center Nusantara Yogyakarta', 24, 'Jl. Contoh Raya No. 61, Kota Yogyakarta, DI Yogyakarta (alamat dummy)', 'Futsal Center Nusantara Yogyakarta menyediakan lapangan futsal, badminton di Kota Yogyakarta. Data venue ini adalah data dummy untuk keperluan tugas.', 90000, 4.52, 40, '', FALSE, 8, 22),
  (62, 'GOR Badminton Mitra Sleman', 25, 'Jl. Contoh Raya No. 62, Kabupaten Sleman, DI Yogyakarta (alamat dummy)', 'GOR Badminton Mitra Sleman menyediakan lapangan badminton, tennis di Kabupaten Sleman. Data venue ini adalah data dummy untuk keperluan tugas.', 70000, 4.22, 191, '', FALSE, 8, 22),
  (63, 'Tennis Club Prima Bantul', 26, 'Jl. Contoh Raya No. 63, Kabupaten Bantul, DI Yogyakarta (alamat dummy)', 'Tennis Club Prima Bantul menyediakan lapangan tennis di Kabupaten Bantul. Data venue ini adalah data dummy untuk keperluan tugas.', 75000, 4.22, 78, '', FALSE, 8, 22),
  (66, 'Padel Club Jaya Yogyakarta', 24, 'Jl. Contoh Raya No. 66, Kota Yogyakarta, DI Yogyakarta (alamat dummy)', 'Padel Club Jaya Yogyakarta menyediakan lapangan padel di Kota Yogyakarta. Data venue ini adalah data dummy untuk keperluan tugas.', 225000, 4.24, 64, '', FALSE, 8, 22),
  (69, 'Mini Soccer Park Bintang Surabaya', 27, 'Jl. Contoh Raya No. 69, Kota Surabaya, Jawa Timur (alamat dummy)', 'Mini Soccer Park Bintang Surabaya menyediakan lapangan mini soccer di Kota Surabaya. Data venue ini adalah data dummy untuk keperluan tugas.', 370000, 4.81, 221, '', FALSE, 8, 22),
  (70, 'Pickle Club Sentosa Malang', 28, 'Jl. Contoh Raya No. 70, Kota Malang, Jawa Timur (alamat dummy)', 'Pickle Club Sentosa Malang menyediakan lapangan pickleball, mini soccer di Kota Malang. Data venue ini adalah data dummy untuk keperluan tugas.', 35000, 4.3, 197, 'PROMO', FALSE, 8, 22),
  (75, 'Soccer Field Mitra Sidoarjo', 29, 'Jl. Contoh Raya No. 75, Kabupaten Sidoarjo, Jawa Timur (alamat dummy)', 'Soccer Field Mitra Sidoarjo menyediakan lapangan mini soccer di Kabupaten Sidoarjo. Data venue ini adalah data dummy untuk keperluan tugas.', 315000, 4.31, 15, '', FALSE, 8, 22),
  (78, 'Hoops Arena Jaya Ponorogo', 30, 'Jl. Contoh Raya No. 78, Kabupaten Ponorogo, Jawa Timur (alamat dummy)', 'Hoops Arena Jaya Ponorogo menyediakan lapangan basketball di Kabupaten Ponorogo. Data venue ini adalah data dummy untuk keperluan tugas.', 125000, 4.88, 38, '', FALSE, 8, 22);
INSERT INTO venue_olahraga (venue_id, olahraga_id, urutan) VALUES
  (1, 6, 1), (1, 2, 2), (2, 5, 1), (2, 4, 2), (3, 2, 1), (4, 7, 1), (5, 1, 1), (7, 1, 1), (9, 6, 1), (10, 5, 1), (10, 6, 2), (11, 4, 1), (12, 2, 1), (13, 3, 1), (14, 6, 1), (15, 6, 1), (15, 2, 2), (16, 6, 1), (17, 1, 1), (18, 2, 1), (19, 1, 1), (20, 2, 1), (21, 1, 1), (22, 6, 1), (23, 1, 1), (24, 4, 1), (26, 3, 1), (30, 5, 1), (30, 2, 2), (32, 3, 1), (34, 3, 1), (41, 3, 1), (45, 6, 1), (48, 4, 1), (53, 1, 1), (57, 3, 1), (60, 5, 1), (61, 1, 1), (61, 4, 2), (62, 4, 1), (62, 5, 2), (63, 5, 1), (66, 6, 1), (69, 2, 1), (70, 7, 1), (70, 2, 2), (75, 2, 1), (78, 3, 1);
INSERT INTO venue_fasilitas (venue_id, fasilitas_id, urutan) VALUES
  (1, 1, 1), (1, 2, 2), (1, 3, 3), (1, 4, 4), (1, 5, 5), (1, 6, 6), (2, 1, 1), (2, 2, 2), (2, 3, 3), (2, 4, 4), (3, 1, 1), (3, 2, 2), (3, 5, 3), (3, 7, 4), (4, 1, 1), (4, 2, 2), (4, 3, 3), (4, 4, 4), (5, 1, 1), (5, 2, 2), (5, 3, 3), (5, 4, 4), (7, 1, 1), (7, 2, 2), (7, 3, 3), (7, 4, 4), (9, 1, 1), (9, 2, 2), (9, 3, 3), (9, 4, 4), (9, 5, 5), (9, 6, 6), (10, 1, 1), (10, 2, 2), (10, 3, 3), (10, 4, 4), (10, 5, 5), (10, 6, 6), (11, 1, 1), (11, 2, 2), (11, 3, 3), (11, 4, 4), (12, 1, 1), (12, 2, 2), (12, 5, 3), (12, 7, 4), (13, 1, 1), (13, 2, 2), (13, 3, 3), (13, 4, 4), (14, 1, 1), (14, 2, 2), (14, 3, 3), (14, 4, 4), (14, 5, 5), (14, 6, 6), (15, 1, 1), (15, 2, 2), (15, 3, 3), (15, 4, 4), (15, 5, 5), (15, 6, 6), (16, 1, 1), (16, 2, 2), (16, 3, 3), (16, 4, 4), (16, 5, 5), (16, 6, 6), (17, 1, 1), (17, 2, 2), (17, 3, 3), (17, 4, 4), (17, 5, 5), (17, 6, 6), (18, 1, 1), (18, 2, 2), (18, 5, 3), (18, 7, 4), (19, 1, 1), (19, 2, 2), (19, 3, 3), (19, 4, 4), (20, 1, 1), (20, 2, 2), (20, 5, 3), (20, 7, 4), (21, 1, 1), (21, 2, 2), (21, 3, 3), (21, 4, 4), (21, 5, 5), (21, 6, 6), (22, 1, 1), (22, 2, 2), (22, 3, 3), (22, 4, 4), (22, 5, 5), (22, 6, 6), (23, 1, 1), (23, 2, 2), (23, 5, 3), (23, 7, 4), (24, 1, 1), (24, 2, 2), (24, 3, 3), (24, 4, 4), (26, 1, 1), (26, 2, 2), (26, 5, 3), (26, 7, 4), (30, 1, 1), (30, 2, 2), (30, 3, 3), (30, 4, 4), (32, 1, 1), (32, 2, 2), (32, 3, 3), (32, 4, 4), (32, 5, 5), (32, 6, 6), (34, 1, 1), (34, 2, 2), (34, 3, 3), (34, 4, 4), (34, 5, 5), (34, 6, 6), (41, 1, 1), (41, 2, 2), (41, 3, 3), (41, 4, 4), (45, 1, 1), (45, 2, 2), (45, 5, 3), (45, 7, 4), (48, 1, 1), (48, 2, 2), (48, 3, 3), (48, 4, 4), (48, 5, 5), (48, 6, 6), (53, 1, 1), (53, 2, 2), (53, 3, 3), (53, 4, 4), (53, 5, 5), (53, 6, 6), (57, 1, 1), (57, 2, 2), (57, 5, 3), (57, 7, 4), (60, 1, 1), (60, 2, 2), (60, 3, 3), (60, 4, 4), (61, 1, 1), (61, 2, 2), (61, 3, 3), (61, 4, 4), (61, 5, 5), (61, 6, 6), (62, 1, 1), (62, 2, 2), (62, 5, 3), (62, 7, 4), (63, 1, 1), (63, 2, 2), (63, 3, 3), (63, 4, 4), (63, 5, 5), (63, 6, 6), (66, 1, 1), (66, 2, 2), (66, 3, 3), (66, 4, 4), (69, 1, 1), (69, 2, 2), (69, 3, 3), (69, 4, 4), (69, 5, 5), (69, 6, 6), (70, 1, 1), (70, 2, 2), (70, 3, 3), (70, 4, 4), (75, 1, 1), (75, 2, 2), (75, 5, 3), (75, 7, 4), (78, 1, 1), (78, 2, 2), (78, 3, 3), (78, 4, 4);
INSERT INTO venue_foto (venue_id, urutan, path) VALUES
  (1, 1, 'assets/img/Pandawa-Social-Sport/Foto (1).jpeg'),
  (1, 2, 'assets/img/Pandawa-Social-Sport/Foto (2).jpeg'),
  (1, 3, 'assets/img/Pandawa-Social-Sport/Foto (3).jpeg'),
  (1, 4, 'assets/img/Pandawa-Social-Sport/Foto (4).jpeg'),
  (1, 5, 'assets/img/Pandawa-Social-Sport/Foto (5).jpeg'),
  (1, 6, 'assets/img/Pandawa-Social-Sport/Foto (6).jpeg'),
  (1, 7, 'assets/img/Pandawa-Social-Sport/Foto (7).jpeg'),
  (2, 1, 'assets/img/PLN-UPT-Madiun-Sport-Centre/1.jpeg'),
  (2, 2, 'assets/img/PLN-UPT-Madiun-Sport-Centre/2.jpeg'),
  (2, 3, 'assets/img/PLN-UPT-Madiun-Sport-Centre/3.jpeg'),
  (2, 4, 'assets/img/PLN-UPT-Madiun-Sport-Centre/4.jpeg'),
  (3, 1, 'assets/img/Madiun-Soccer-Field/1.jpeg'),
  (3, 2, 'assets/img/Madiun-Soccer-Field/2.jpeg'),
  (3, 3, 'assets/img/Madiun-Soccer-Field/3.jpeg'),
  (4, 1, 'assets/img/Pickleball-Mojorayung/1.jpeg'),
  (4, 2, 'assets/img/Pickleball-Mojorayung/2.jpeg'),
  (4, 3, 'assets/img/Pickleball-Mojorayung/3.jpeg'),
  (4, 4, 'assets/img/Pickleball-Mojorayung/4.jpeg'),
  (4, 5, 'assets/img/Pickleball-Mojorayung/5.jpeg'),
  (5, 1, 'assets/img/Magetan-Futsal-Arena/1.webp'),
  (7, 1, 'assets/img/Champion-Futsal-Arena/1.webp'),
  (7, 2, 'assets/img/Champion-Futsal-Arena/2.webp'),
  (7, 3, 'assets/img/Champion-Futsal-Arena/3.webp'),
  (7, 4, 'assets/img/Champion-Futsal-Arena/4.webp'),
  (7, 5, 'assets/img/Champion-Futsal-Arena/5.webp'),
  (9, 1, 'assets/img/Full House Padel Solo/1.jpeg'),
  (9, 2, 'assets/img/Full House Padel Solo/2.jpeg'),
  (9, 3, 'assets/img/Full House Padel Solo/3.jpeg'),
  (10, 1, 'assets/img/Nawa Sport Club/1.jpeg'),
  (10, 2, 'assets/img/Nawa Sport Club/3.jpeg'),
  (10, 3, 'assets/img/Nawa Sport Club/4.jpeg'),
  (10, 4, 'assets/img/Nawa Sport Club/5.jpeg'),
  (10, 5, 'assets/img/Nawa Sport Club/6.jpeg'),
  (10, 6, 'assets/img/Nawa Sport Club/7.jpeg'),
  (10, 7, 'assets/img/Nawa Sport Club/8.jpeg'),
  (10, 8, 'assets/img/Nawa Sport Club/9.jpeg'),
  (11, 1, 'assets/img/GOR Badminton HTC/0.webp'),
  (11, 2, 'assets/img/GOR Badminton HTC/1.webp'),
  (11, 3, 'assets/img/GOR Badminton HTC/2.webp'),
  (11, 4, 'assets/img/GOR Badminton HTC/3.webp'),
  (11, 5, 'assets/img/GOR Badminton HTC/4.webp'),
  (11, 6, 'assets/img/GOR Badminton HTC/5.webp'),
  (11, 7, 'assets/img/GOR Badminton HTC/6.webp');
INSERT INTO lapangan (kode, venue_id, olahraga_id, nama, harga) VALUES
  ('l1-1', 1, 6, 'Lapangan Padel 1', 250000),
  ('l1-2', 1, 6, 'Lapangan Padel 2', 250000),
  ('l1-3', 1, 2, 'Lapangan Mini Soccer 1', 450000),
  ('l1-4', 1, 2, 'Lapangan Mini Soccer 2', 450000),
  ('l2-1', 2, 5, 'Lapangan Tennis 1', 60000),
  ('l2-2', 2, 5, 'Lapangan Tennis 2', 60000),
  ('l2-3', 2, 4, 'Lapangan Badminton 1', 40000),
  ('l2-4', 2, 4, 'Lapangan Badminton 2', 40000),
  ('l3-1', 3, 2, 'Lapangan Mini Soccer 1', 500000),
  ('l3-2', 3, 2, 'Lapangan Mini Soccer 2', 500000),
  ('l4-1', 4, 7, 'Lapangan Pickleball 1', 35000),
  ('l4-2', 4, 7, 'Lapangan Pickleball 2', 35000),
  ('l5-1', 5, 1, 'Lapangan Futsal 1', 80000),
  ('l5-2', 5, 1, 'Lapangan Futsal 2', 80000),
  ('l7-1', 7, 1, 'Lapangan Futsal 1', 75000),
  ('l7-2', 7, 1, 'Lapangan Futsal 2', 75000),
  ('l9-1', 9, 6, 'Lapangan Padel 1', 100000),
  ('l9-2', 9, 6, 'Lapangan Padel 2', 100000),
  ('l10-1', 10, 5, 'Lapangan Tennis 1', 70000),
  ('l10-2', 10, 5, 'Lapangan Tennis 2', 70000),
  ('l10-3', 10, 6, 'Lapangan Padel 1', 120000),
  ('l10-4', 10, 6, 'Lapangan Padel 2', 120000),
  ('l11-1', 11, 4, 'Lapangan Badminton 1', 79000),
  ('l11-2', 11, 4, 'Lapangan Badminton 2', 79000),
  ('l12-1', 12, 2, 'Lapangan Mini Soccer 1', 700000),
  ('l12-2', 12, 2, 'Lapangan Mini Soccer 2', 700000),
  ('l13-1', 13, 3, 'Lapangan Basketball 1', 75000),
  ('l13-2', 13, 3, 'Lapangan Basketball 2', 75000),
  ('l14-1', 14, 6, 'Lapangan Padel 1', 110000),
  ('l14-2', 14, 6, 'Lapangan Padel 2', 110000),
  ('l15-1', 15, 6, 'Lapangan Padel 1', 105000),
  ('l15-2', 15, 6, 'Lapangan Padel 2', 105000),
  ('l15-3', 15, 2, 'Lapangan Mini Soccer 1', 550000),
  ('l15-4', 15, 2, 'Lapangan Mini Soccer 2', 550000),
  ('l16-1', 16, 6, 'Lapangan Padel 1', 100000),
  ('l16-2', 16, 6, 'Lapangan Padel 2', 100000),
  ('l17-1', 17, 1, 'Lapangan Futsal 1', 120000),
  ('l17-2', 17, 1, 'Lapangan Futsal 2', 120000),
  ('l18-1', 18, 2, 'Lapangan Mini Soccer 1', 600000),
  ('l18-2', 18, 2, 'Lapangan Mini Soccer 2', 600000),
  ('l19-1', 19, 1, 'Lapangan Futsal 1', 110000),
  ('l19-2', 19, 1, 'Lapangan Futsal 2', 110000),
  ('l20-1', 20, 2, 'Lapangan Mini Soccer 1', 520000),
  ('l20-2', 20, 2, 'Lapangan Mini Soccer 2', 520000),
  ('l21-1', 21, 1, 'Lapangan Futsal 1', 200000),
  ('l21-2', 21, 1, 'Lapangan Futsal 2', 200000),
  ('l22-1', 22, 6, 'Lapangan Padel 1', 280000),
  ('l22-2', 22, 6, 'Lapangan Padel 2', 280000),
  ('l23-1', 23, 1, 'Lapangan Futsal 1', 215000),
  ('l23-2', 23, 1, 'Lapangan Futsal 2', 215000),
  ('l24-1', 24, 4, 'Lapangan Badminton 1', 65000),
  ('l24-2', 24, 4, 'Lapangan Badminton 2', 65000),
  ('l26-1', 26, 3, 'Lapangan Basketball 1', 160000),
  ('l26-2', 26, 3, 'Lapangan Basketball 2', 160000),
  ('l30-1', 30, 5, 'Lapangan Tennis 1', 160000),
  ('l30-2', 30, 5, 'Lapangan Tennis 2', 160000),
  ('l30-3', 30, 2, 'Lapangan Mini Soccer 1', 955000),
  ('l30-4', 30, 2, 'Lapangan Mini Soccer 2', 955000),
  ('l32-1', 32, 3, 'Lapangan Basketball 1', 165000),
  ('l32-2', 32, 3, 'Lapangan Basketball 2', 165000),
  ('l34-1', 34, 3, 'Lapangan Basketball 1', 140000),
  ('l34-2', 34, 3, 'Lapangan Basketball 2', 140000),
  ('l41-1', 41, 3, 'Lapangan Basketball 1', 100000),
  ('l41-2', 41, 3, 'Lapangan Basketball 2', 100000),
  ('l45-1', 45, 6, 'Lapangan Padel 1', 210000),
  ('l45-2', 45, 6, 'Lapangan Padel 2', 210000),
  ('l48-1', 48, 4, 'Lapangan Badminton 1', 80000),
  ('l48-2', 48, 4, 'Lapangan Badminton 2', 80000),
  ('l53-1', 53, 1, 'Lapangan Futsal 1', 185000),
  ('l53-2', 53, 1, 'Lapangan Futsal 2', 185000),
  ('l57-1', 57, 3, 'Lapangan Basketball 1', 120000),
  ('l57-2', 57, 3, 'Lapangan Basketball 2', 120000),
  ('l60-1', 60, 5, 'Lapangan Tennis 1', 70000),
  ('l60-2', 60, 5, 'Lapangan Tennis 2', 70000),
  ('l61-1', 61, 1, 'Lapangan Futsal 1', 160000),
  ('l61-2', 61, 1, 'Lapangan Futsal 2', 160000),
  ('l61-3', 61, 4, 'Lapangan Badminton 1', 90000),
  ('l61-4', 61, 4, 'Lapangan Badminton 2', 90000),
  ('l62-1', 62, 4, 'Lapangan Badminton 1', 70000),
  ('l62-2', 62, 4, 'Lapangan Badminton 2', 70000),
  ('l62-3', 62, 5, 'Lapangan Tennis 1', 120000),
  ('l62-4', 62, 5, 'Lapangan Tennis 2', 120000),
  ('l63-1', 63, 5, 'Lapangan Tennis 1', 75000),
  ('l63-2', 63, 5, 'Lapangan Tennis 2', 75000),
  ('l66-1', 66, 6, 'Lapangan Padel 1', 225000),
  ('l66-2', 66, 6, 'Lapangan Padel 2', 225000),
  ('l69-1', 69, 2, 'Lapangan Mini Soccer 1', 370000),
  ('l69-2', 69, 2, 'Lapangan Mini Soccer 2', 370000),
  ('l70-1', 70, 7, 'Lapangan Pickleball 1', 35000),
  ('l70-2', 70, 7, 'Lapangan Pickleball 2', 35000),
  ('l70-3', 70, 2, 'Lapangan Mini Soccer 1', 470000),
  ('l70-4', 70, 2, 'Lapangan Mini Soccer 2', 470000),
  ('l75-1', 75, 2, 'Lapangan Mini Soccer 1', 315000),
  ('l75-2', 75, 2, 'Lapangan Mini Soccer 2', 315000),
  ('l78-1', 78, 3, 'Lapangan Basketball 1', 125000),
  ('l78-2', 78, 3, 'Lapangan Basketball 2', 125000);
SELECT setval(pg_get_serial_sequence('lapangan','id'), (SELECT max(id) FROM lapangan));

-- ---------------------------------------------------------------------
-- 5. DATA PENGGUNA & SPARRING (data contoh)
-- ---------------------------------------------------------------------
-- Kata sandi contoh: admin123 (admin) dan rahasia123 (user). Disimpan sebagai hash SHA-256 seperti di aplikasi.
INSERT INTO pengguna (username, nama, email, hp, password_hash, role) VALUES
  ('admin_arenaku', 'Administrator', 'admin@arenaku.id', NULL, '8c8ff06869f2d12cfa1d579f617a30e821021c76852053d8f2393bc802b0e02e', 'admin'),
  (NULL, 'Muhammad Nouval Zacky', 'nouval@example.com', '081200000001', 'c9585b41fa5cc6120338b70cd3010ba85c15f70cbfcee45f5ce7b4d1bf0ca1dc', 'user'),
  (NULL, 'Siti Rahma', 'siti@example.com', '081200000002', 'decba54e42a9740eadd269ce3001dc753cd72380cc192b3ad44c69b5a991e4f0', 'user');
INSERT INTO sparring (tim, pic, kontak, venue_id, olahraga_id, tanggal, hari_offset, jam_mulai, durasi, level, biaya, catatan) VALUES
  ('Madiun Soccer Squad', 'Bagas', '0812-0000-0001', 3, 2, CURRENT_DATE + 2, 2, '19:00', 2, 'Menengah', 'Patungan', 'Cari lawan 7 lawan 7, main santai tapi serius.'),
  ('Komunitas Badminton PLN', 'Dewi', '0812-0000-0002', 2, 4, CURRENT_DATE + 1, 1, '19:00', 2, 'Pemula', 'Patungan', 'Ganda campuran, terbuka untuk pemula.'),
  ('Padel Mania Madiun', 'Rizky', '0812-0000-0003', 1, 6, CURRENT_DATE + 3, 3, '20:00', 1, 'Pemula', 'Ditanggung Pembuat Listing', 'Sewa lapangan kami yang tanggung, cukup bawa semangat.'),
  ('Magetan United FC', 'Andra', '0812-0000-0004', 5, 1, CURRENT_DATE + 2, 2, '20:00', 1, 'Menengah', 'Patungan', 'Butuh lawan futsal malam hari.'),
  ('Ngawi Futsal Club', 'Fajar', '0812-0000-0005', 7, 1, CURRENT_DATE + 4, 4, '19:00', 2, 'Lanjutan', 'Patungan', 'Tim rutin latihan, cari lawan sepadan.'),
  ('Solo Padel Squad', 'Nadia', '0812-0000-0006', 9, 6, CURRENT_DATE + 3, 3, '18:00', 1, 'Menengah', 'Patungan', 'Kurang satu pasangan ganda.'),
  ('Hoopers Sukoharjo', 'Yoga', '0812-0000-0007', 13, 3, CURRENT_DATE + 5, 5, '16:00', 2, 'Lanjutan', 'Patungan', '3x3, bawa kaos dua warna.'),
  ('Pickleball Madiun Community', 'Sinta', '0812-0000-0008', 4, 7, CURRENT_DATE + 6, 6, '08:00', 2, 'Pemula', 'Gratis', 'Main santai akhir pekan, raket boleh pinjam.'),
  ('Bandung Futsal Gank', 'Alif', '0812-0000-0009', 17, 1, CURRENT_DATE + 2, 2, '21:00', 1, 'Lanjutan', 'Ditanggung Pembuat Listing', 'Cari lawan kuat, lapangan ditanggung kami.'),
  ('Bekasi Mini Soccer FC', 'Reza', '0812-0000-0010', 19, 1, CURRENT_DATE + 4, 4, '19:00', 2, 'Menengah', 'Patungan', 'Sparring rutin tiap pekan.'),
  ('Semarang Futsal Squad', 'Hendra', '0812-0000-0011', 53, 1, CURRENT_DATE + 3, 3, '20:00', 1, 'Menengah', 'Patungan', 'Cari lawan futsal malam.'),
  ('Jogja Padel Society', 'Mita', '0812-0000-0012', 66, 6, CURRENT_DATE + 4, 4, '17:00', 1, 'Pemula', 'Patungan', 'Ganda campuran, santai.'),
  ('Surabaya Hoops Club', 'Bayu', '0812-0000-0013', 78, 3, CURRENT_DATE + 5, 5, '19:00', 2, 'Lanjutan', 'Patungan', 'Full court 5 lawan 5.'),
  ('Tangerang Badminton Fun', 'Lina', '0812-0000-0014', 24, 4, CURRENT_DATE + 2, 2, '16:00', 2, 'Pemula', 'Gratis', 'Main santai, raket boleh pinjam.'),
  ('Jakarta Tennis Buddies', 'Rafi', '0812-0000-0015', 30, 5, CURRENT_DATE + 6, 6, '08:00', 2, 'Menengah', 'Ditanggung Pembuat Listing', 'Single, lapangan kami tanggung.'),
  ('Malang Pickle Gang', 'Tari', '0812-0000-0016', 4, 7, CURRENT_DATE + 3, 3, '09:00', 2, 'Pemula', 'Patungan', 'Cari lawan ganda pemula.');

-- Contoh transaksi: booking, jam, ulasan, tantangan sparring, chat, pesan kontak
-- lapangan 'l1-1' = Lapangan Padel 1 (Pandawa Social Sport); 'l2-3' = Badminton 1 (PLN UPT)
INSERT INTO booking (kode, pengguna_id, lapangan_id, tanggal, total, metode, status, bayar, hadir, dibuat) VALUES
 ('ARK-7K2M9P', 2, (SELECT id FROM lapangan WHERE kode='l1-1'), CURRENT_DATE - 10, 500000, 'Transfer Bank', 'Selesai',    'Lunas',               TRUE,  (now() AT TIME ZONE 'UTC') - interval '12 days'),
 ('ARK-B4XQ8T', 3, (SELECT id FROM lapangan WHERE kode='l2-3'), CURRENT_DATE - 5,   80000, 'QRIS',          'Selesai',    'Lunas',               TRUE,  (now() AT TIME ZONE 'UTC') - interval '7 days'),
 ('ARK-C9N3WD', 2, (SELECT id FROM lapangan WHERE kode='l2-3'), CURRENT_DATE + 3,   80000, 'QRIS',          'Pending',    'Menunggu verifikasi', FALSE, (now() AT TIME ZONE 'UTC') - interval '1 day'),
 ('ARK-H6Z5RF', 3, (SELECT id FROM lapangan WHERE kode='l1-1'), CURRENT_DATE + 6,  250000, 'Transfer Bank', 'Dibatalkan', 'Menunggu verifikasi', FALSE, (now() AT TIME ZONE 'UTC') - interval '2 days');

INSERT INTO booking_jam (booking_id, lapangan_id, tanggal, jam, aktif)
SELECT b.id, b.lapangan_id, b.tanggal, j.jam, (b.status <> 'Dibatalkan')
FROM booking b
JOIN (VALUES ('ARK-7K2M9P',19),('ARK-7K2M9P',20),('ARK-B4XQ8T',18),('ARK-B4XQ8T',19),
             ('ARK-C9N3WD',19),('ARK-C9N3WD',20),('ARK-H6Z5RF',20)) AS j(kode, jam) ON j.kode = b.kode;

INSERT INTO ulasan (booking_id, pengguna_id, venue_id, bintang, teks)
SELECT b.id, b.pengguna_id, l.venue_id, x.bintang, x.teks
FROM booking b JOIN lapangan l ON l.id = b.lapangan_id
JOIN (VALUES ('ARK-7K2M9P', 5, 'Lapangan bersih, pelayanan ramah.'),
             ('ARK-B4XQ8T', 4, 'Lampu terang, parkir luas.')) AS x(kode, bintang, teks) ON x.kode = b.kode;

INSERT INTO sparring_join (sparring_id, pengguna_id) VALUES (1, 2), (3, 3);

INSERT INTO chat_sparring (sparring_id, penantang_id, pengirim_id, teks, waktu) VALUES
 (1, 2, 2,    'Halo kak, kami siap tanding. Jam 7 malam oke?', (now() AT TIME ZONE 'UTC') - interval '3 hours'),
 (1, 2, NULL, 'Siap, sampai ketemu di lapangan!',              (now() AT TIME ZONE 'UTC') - interval '2 hours 55 minutes');

INSERT INTO pesan_kontak (nama, email, hp, domisili, subjek, pesan) VALUES
 ('Siti Rahma', 'siti@example.com', '081200000002', 'Kota Madiun', 'Tanya promo',
  'Apakah ada promo untuk booking lapangan badminton di akhir pekan?');

-- ---------------------------------------------------------------------
-- 6. VIEW (siap dipakai halaman admin / profil)
-- ---------------------------------------------------------------------
CREATE VIEW v_booking_admin AS
SELECT b.kode, p.nama AS pemesan, b.tanggal AS tanggal_main, v.nama AS venue, l.nama AS lapangan,
       (SELECT string_agg(bj.jam || ':00', ', ' ORDER BY bj.jam) FROM booking_jam bj WHERE bj.booking_id = b.id) AS jam,
       b.total, b.bayar, b.hadir, b.status
FROM booking b
JOIN pengguna p ON p.id = b.pengguna_id
JOIN lapangan l ON l.id = b.lapangan_id
JOIN venue    v ON v.id = l.venue_id
ORDER BY b.dibuat DESC;

-- Rating gabungan: data awal (dummy) + ulasan nyata, sama seperti ratingInfo() di app.js
CREATE VIEW v_rating_venue AS
SELECT v.id AS venue_id, v.nama,
       v.jumlah_ulasan_awal + count(u.id) AS jumlah_ulasan,
       round(((v.rating_awal * v.jumlah_ulasan_awal) + COALESCE(sum(u.bintang),0))
             / NULLIF(v.jumlah_ulasan_awal + count(u.id), 0), 2) AS rating
FROM venue v LEFT JOIN ulasan u ON u.venue_id = v.id
GROUP BY v.id;

CREATE VIEW v_pendapatan_bulanan AS
SELECT to_char(date_trunc('month', dibuat), 'YYYY-MM') AS bulan, count(*) AS jumlah_booking, sum(total) AS pendapatan
FROM booking WHERE bayar = 'Lunas' AND status <> 'Dibatalkan'
GROUP BY 1 ORDER BY 1;
