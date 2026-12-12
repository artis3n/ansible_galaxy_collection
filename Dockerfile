FROM node:26.14.0-slim@sha256:0266f6c9d930c7e62881a56f737231ea23fc02b0e96703da0784a09032f71389 AS node

FROM node AS builder
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY tsconfig.json ./
COPY src ./src
RUN npm run build

FROM node AS prod-deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev \
    && npm cache clean --force

FROM ghcr.io/astral-sh/uv:0.13.14@sha256:c27ad011934a5ce853963fef628d402706dac38f6621bf9ccdae416e8fb225e8 AS uv

# Python version is grouped with the devcontainer's python feature in renovate.json
FROM python:3.15-slim-trixie@sha256:b70a7fb3e60ceaf202ec9643be7d05cfddd334840ec58c54cda64242d743e41d AS runner

# Required for python inside Docker containers
ENV LC_ALL=C.UTF-8
ENV LANG=C.UTF-8

COPY --from=uv /uv /usr/local/bin/uv

# Only the node binary is needed at runtime; both images are Debian Trixie.
# libatomic1 is the one shared library node needs that this image lacks.
# Debian drops superseded package versions, so pinning one would break builds.
# hadolint ignore=DL3008
RUN apt-get update \
    && apt-get install -y --no-install-recommends libatomic1 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=node /usr/local/bin/node /usr/local/bin/node

WORKDIR /app

COPY requirements.txt ./
RUN uv pip install --system --compile-bytecode --no-cache -r requirements.txt

COPY package.json ./
COPY --from=prod-deps /app/node_modules ./node_modules
COPY --from=builder /app/dist ./dist

ENTRYPOINT ["node", "/app/dist/main.js"]
