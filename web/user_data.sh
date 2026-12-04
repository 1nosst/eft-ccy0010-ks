#!/bin/bash
# Capa web: Apache + PHP. Se instala sola al lanzar cada instancia del ASG.
dnf install -y httpd php php-mysqlnd
systemctl enable --now httpd

TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
IID=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)
AZ=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/placement/availability-zone)
IP=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/local-ipv4)

cat > /var/www/html/config.php <<'EOF'
<?php
$db_host = "${db_host}";
$db_user = "${db_user}";
$db_pass = "${db_pass}";
$db_name = "${db_name}";
$s3_url  = "${s3_url}";
EOF
echo "<?php \$iid='$IID'; \$az='$AZ'; \$ip='$IP';" > /var/www/html/instancia.php

echo "OK" > /var/www/html/health.php

cat > /var/www/html/index.php <<'EOF'
<?php
require 'config.php'; require 'instancia.php';
$estado = "Conectado"; $total = 0; $filas = [];
try {
  $pdo = new PDO("mysql:host=$db_host;dbname=$db_name;charset=utf8mb4", $db_user, $db_pass, [PDO::ATTR_TIMEOUT => 3, PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
  $pdo->exec("CREATE TABLE IF NOT EXISTS visitas (id INT AUTO_INCREMENT PRIMARY KEY, instancia VARCHAR(30), az VARCHAR(20), fecha DATETIME DEFAULT CURRENT_TIMESTAMP)");
  $st = $pdo->prepare("INSERT INTO visitas (instancia, az) VALUES (?, ?)"); $st->execute([$iid, $az]);
  $total = $pdo->query("SELECT COUNT(*) FROM visitas")->fetchColumn();
  $filas = $pdo->query("SELECT id, instancia, az, fecha FROM visitas ORDER BY id DESC LIMIT 6")->fetchAll(PDO::FETCH_ASSOC);
} catch (Exception $e) { $estado = "Error: " . $e->getMessage(); }
?>
<!DOCTYPE html>
<html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>CloudShop KS - Arquitectura 3 capas</title>
<link rel="stylesheet" href="<?= $s3_url ?>/estilos.css">
</head><body>
<header><img src="<?= $s3_url ?>/logo-ks.png" alt="Logo" class="logo"><div><h1>CloudShop KS</h1><p>Sitio web sobre arquitectura de 3 capas en AWS · EFT CCY0010 · Kevin Salvatierra</p></div></header>
<main>
<section class="grid">
  <div class="card web"><h2>Capa web (EC2 + ALB + ASG)</h2>
    <p>Respondió la instancia:</p><p class="big"><?= htmlspecialchars($iid) ?></p>
    <p>Zona de disponibilidad: <b><?= htmlspecialchars($az) ?></b><br>IP privada: <?= htmlspecialchars($ip) ?></p>
    <p class="hint">Recarga la página (F5): el ALB reparte las solicitudes entre instancias de distintas AZ.</p></div>
  <div class="card datos"><h2>Capa de datos (RDS MySQL Multi-AZ)</h2>
    <p>Estado de conexión: <b><?= htmlspecialchars($estado) ?></b></p>
    <p>Visitas registradas en la base de datos:</p><p class="big"><?= (int)$total ?></p></div>
  <div class="card s3"><h2>Almacenamiento (Amazon S3)</h2>
    <p>Logo, banner y hoja de estilos se sirven desde el bucket S3 de recursos estáticos.</p>
    <img src="<?= $s3_url ?>/banner-ks.png" alt="Banner" class="banner"></div>
</section>
<h2>Últimas visitas (tabla <code>visitas</code> en RDS)</h2>
<table><tr><th>#</th><th>Instancia</th><th>AZ</th><th>Fecha (UTC)</th></tr>
<?php foreach ($filas as $f): ?><tr><td><?= $f['id'] ?></td><td><?= htmlspecialchars($f['instancia']) ?></td><td><?= htmlspecialchars($f['az']) ?></td><td><?= $f['fecha'] ?></td></tr><?php endforeach; ?>
</table>
</main>
<footer>VPC-KS · ALB-KS · ASG-KS · RDS-KS · S3-KS</footer>
</body></html>
EOF
chown -R apache:apache /var/www/html
systemctl restart httpd
