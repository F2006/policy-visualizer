# syntax=docker/dockerfile:1

# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: Apache-2.0

# Base images are pinned by digest for reproducible builds. To update, pull the
# tag and copy the new digest:
#   docker pull node:22-alpine && docker inspect --format '{{index .RepoDigests 0}}' node:22-alpine

# ---- Build stage: compile the static site (not shipped) ----
FROM node:22-alpine@sha256:83d923b3c7447fd998cbada9d918d67f64efc7375a104f4ce681f0e8cd496400 AS build
WORKDIR /app
RUN chown node:node /app
USER node

COPY --chown=node:node package.json package-lock.json .npmrc ./
RUN --mount=type=cache,target=/home/node/.npm,uid=1000,gid=1000 \
    npm ci --ignore-scripts --no-audit --no-fund

COPY --chown=node:node tsconfig.json tsconfig.node.json vite.config.ts index.html ./
COPY --chown=node:node public ./public
COPY --chown=node:node src ./src
COPY --chown=node:node tests ./tests
RUN npm run build

# ---- Runtime stage: unprivileged nginx serving static files only ----
# nginx 1.30 on Alpine, runs as uid 101.
FROM nginxinc/nginx-unprivileged:stable-alpine-slim@sha256:5d8bb9437d74a600ec5dbf90c035451c724dc33eac8d3a71078f6f8612c345f6

LABEL org.opencontainers.image.title="policy-visualizer" \
      org.opencontainers.image.description="Static IAM policy visualizer served by unprivileged nginx" \
      org.opencontainers.image.licenses="Apache-2.0"

# Content is root-owned and read-only to the nginx user, so a compromised
# worker cannot modify the files it serves.
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build --chown=root:root /app/dist /usr/share/nginx/html

USER 101
EXPOSE 3000

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD wget -q --spider http://127.0.0.1:3000/ || exit 1
