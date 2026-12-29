#!/bin/bash
# Build step: points the battleship and map sites at the APIs on their own address,
# and the map at its files under /map/. Stops the build if either site has moved things.
set -euo pipefail
battleship=$1 map=$2

swap() { # file, old text, new text
  grep -qF -- "$2" "$1" || { echo "one-address: '$2' not found in $1" >&2; exit 1; }
  OLD=$2 NEW=$3 perl -pi -e 's/\Q$ENV{OLD}\E/$ENV{NEW}/g' "$1"
}

swap "$battleship/src/lib/shared/src/lib/environments/environment.prod.ts" \
  "'https://memebeams-dev.onrender.com/api/battleship'" "'/api/battleship'"

swap "$map/src/environments/environment.production.ts" \
  "'https://admin.taskman-tactics.win/api'" '`${location.origin}/api`'
for f in board/board-map.ts viewer/territory-sidebar.ts timelapse/timelapse-map.ts territory/territory-author.ts; do
  swap "$map/src/app/$f" "'/basemap.webp'" "'/map/basemap.webp'"
done
swap "$map/src/app/viewer/territory-sidebar.ts" "'/omelette-du-fromage.ogg'" "'/map/omelette-du-fromage.ogg'"
swap "$map/src/app/viewer/scoreboard.html" 'src="/logo.webp"' 'src="/map/logo.webp"'
swap "$map/src/app/territory/territory-geojson.ts" "'/territories.geojson'" "'/map/territories.geojson'"
