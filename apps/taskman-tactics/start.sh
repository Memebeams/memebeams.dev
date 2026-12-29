#!/bin/bash
# Starts the clan app, and Taskman Tactics beside it when TT_ENABLED=true.
set -uo pipefail

TT=/var/data/taskman
PUBLIC_PORT="${PORT:-10000}"
as_web=(setpriv --reuid=www-data --regid=www-data --init-groups)

# Runs a program and starts it again after a pause if it stops.
keep() {
  local name=$1 pause=$2 child=
  shift 2
  trap '[ -n "$child" ] && kill -TERM "$child" 2>/dev/null; wait; exit 0' TERM INT
  while true; do
    "$@" &
    child=$!
    wait "$child"
    echo "[$name] stopped; starting again in $pause seconds" >&2
    sleep "$pause" &
    child=$!
    wait "$child"
  done
}

setup_tt() {
  export APP_ENV=production APP_DEBUG=false
  export LOG_CHANNEL="${LOG_CHANNEL:-stderr}" LOG_LEVEL="${LOG_LEVEL:-info}"
  export SESSION_DRIVER=database CACHE_STORE=database QUEUE_CONNECTION=sync
  export DB_CONNECTION=sqlite DB_DATABASE="$TT/taskman.sqlite"
  export LARAVEL_STORAGE_PATH="$TT/admin-storage"
  export APP_URL="${ADMIN_URL:-${RENDER_EXTERNAL_URL:-http://localhost:$PUBLIC_PORT}}"

  mkdir -p "$LARAVEL_STORAGE_PATH"/{app/public,app/private,logs} \
    "$LARAVEL_STORAGE_PATH"/framework/{cache/data,sessions,views} "$TT/bot-storage" &&
    touch "$DB_DATABASE" || return 1
  [ -s "$TT/app.key" ] || (umask 077 && head -c 32 /dev/urandom | base64 >"$TT/app.key") || return 1
  APP_KEY="base64:$(cat "$TT/app.key")"
  export APP_KEY

  cd /app/admin &&
    php artisan migrate --force &&
    php /app/tools/first-admin.php &&
    php artisan config:cache &&
    php artisan route:cache &&
    php artisan view:cache &&
    chown -R www-data:www-data "$TT"
}

tt_bot() {
  cd /app/sherlock &&
    exec env APP_NAME=Sherlock CACHE_STORE=array STORAGE_PATH="$TT/bot-storage" HTTP_SERVER=127.0.0.1:8090 \
      DISCORD_TOKEN="${TT_DISCORD_TOKEN:-}" \
      "${as_web[@]}" php -d memory_limit=256M laracord bot:boot --no-interaction
}

tt_backup() {
  sleep 21600
  "${as_web[@]}" php /app/tools/backup.php "$TT/taskman.sqlite" "$TT/backups" || echo '[tt-backup] failed' >&2
}

pids=()
trap 'kill -TERM "${pids[@]}" 2>/dev/null; wait; exit 0' TERM INT

# The clan app first, so Taskman Tactics can't hold it up.
(cd /app/clan && PORT=3333 keep clan 10 node dist/apps/ri/main.js) &
pids+=("$!")

cp /etc/clan/nginx-clan-only.conf /tmp/nginx-site.conf
# Only ${PORT} is filled in; nginx's own $variables are left alone.
PORT="$PUBLIC_PORT" envsubst '${PORT}' </etc/clan/nginx.conf >/tmp/nginx.conf
nginx -c /tmp/nginx.conf &
web=$!
pids+=("$web")

# Taskman Tactics is other people's code, so it doesn't get the clan app's secrets.
unset DISCORD_TOKEN CLIENT_ID SERVER_ID SYNC_KEY BIN_API_KEY BOUNTY_BIN_ID LOAD_BOUNTY

if [ "${TT_ENABLED:-false}" = true ]; then
  if setup_tt; then
    (keep tt-web 5 php-fpm8.5 --fpm-config /etc/clan/php-fpm.conf) &
    pids+=("$!")
    cp /etc/clan/nginx-with-tt.conf /tmp/nginx-site.conf
    nginx -c /tmp/nginx.conf -s reload
    (keep tt-backup 1 tt_backup) &
    pids+=("$!")
    if [ "${TT_RUN_BOT:-false}" = true ]; then
      # This bot stops itself until its Discord settings are complete.
      (keep tt-bot 60 tt_bot) &
      pids+=("$!")
    fi
  else
    echo '[taskman-tactics] setup failed, so only the clan app is running' >&2
  fi
fi

# Without the web server nothing works, so leave and let Render restart the service.
wait "$web"
exit 1
