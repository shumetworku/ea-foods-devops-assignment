# syntax=docker/dockerfile:1

# ---------- Stage 1: builder (has compilers; never shipped) ----------
FROM python:3.15-slim-bookworm AS builder
ENV PIP_NO_CACHE_DIR=1 PIP_DISABLE_PIP_VERSION_CHECK=1
RUN apt-get update \
 && apt-get install -y --no-install-recommends build-essential pkg-config default-libmysqlclient-dev \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /build
# AWS RDS certificate bundle (used to verify the database server over TLS).
# Hardening idea: pin it with ADD --checksum=sha256:<hash>.
ADD https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem /rds/global-bundle.pem
COPY requirements.txt .
# Build wheels once; mysqlclient needs a C compiler to build.
RUN pip wheel --wheel-dir /wheels -r requirements.txt

# ---------- Stage 2: runtime (small, non-root) ----------
FROM python:3.15-slim-bookworm AS runtime
ARG GIT_SHA=unknown
ARG BUILD_DATE=unknown
LABEL org.opencontainers.image.title="orders-api" \
      org.opencontainers.image.revision="${GIT_SHA}" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.source="https://github.com/shumetworku/ea-foods-devops-assignment"

ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1

# Patch OS packages first: base image tags are rebuilt only periodically, so
# fixed CVEs can lag behind. Then add the runtime-only library for mysqlclient
# and an unprivileged user.
# hadolint ignore=DL3005
RUN apt-get update \
 && apt-get upgrade -y --no-install-recommends \
 && apt-get install -y --no-install-recommends libmariadb3 \
 && rm -rf /var/lib/apt/lists/* \
 && groupadd --system --gid 10001 app \
 && useradd  --system --uid 10001 --gid app --no-create-home --shell /usr/sbin/nologin app
 # World-readable so the non-root user can read it.
COPY --from=builder --chmod=644 /rds/global-bundle.pem /etc/ssl/certs/rds-global-bundle.pem

WORKDIR /app
COPY requirements.txt .
# Mount the wheels from the builder for this one command only, so they never
# end up in a layer of the final image.
RUN --mount=type=bind,from=builder,source=/wheels,target=/wheels \
    pip install --no-index --find-links=/wheels -r requirements.txt

COPY --chown=app:app . .

USER 10001
EXPOSE 8000

# keep-alive 65s must exceed the ALB idle timeout (60s), otherwise the ALB
# reuses connections gunicorn already closed -> sporadic 502s.
CMD ["gunicorn", "orders_api.wsgi:application", \
     "--bind", "0.0.0.0:8000", \
     "--worker-class", "gthread", "--workers", "2", "--threads", "4", \
     "--keep-alive", "65", \
     "--access-logfile", "-"]
