#!/bin/sh
# Render runtime config from environment variables before nginx starts.
# This lets the SAME built image be deployed to dev/staging/prod with different
# Auth0 + API URLs — no rebuild required.
#
# Two outputs:
#   1. /usr/share/nginx/html/assets/config.js — runtime config consumed by Angular
#   2. /etc/nginx/conf.d/default.conf — nginx config with API_UPSTREAM templated in

set -eu

CONFIG_PATH="/usr/share/nginx/html/assets/config.js"
NGINX_TEMPLATE="/etc/nginx/templates/default.conf.template"
NGINX_CONF="/etc/nginx/conf.d/default.conf"

cat > "$CONFIG_PATH" <<EOF
window.__APP_CONFIG__ = {
  auth0Domain: "${AUTH0_DOMAIN:-not-set.auth0.com}",
  auth0ClientId: "${AUTH0_CLIENT_ID:-not-set}",
  auth0Audience: "${AUTH0_AUDIENCE:-}",
  apiBaseUrl: "${API_BASE_URL:-/api}"
};
EOF

# API_UPSTREAM defaults to the docker-compose service name. In Kubernetes the Helm
# chart sets it to the in-cluster Service DNS (e.g. youlend-loan-api:8080).
sed "s|__API_UPSTREAM__|${API_UPSTREAM:-api:8080}|g" "$NGINX_TEMPLATE" > "$NGINX_CONF"

echo "[entrypoint] rendered $CONFIG_PATH and $NGINX_CONF (upstream=${API_UPSTREAM:-api:8080})"
