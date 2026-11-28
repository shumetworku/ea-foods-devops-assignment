# syntax=docker/dockerfile:1

# ---------- Stage 1: build + test gate ----------
FROM node:22-alpine AS build
WORKDIR /app
COPY package.json server.js server.test.js ./
# A failing unit test fails the image build. When runtime dependencies are
# added later, install them here (npm ci --omit=dev) and copy node_modules below.
RUN node --test

# ---------- Stage 2: runtime ----------
FROM node:22-alpine AS runtime
ARG GIT_SHA=unknown
ARG BUILD_DATE=unknown
LABEL org.opencontainers.image.title="notify-svc" \
      org.opencontainers.image.revision="${GIT_SHA}" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.source="https://github.com/<your-github-username>/ea-foods-devops-assignment"

ENV NODE_ENV=production
WORKDIR /app
# Only runtime files: no tests, no build tooling.
COPY --from=build --chown=1000:1000 /app/package.json /app/server.js ./

USER 1000:1000
EXPOSE 3000

# Run node directly (not "npm start"): npm would sit in front as PID 1 and
# swallow SIGTERM, breaking graceful shutdown.
CMD ["node", "server.js"]
