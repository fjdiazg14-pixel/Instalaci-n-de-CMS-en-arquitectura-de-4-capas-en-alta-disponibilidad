#!/bin/bash
export DEBIAN_FRONTEND=noninteractive

apt-get update -y
apt-get install -y nginx nfs-common
mkdir -p /var/www/html/wordpress
grep -q "192.168.50.25:/var/www/html/wordpress" /etc/fstab || echo "192.168.50.25:/var/www/html/wordpress /var/www/html/wordpress nfs defaults,_netdev 0 0" >> /etc/fstab
mount -a
rm -f /etc/nginx/sites-enabled/default

cat << 'EOF' > /etc/nginx/sites-available/wordpress
server {
    listen 80;
    server_name _;
    root /var/www/html/wordpress;
    index index.php index.html;

    # Cabecera personalizada indicando qué servidor web responde
    add_header X-Backend-Server $hostname always;

    # Obtener IP real del visitante enviada por el balanceador
    set_real_ip_from 192.168.50.10;
    real_ip_header X-Forwarded-For;

    location / {
        try_files $uri $uri/ /index.php?$args;
    }

    location ~ \.php$ {
        include snippets/fastcgi-php.conf;
        fastcgi_pass 192.168.50.25:9000;
    }
}
EOF

ln -sf /etc/nginx/sites-available/wordpress /etc/nginx/sites-enabled/
nginx -t && systemctl restart nginx
systemctl enable nginx
