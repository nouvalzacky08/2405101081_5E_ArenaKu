<?php
session_start();
require "config.php";
$error = "";

if ($_SERVER["REQUEST_METHOD"] === "POST") {
    $nama  = trim($_POST["nama"] ?? "");
    $email = strtolower(trim($_POST["email"] ?? ""));
    $hp    = preg_replace('/[\s-]/', '', $_POST["hp"] ?? "");
    $pw    = $_POST["password"] ?? "";

    if (strlen($nama) < 3)                              $error = "Nama minimal 3 karakter.";
    elseif (!filter_var($email, FILTER_VALIDATE_EMAIL)) $error = "Email tidak valid.";
    elseif (!preg_match('/^(08|\+628)\d{8,11}$/', $hp)) $error = "Nomor HP tidak valid.";
    elseif (strlen($pw) < 6)                            $error = "Kata sandi minimal 6 karakter.";
    else {
        $cek = $koneksi->prepare("SELECT 1 FROM pengguna WHERE email = ?");
        $cek->execute([$email]);
        if ($cek->fetch()) {
            $error = "Email sudah terdaftar.";
        } else {
            $ins = $koneksi->prepare(
                "INSERT INTO pengguna (nama, email, hp, password_hash, role)
                 VALUES (?, ?, ?, ?, 'user') RETURNING id"
            );
            $ins->execute([$nama, $email, $hp, password_hash($pw, PASSWORD_DEFAULT)]);
            $_SESSION["user"] = ["id" => $ins->fetchColumn(), "nama" => $nama, "email" => $email, "role" => "user"];
            header("Location: index.php");   // langsung masuk setelah daftar
            exit;
        }
    }
}
?>
<!DOCTYPE html>
<html lang="id"><head><meta charset="UTF-8"><title>Daftar - ArenaKu</title></head>
<body>
<h2>Daftar ArenaKu</h2>
<?php if ($error): ?><p style="color:red"><?= htmlspecialchars($error) ?></p><?php endif; ?>
<form method="post">
  <p><input name="nama"  placeholder="Nama lengkap" required></p>
  <p><input name="email" type="email" placeholder="Email" required></p>
  <p><input name="hp"    placeholder="No. HP (08...)" required></p>
  <p><input name="password" type="password" placeholder="Kata sandi (min. 6)" required></p>
  <button>Daftar</button> <a href="login.php">Sudah punya akun?</a>
</form>
</body></html>