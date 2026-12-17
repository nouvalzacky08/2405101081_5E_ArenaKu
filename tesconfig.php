<?php
require "config.php";

$venue = $koneksi->query("SELECT COUNT(*) FROM venue")->fetchColumn();
echo "Koneksi berhasil! Jumlah venue di database: " . $venue;

echo "<h3>5 venue pertama</h3><ul>";
foreach ($koneksi->query("SELECT nama, harga_mulai FROM venue ORDER BY id LIMIT 5") as $r) {
    echo "<li>" . htmlspecialchars($r['nama']) . " - Rp" . number_format($r['harga_mulai'], 0, ',', '.') . "</li>";
}
echo "</ul>";