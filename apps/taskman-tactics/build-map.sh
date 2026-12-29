#!/bin/bash
# Builds the public map (tt-map) against your own admin site. Used by the Render static site.
set -euo pipefail
: "${ADMIN_URL:?Set ADMIN_URL to the admin site address, e.g. https://memebeams-dev.onrender.com}"
REF="${TT_MAP_REF:-b2a1ac71cb88412e7f81e2ba72c28f13f2e4ec8a}"
rm -rf map-src map-dist
git init -q map-src && cd map-src
git fetch -q --depth 1 https://github.com/taskman-tactics/tt-map "$REF" && git checkout -q FETCH_HEAD
f=src/environments/environment.production.ts
sed -i "s#apiBaseUrl: '[^']*'#apiBaseUrl: '${ADMIN_URL%/}/api'#" "$f"
grep -q "${ADMIN_URL%/}/api" "$f"
npx --yes bun@1.4.3 install --frozen-lockfile
npx --yes bun@1.4.3 run build
mv dist/tt-map/browser ../map-dist
