#!/bin/bash
export DEBIAN_FRONTEND=noninteractive
source /vagrant/.env

apt-get update -y
apt-get install -y nfs-kernel-server curl unzip mariadb-client php-fpm php-mysql php-curl php-gd php-mbstring php-xml php-xmlrpc php-soap php-intl php-zip
sed -i 's|^listen = .*|listen = 192.168.50.25:9000|' /etc/php/8.2/fpm/pool.d/www.conf
sed -i 's|^;listen.allowed_clients = .*|listen.allowed_clients = 192.168.50.21,192.168.50.22|' /etc/php/8.2/fpm/pool.d/www.conf
systemctl restart php8.2-fpm
systemctl enable php8.2-fpm
if [ ! -f /usr/local/bin/wp ]; then
    SUB="raw"
    DOM="githubusercontent.com"
    RUTA="wp-cli/builds/gh-pages/phar/wp-cli.phar"
    curl -sO "https://${SUB}.${DOM}/${RUTA}"
    chmod +x wp-cli.phar
    mv wp-cli.phar /usr/local/bin/wp
fi

mkdir -p /var/www/html/wordpress
cd /var/www/html/wordpress

if [ ! -f wp-config.php ]; then
    wp core download --allow-root
    wp config create --dbname="$DB_NAME" --dbuser="$DB_USER" --dbpass="$DB_PASS" --dbhost="192.168.50.30" --allow-root
    wp config set HTTP_HOST "\$_SERVER['HTTP_X_FORWARDED_HOST'] ?? \$_SERVER['HTTP_HOST']" --raw --allow-root
    wp core install --url="http://localhost:8080" --title="$WP_TITLE" --admin_user="$WP_ADMIN_USER" --admin_password="$WP_ADMIN_PASS" --admin_email="$WP_ADMIN_EMAIL" --skip-email --allow-root
    wp language core install es_ES --allow-root
    wp site switch-language es_ES --allow-root
    wp theme install astra --activate --allow-root
    wp post create --post_type=post --post_title="Entrada en Alta Disponibilidad" --post_content="Desplegado por Francisco Javier en clúster Galera." --post_status=publish --allow-root
fi

chown -R www-data:www-data /var/www/html/wordpress
chmod -R 644 /var/www/html/wordpress
chmod -R +X /var/www/html/wordpress
chmod 640 /var/www/html/wordpress/wp-config.php

cat << EOF > /etc/exports
/var/www/html/wordpress 192.168.50.21(rw,sync,no_subtree_check,root_squash) 192.168.50.22(rw,sync,no_subtree_check,root_squash)
EOF

exportfs -ra
systemctl restart nfs-kernel-server
systemctl enable nfs-kernel-server
