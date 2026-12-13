#!/bin/bash
export DEBIAN_FRONTEND=noninteractive
source /vagrant/.env

MI_IP=$1
ROL=$2

apt-get update -y
apt-get install -y mariadb-server galera-4 rsync

cat << EOF > /etc/mysql/mariadb.conf.d/60-galera.cnf
[mysqld]
bind-address = ${MI_IP}
binlog_format = ROW
default-storage-engine = InnoDB
innodb_autoinc_lock_mode = 2
wsrep_on = ON
wsrep_provider = /usr/lib/galera/libgalera_smm.so
wsrep_cluster_name = "${CLUSTER_NAME}"
wsrep_cluster_address = "gcomm://192.168.50.41,192.168.50.42,192.168.50.43"
wsrep_node_address = "${MI_IP}"
wsrep_sst_method = rsync
EOF

systemctl stop mariadb

if [ "$ROL" = "bootstrap" ]; then
    galera_new_cluster
    mysql -e "CREATE DATABASE IF NOT EXISTS ${DB_NAME} DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
    mysql -e "CREATE USER IF NOT EXISTS '${DB_USER}'@'192.168.50.30' IDENTIFIED BY '${DB_PASS}';"
    mysql -e "GRANT ALL PRIVILEGES ON ${DB_NAME}.* TO '${DB_USER}'@'192.168.50.30';"
    mysql -e "CREATE USER IF NOT EXISTS '${HAPROXY_USER}'@'192.168.50.30';"
    mysql -e "FLUSH PRIVILEGES;"
else
    # Los nodos 2 y 3 se unen automáticamente al clúster existente
    systemctl start mariadb
fi

systemctl enable mariadb
