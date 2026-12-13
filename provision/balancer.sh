#!/bin/bash
export DEBIAN_FRONTEND=noninteractive

apt-get update -y
apt-get install -y nginx
cat << 'EOF' > /etc/nginx/conf.d/log_backend.conf
log_format upstreamlog '$remote_addr - $remote_user [$time_local] "$request" $status $body_bytes_sent -> Backend: $upstream_addr ($upstream_http_x_backend_server)';

EOF

rm -f /etc/nginx/sites-enabled/default

cat << 'EOF' > /etc/nginx/sites-available/balanceador
upstream backend_webs {
    server 192.168.50.21 max_fails=2 fail_timeout=5s;
    server 192.168.50.22 max_fails=2 fail_timeout=5s;
}

server {
    listen 80;
    server_name _;

    access_log /var/log/nginx/access.log upstreamlog;

    location / {
        proxy_pass http://backend_webs;
        proxy_set_header Host $http_host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Host $http_host;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
EOF

ln -sf /etc/nginx/sites-available/balanceador /etc/nginx/sites-enabled/
nginx -t && systemctl restart nginx
systemctl enable nginx
