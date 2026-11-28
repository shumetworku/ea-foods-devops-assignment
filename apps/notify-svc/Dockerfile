# syntax=docker/dockerfile:1

# ---------- Stage 1: build + test gate ----------
FROM node:26-alpine AS build
WORKDIR /app
COPY package.json server.js server.test.js ./
# A failing unit test fails the image build.
RUN node --test

# ---------- Stage 2: runtime (plain Alpine + only the node binary) ----------
# The official node image bundles npm, yarn and corepack, which this service
# never uses and which carry their own CVEs. Starting from plain Alpine and
# copying just the node binary removes them from the image entirely.
FROM alpine:3.24 AS runtime
ARG GIT_SHA=unknown
ARG BUILD_DATE=unknown
LABEL org.opencontainers.image.title="notify-svc" \
      org.opencontainers.image.revision="${GIT_SHA}" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.source="https://github.com/shumetworku/ea-foods-devops-assignment"

ENV NODE_ENV=production

# libstdc++ is the only shared library node needs beyond musl (already in Alpine).
RUN apk add --no-cache libstdc++ \
 && addgroup -g 1000 -S app \
 && adduser -S -u 1000 -G app -H -s /sbin/nologin app

COPY --from=build /usr/local/bin/node /usr/local/bin/node

WORKDIR /app
COPY --from=build --chown=1000:1000 /app/package.json /app/server.js ./

USER 1000:1000
EXPOSE 3000

# Run node directly (not "npm start"): npm would sit in front as PID 1 and
# swallow SIGTERM, breaking graceful shutdown.
CMD ["node", "server.js"]
