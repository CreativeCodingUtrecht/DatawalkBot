# syntax=docker/dockerfile:1

ARG NODE_VERSION=24

# Base for the stages that run `yarn install`. better-sqlite3 is a native addon: it
# downloads a prebuilt binary when available and compiles from source otherwise,
# so the toolchain is installed to keep the build working in both cases.
FROM node:${NODE_VERSION}-bookworm-slim AS deps-base
RUN apt-get update \
    && apt-get install -y --no-install-recommends python3 make g++ \
    && rm -rf /var/lib/apt/lists/*

# Build the SvelteKit app with all dependencies, including devDependencies
FROM deps-base AS build
WORKDIR /app
COPY app/package.json app/yarn.lock ./
RUN yarn install --frozen-lockfile
COPY app/ ./
# SvelteKit's post-build analysis imports the server modules, which runs their top-level
# code: the database setup and the Telegram bot throw when these variables are unset.
# Placeholders are enough to get through the build, the real values are provided at
# runtime and nothing of them ends up in the bundle.
RUN SQLITE_DATABASE_FILE=/tmp/datawalkbot-build.db \
    BOT_TOKEN=build-time-placeholder \
    ORIGIN=http://localhost \
    DATA_MEDIA_ROOT=/tmp/datawalkbot-build-media \
    yarn build

# Install the dependencies needed at runtime
FROM deps-base AS prod-deps
WORKDIR /app
COPY app/package.json app/yarn.lock ./
RUN yarn install --frozen-lockfile --production

# Runtime image
FROM node:${NODE_VERSION}-bookworm-slim
WORKDIR /app
# PORT is the port the web server listens on; docker-compose.yml publishes it on the host
ENV NODE_ENV=production \
    PORT=3000 \
    DATA_DIR=/app/data

COPY --from=prod-deps /app/node_modules ./node_modules
COPY --from=build /app/build ./build
COPY app/package.json ./
COPY --chmod=755 docker/entrypoint.sh /usr/local/bin/entrypoint.sh

EXPOSE 3000
# The script prepares the data volume and then runs CMD as the `node` user
ENTRYPOINT ["entrypoint.sh"]
# Start the web server that serves the build output (adapter-node's entry point)
CMD ["node", "build/index.js"]
