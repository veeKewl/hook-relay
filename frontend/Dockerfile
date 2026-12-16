# syntax=docker/dockerfile:1

FROM docker.io/library/node:24-bookworm-slim AS build
WORKDIR /app

RUN corepack enable
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
RUN pnpm install --frozen-lockfile
COPY . .
ARG HOOKRELAY_FRONTEND_MODE
RUN case "$HOOKRELAY_FRONTEND_MODE" in demo|operator) ;; *) exit 1 ;; esac && \
    VITE_HOOKRELAY_MODE="$HOOKRELAY_FRONTEND_MODE" pnpm build

FROM docker.io/nginxinc/nginx-unprivileged:1.28-alpine
COPY nginx.production.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/dist /usr/share/nginx/html
USER 101:101
EXPOSE 8080
