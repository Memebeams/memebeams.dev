# The clan webapp as one server. nginx.conf in apps/taskman-tactics says what lives at which address.
#   apps/home             placeholder page at the bare address
#   apps/memebeams-dev    clan website
#   osrs-battleship       battleship website, from its own repository
#   apps/ri               bounty bot and battleship API (Node)
#   apps/taskman-tactics  Taskman Tactics admin site and Discord bot (PHP), off unless TT_ENABLED=true
ARG TT_ADMIN_REF=3e3aed2b25115f61dc425370e082f1b4a95e41b0
ARG TT_SHERLOCK_REF=d02eacd5ab2b7075fbb39c211f13a6897994c2ea
ARG TT_MAP_REF=b2a1ac71cb88412e7f81e2ba72c28f13f2e4ec8a
ARG BATTLESHIP_REF=d2e881add762f08b7d68aed5ee5065174b346692
ARG TT_MAP_URL=https://memebeams.dev/map

FROM node:22-bookworm-slim AS clan
WORKDIR /app/clan
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY . .
RUN NX_DAEMON=false npx nx build memebeams-dev --base-href=/
RUN NX_DAEMON=false npx nx build ri && npm prune --omit=dev --no-audit --no-fund

FROM ubuntu:26.04 AS base
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      ca-certificates curl nginx-light gettext-base \
      php8.5-cli php8.5-fpm php8.5-bcmath php8.5-curl php8.5-gd php8.5-intl php8.5-mbstring \
      php8.5-sqlite3 php8.5-xml php8.5-zip \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app

FROM base AS tt-source
ARG TT_ADMIN_REF
ARG TT_SHERLOCK_REF
ARG TT_MAP_URL
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends git unzip composer
RUN set -eu; \
    for pair in "admin tt-admin $TT_ADMIN_REF" "sherlock tt-sherlock $TT_SHERLOCK_REF"; do \
      set -- $pair; \
      git init -q "/app/$1"; \
      git -C "/app/$1" fetch -q --depth 1 "https://github.com/taskman-tactics/$2" "$3"; \
      git -C "/app/$1" checkout -q FETCH_HEAD; \
      rm -rf "/app/$1/.git"; \
    done
# The admin site normally owns "/". Move it to /tt-admin so the other sites can share the address.
RUN sed -i "s#->path('')#->path('tt-admin')#" /app/admin/app/Providers/Filament/AdminPanelProvider.php \
    && grep -q "path('tt-admin')" /app/admin/app/Providers/Filament/AdminPanelProvider.php \
    && sed -i "s#redirectUsersTo('/')#redirectUsersTo('/tt-admin')#" /app/admin/bootstrap/app.php \
    && grep -q "redirectUsersTo('/tt-admin')" /app/admin/bootstrap/app.php
RUN cd /app/admin && composer install --no-dev --no-interaction --prefer-dist --optimize-autoloader
COPY apps/taskman-tactics/patch-bot.sh /tmp/
RUN bash /tmp/patch-bot.sh /app/sherlock "$TT_MAP_URL" && php -l /app/sherlock/app/Tasks/DiscordStructureSyncTask.php
RUN cd /app/sherlock && composer install --no-dev --no-interaction --prefer-dist --optimize-autoloader

FROM base AS site-source
ARG TT_MAP_REF
ARG BATTLESHIP_REF
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends git
COPY apps/taskman-tactics/one-address.sh /tmp/
RUN set -eu; \
    for trio in "battleship Memebeams/osrs-battleship $BATTLESHIP_REF" "map taskman-tactics/tt-map $TT_MAP_REF"; do \
      set -- $trio; \
      git init -q "/app/$1"; \
      git -C "/app/$1" fetch -q --depth 1 "https://github.com/$2" "$3"; \
      git -C "/app/$1" checkout -q FETCH_HEAD; \
      rm -rf "/app/$1/.git"; \
    done; \
    bash /tmp/one-address.sh /app/battleship /app/map

FROM node:22-bookworm-slim AS battleship-site
COPY --from=site-source /app/battleship /app/battleship
WORKDIR /app/battleship
RUN npm ci --no-audit --no-fund
RUN NX_DAEMON=false npx nx build osrs-battleship --configuration=production --base-href=/battleship/

FROM node:22-bookworm-slim AS map-site
COPY --from=site-source /app/map /app/map
WORKDIR /app/map
RUN npm install -g bun@1.4.3 && bun install --frozen-lockfile
RUN npx ng build --base-href=/map/ && bun scripts/minify-territories-geojson.mjs

FROM node:23-bookworm-slim AS tt-assets
COPY --from=tt-source /app/admin /app/admin
WORKDIR /app/admin
RUN npm install --no-audit --no-fund && npm run build

FROM base
COPY --from=clan /usr/local/bin/node /usr/local/bin/node
COPY --from=clan /app/clan/node_modules /app/clan/node_modules
COPY --from=clan /app/clan/dist/apps/ri /app/clan/dist/apps/ri
COPY apps/home /app/sites/home
COPY --from=clan /app/clan/dist/apps/memebeams-dev/browser /app/sites/clan
COPY --from=battleship-site /app/battleship/dist/osrs-battleship/browser /app/sites/battleship
COPY --from=map-site /app/map/dist/tt-map/browser /app/sites/map
COPY --from=tt-source /app/admin /app/admin
COPY --from=tt-source /app/sherlock /app/sherlock
COPY --from=tt-assets /app/admin/public/build /app/admin/public/build
COPY apps/taskman-tactics/trustedproxy.php /app/admin/config/trustedproxy.php
COPY apps/taskman-tactics/sqlite.php apps/taskman-tactics/first-admin.php apps/taskman-tactics/backup.php /app/tools/
COPY apps/taskman-tactics/nginx*.conf apps/taskman-tactics/php-fpm.conf /etc/clan/
COPY apps/taskman-tactics/php.ini /etc/php/8.5/cli/conf.d/99-clan.ini
COPY apps/taskman-tactics/php.ini /etc/php/8.5/fpm/conf.d/99-clan.ini
COPY apps/taskman-tactics/start.sh /usr/local/bin/start-clan
RUN chmod +x /usr/local/bin/start-clan \
    && php /app/tools/sqlite.php /app/admin/config/database.php /app/sherlock/vendor/laracord/framework/config/database.php \
    && rm -rf /app/admin/public/storage \
    && ln -s /var/data/taskman/admin-storage/app/public /app/admin/public/storage \
    # Laracord keeps its cache here whatever CACHE_STORE says, and the bot runs as www-data.
    && chown -R www-data:www-data /app/sherlock/.laracord
CMD ["start-clan"]
