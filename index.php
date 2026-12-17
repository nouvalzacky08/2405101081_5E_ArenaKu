<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>ArenaKu - Sewa Lapangan &amp; Cari Lawan Sparring</title>
  <meta name="description" content="ArenaKu: sewa lapangan futsal, mini soccer, badminton, tennis, padel, pickleball, dan basket, serta cari lawan sparring di seluruh Pulau Jawa.">
  <script src="js/theme.js"></script>
  <link rel="stylesheet" href="css/style.css">
</head>
<body data-page="home">
  <div id="site-header"></div>

  <main>
    <!-- Hero -->
    <section class="hero" id="beranda">
      <div class="container">
        <span class="hero-tag">Booking venue &amp; cari lawan tanding</span>
        <h1>Sewa lapangan atau cari lawan sparring, langsung dari satu tempat.</h1>
        <p>Lihat jadwal kosong tanpa perlu login, pilih jam bermain, lalu booking. Belum punya tim? Cari lawan sparring yang sepadan.</p>

        <div class="hero-tabs" role="tablist">
          <button type="button" class="aktif" data-tab="sewa">Sewa Lapangan</button>
          <button type="button" data-tab="sparring">Sparring</button>
        </div>

        <form class="search-box" id="form-sewa">
          <div><label for="h-cabang">Cabang olahraga</label><select id="h-cabang"></select></div>
          <div><label for="h-prov">Provinsi</label><select id="h-prov"></select></div>
          <div><label for="h-kota">Kota / Kabupaten</label><select id="h-kota"></select></div>
          <div><label for="h-tanggal">Tanggal main</label><input type="date" id="h-tanggal"></div>
          <button type="submit" class="btn btn-primary">Cari Lapangan</button>
        </form>

        <form class="search-box tiga" id="form-sparring" hidden>
          <div><label for="hs-cabang">Cabang olahraga</label><select id="hs-cabang"></select></div>
          <div><label for="hs-level">Level skill</label>
            <select id="hs-level"><option value="">Semua level</option><option>Pemula</option><option>Menengah</option><option>Lanjutan</option></select></div>
          <div><label for="hs-biaya">Skema biaya</label>
            <select id="hs-biaya"><option value="">Semua skema</option><option>Patungan</option><option>Gratis</option><option>Ditanggung Pembuat Listing</option></select></div>
          <button type="submit" class="btn btn-primary">Cari Lawan</button>
        </form>
      </div>
    </section>

    <!-- Statistik -->
    <section class="stats">
      <div class="container stats-grid">
        <div class="stat"><strong id="st-venue">-</strong><span>Venue</span></div>
        <div class="stat"><strong id="st-kota">-</strong><span>Kota / Kabupaten</span></div>
        <div class="stat"><strong id="st-lap">-</strong><span>Lapangan</span></div>
        <div class="stat"><strong id="st-spar">-</strong><span>Slot sparring terbuka</span></div>
      </div>
    </section>

    <!-- Cabang olahraga -->
    <section id="olahraga">
      <div class="container center">
        <h2 class="section-title">Cabang Olahraga</h2>
        <p class="section-sub">Pilih olahraga favoritmu dan langsung lihat venue yang tersedia.</p>
        <div class="grid grid-7" id="olahraga-list"></div>
      </div>
    </section>

    <!-- Venue populer -->
    <section id="venue-populer" class="bg-putih">
      <div class="container">
        <h2 class="section-title">Venue Populer</h2>
        <p class="section-sub">Venue dengan rating tertinggi di seluruh Pulau Jawa.</p>
        <div class="chips" id="region-chips"></div>
        <div class="grid grid-4" id="venue-list"></div>
        <p class="center" style="margin-top:28px"><a href="venue.php" class="btn btn-primary">Lihat Semua Venue</a></p>
      </div>
    </section>

    <!-- Sparring -->
    <section id="sparring">
      <div class="container">
        <h2 class="section-title">Cari Lawan Sparring</h2>
        <p class="section-sub">Tim dan komunitas yang sedang mencari lawan tanding. Tekan “Tantang / Bergabung” saat kamu siap.</p>
        <div class="grid grid-3" id="sparring-preview"></div>
        <p class="center" style="margin-top:28px"><a href="sparring.php" class="btn btn-outline">Lihat Semua Sparring</a></p>
      </div>
    </section>

    <!-- Cara booking -->
    <section id="cara-booking" class="bg-putih">
      <div class="container center">
        <h2 class="section-title">Cara Booking</h2>
        <p class="section-sub">Jelajahi dulu, login belakangan.</p>
        <div class="grid grid-4">
          <div class="langkah"><div class="no">1</div><h3>Cari Venue</h3><p>Filter berdasarkan provinsi, kota, olahraga, dan harga.</p></div>
          <div class="langkah"><div class="no">2</div><h3>Cek Jadwal</h3><p>Lihat slot jam yang kosong atau sudah dipesan, tanpa login.</p></div>
          <div class="langkah"><div class="no">3</div><h3>Konfirmasi</h3><p>Login atau daftar saat menekan tombol konfirmasi booking.</p></div>
          <div class="langkah"><div class="no">4</div><h3>Main!</h3><p>Tunjukkan kode booking di venue dan nikmati permainanmu.</p></div>
        </div>
      </div>
    </section>

    <!-- Keunggulan -->
    <section>
      <div class="container center">
        <h2 class="section-title">Kenapa ArenaKu?</h2>
        <p class="section-sub">Booking dan cari lawan jadi lebih praktis.</p>
        <div class="grid grid-4">
          <div class="card keunggulan"><div class="ikon">🔓</div><h3>Akses Tanpa Login</h3><p>Lihat venue dan jadwal terbuka untuk semua pengunjung.</p></div>
          <div class="card keunggulan"><div class="ikon">📅</div><h3>Jadwal Jelas</h3><p>Slot yang sudah dipesan tidak bisa dipilih lagi, tidak ada double booking.</p></div>
          <div class="card keunggulan"><div class="ikon">🤝</div><h3>Cari Lawan Mudah</h3><p>Buat postingan sparring lengkap dengan level skill dan skema biaya.</p></div>
          <div class="card keunggulan"><div class="ikon">💰</div><h3>Harga Transparan</h3><p>Harga mulai per sesi tampil jelas di setiap kartu venue.</p></div>
        </div>
      </div>
    </section>

    <!-- Testimoni -->
    <section class="bg-putih">
      <div class="container">
        <h2 class="section-title center">Kata Mereka</h2>
        <p class="section-sub center">Pengalaman pengguna (contoh).</p>
        <div class="grid grid-3">
          <div class="card testimoni"><blockquote>“Bisa cek jam kosong dulu tanpa daftar. Baru login pas mau booking, praktis banget.”</blockquote><cite>Rizky · Futsal</cite></div>
          <div class="card testimoni"><blockquote>“Dapat lawan sparring padel dalam sehari. Level skill-nya jelas jadi pas.”</blockquote><cite>Dewi · Padel</cite></div>
          <div class="card testimoni"><blockquote>“Slot yang sudah dipesan langsung tertutup, tidak ada lagi cerita bentrok jadwal.”</blockquote><cite>Andra · Basketball</cite></div>
        </div>
      </div>
    </section>

    <!-- FAQ -->
    <section id="faq">
      <div class="container">
        <h2 class="section-title center">Pertanyaan Umum</h2>
        <p class="section-sub center">Jawaban singkat untuk hal yang sering ditanyakan.</p>
        <div class="faq" id="faq-list">
          <div class="faq-item"><button type="button" class="faq-q">Apakah harus login untuk melihat jadwal? <span>+</span></button>
            <div class="faq-a">Tidak. Detail venue dan jadwal ketersediaan terbuka untuk semua. Login hanya diminta saat konfirmasi booking atau menerima tantangan sparring.</div></div>
          <div class="faq-item"><button type="button" class="faq-q">Bagaimana cara booking lapangan? <span>+</span></button>
            <div class="faq-a">Buka detail venue, pilih lapangan, tanggal, dan satu atau beberapa jam berurutan, lalu tekan Konfirmasi Booking.</div></div>
          <div class="faq-item"><button type="button" class="faq-q">Bagaimana cara kerja sparring? <span>+</span></button>
            <div class="faq-a">Satu tim membuat postingan (venue, jam, level, biaya). Tim lain menekan Tantang / Bergabung dan mendapat kontak PIC.</div></div>
          <div class="faq-item"><button type="button" class="faq-q">Apakah data venue ini asli? <span>+</span></button>
            <div class="faq-a">Tidak. Seluruh data pada website ini adalah data dummy untuk keperluan tugas kuliah.</div></div>
        </div>
      </div>
    </section>

    <!-- CTA -->
    <section class="cta">
      <div class="container">
        <h2 class="section-title">Siap main hari ini?</h2>
        <p>Cek jadwal lapangan sekarang, gratis dan tanpa login.</p>
        <a href="jadwal.php" class="btn btn-aksen">Lihat Jadwal Lapangan</a>
      </div>
    </section>
  </main>

  <div id="site-footer"></div>
  <script src="js/app.js"></script>
  <script src="js/chat.js"></script>
  <script src="js/home.js"></script>
</body>
</html>
