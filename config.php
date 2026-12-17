<?php

$host = "localhost";
$port = "5432";
$dbname = "ArenaKu";
$username = "postgres";
$password = "root";

try {
    $koneksi = new PDO(
        "pgsql:host=$host;port=$port;dbname=$dbname",
        $username,
        $password
    );

    $koneksi->setAttribute(
        PDO::ATTR_ERRMODE,
        PDO::ERRMODE_EXCEPTION
    );

} catch (PDOException $e) {
    die("Koneksi database gagal: " . $e->getMessage());
}

?>