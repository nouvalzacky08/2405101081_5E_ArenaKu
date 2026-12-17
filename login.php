<?php
session_start();
require "config.php";
$error = "";

if ($_SERVER["REQUEST_METHOD"] === "POST") {
    $id = strtolower(trim($_POST["id"] ?? ""));   // email atau username admin
    $pw = $_POST["password"] ?? "";

    $st = $koneksi->prepare("SELECT * FROM pengguna WHERE lower(email) = ? OR lower(username) = ?");
    $st->execute([$id, $id]);
    $u = $st->fetch(PDO::FETCH_ASSOC);

    $ok = false;
    if ($u) {
        if (strlen($u["password_hash"]) === 64) {
            // akun contoh dari skrip SQL (SHA-256 gaya aplikasi lama)
            $ok = hash_equals($u["password_hash"], hash("sha256", "arenaku|" . strtolower($u["email"]) . "|" . $pw));
        } else {
            $ok = password_verify($pw, $u["password_hash"]);
        }
    }

    if ($ok) {
        session_regenerate_id(true);
        $_SESSION["user"] = ["id" => $u["id"], "nama" => $u["nama"], "email" => $u["email"], "role" => $u["role"]];
        header("Location: " . ($u["role"] === "admin" ? "admin.php" : "index.php"));
        exit;
    }
    $error = "Email/username atau kata sandi salah.";
}
?>
<!DOCTYPE html>
<html lang="id"><head><meta charset="UTF-8"><title>Masuk - ArenaKu</title></head>
<body>
<h2>Masuk ke ArenaKu</h2>
<?php if ($error): ?><p style="color:red"><?= htmlspecialchars($error) ?></p><?php endif; ?>
<form method="post">
  <p><input name="id" placeholder="Email atau username" required></p>
  <p><input name="password" type="password" placeholder="Kata sandi" required></p>
  <button>Masuk</button> <a href="daftar.php">Daftar</a>
</form>
</body></html>