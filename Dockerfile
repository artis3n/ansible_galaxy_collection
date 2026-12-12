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

FROM ghcr.io/astral-sh/uv:0.13.13-python3.14-trixie-slim@sha256:5a81133c178ad30d16e45cf046d3ae4f28ca050d2858cdee8dd2a7b4cc83024e AS runner

# Required for python inside Docker containers
ENV LC_ALL=C.UTF-8
ENV LANG=C.UTF-8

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
