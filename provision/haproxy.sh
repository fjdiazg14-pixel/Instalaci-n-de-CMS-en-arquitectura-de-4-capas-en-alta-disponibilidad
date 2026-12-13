#!/bin/bash
export DEBIAN_FRONTEND=noninteractive
source /vagrant/.env

apt-get update -y
apt-get install -y haproxy

cat << EOF > /etc/haproxy/haproxy.cfg
global
    log /dev/log local0
    maxconn 2048

defaults
    log global
    mode tcp
    option tcplog
    timeout connect 5s
    timeout client  30s
    timeout server  30s

frontend mysql_front
    bind 192.168.50.30:3306
    default_backend galera_back

backend galera_back
    balance roundrobin
    option tcp-check
    server datos1 192.168.50.41:3306 check inter 2s rise 2 fall 3
    server datos2 192.168.50.42:3306 check inter 2s rise 2 fall 3
    server datos3 192.168.50.43:3306 check inter 2s rise 2 fall 3
EOF

systemctl restart haproxy
systemctl enable haproxy
