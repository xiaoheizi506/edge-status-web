FROM alpine:3.20

RUN apk add --no-cache curl unzip nginx ca-certificates && \
    mkdir -p /usr/local/bin /etc/xray /run/nginx /var/www/html && \
    curl -L -o /tmp/xray.zip https://github.com/XTLS/Xray-core/releases/latest/download/Xray-linux-64.zip && \
    unzip -o /tmp/xray.zip xray -d /usr/local/bin/ && \
    chmod +x /usr/local/bin/xray && \
    rm -f /tmp/xray.zip

RUN printf '<!DOCTYPE html><html><head><meta charset="utf-8"><title>Edge Status</title></head><body><h1>Service Operational</h1></body></html>\n' > /var/www/html/index.html

RUN cat <<'EOF' > /start.sh
#!/bin/sh
set -e
PORT="${PORT:-10000}"
UUID="${APP_UUID:-5c0bda75-ebcf-4dce-a55e-3f9b6c3ec31d}"
WS_PATH="${WS_PATH:-/ws}"

cat <<XRAY > /etc/xray/config.json
{
  "log": { "loglevel": "warning" },
  "inbounds": [
    {
      "listen": "127.0.0.1",
      "port": 10001,
      "protocol": "vless",
      "settings": {
        "clients": [{ "id": "${UUID}" }],
        "decryption": "none"
      },
      "streamSettings": {
        "network": "ws",
        "wsSettings": { "path": "${WS_PATH}" }
      }
    }
  ],
  "outbounds": [{ "protocol": "freedom" }]
}
XRAY

cat <<NGINX > /etc/nginx/http.d/default.conf
server {
    listen ${PORT} default_server;
    listen [::]:${PORT} default_server;
    server_name _;
    root /var/www/html;
    index index.html;

    location / {
        try_files \$uri \$uri/ =404;
    }

    location = /health {
        default_type application/json;
        return 200 '{"ok":true,"edge":"render"}';
    }

    location ${WS_PATH} {
        proxy_redirect off;
        proxy_pass http://127.0.0.1:10001;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_read_timeout 3600s;
    }
}
NGINX

/usr/local/bin/xray run -c /etc/xray/config.json &
exec nginx -g "daemon off;"
EOF

RUN chmod +x /start.sh
EXPOSE 10000
CMD ["/start.sh"]
