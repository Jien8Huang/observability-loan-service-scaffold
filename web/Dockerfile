# syntax=docker/dockerfile:1.7
# Multi-stage build for the Angular SPA.
# Stage 1 builds the production bundle; stage 2 serves it via nginx.
# Runtime config is templated into assets/config.js by entrypoint.sh from env vars,
# so the same image runs unmodified across environments.

ARG NODE_TAG=20-alpine
ARG NGINX_TAG=1.27-alpine

FROM node:${NODE_TAG} AS build
WORKDIR /src

COPY package.json package-lock.json* ./
RUN npm ci --no-audit --no-fund

COPY . .
RUN npm run build -- --configuration=production

FROM nginx:${NGINX_TAG} AS runtime
WORKDIR /usr/share/nginx/html

# nginx.conf is rendered from a template by /docker-entrypoint.d/40-render-config.sh
# at container start so API_UPSTREAM (and runtime Auth0 config) can come from env.
COPY nginx.conf.template /etc/nginx/templates/default.conf.template

# Bring across the production bundle.
COPY --from=build /src/dist/youlend-loan-web/browser/ ./

# Entrypoint templates assets/config.js + nginx default.conf from env vars before nginx starts.
COPY entrypoint.sh /docker-entrypoint.d/40-render-config.sh
RUN chmod +x /docker-entrypoint.d/40-render-config.sh

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD wget -qO- http://localhost:8080/ || exit 1

# nginx:alpine provides /docker-entrypoint.sh that runs everything in /docker-entrypoint.d/
# in numeric order before exec'ing nginx. Our 40-render-config.sh runs before nginx boots.
