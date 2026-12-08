#!/bin/zsh
# Publish site/public as the Cloudflare Workers static site "chanoma"
# (https://chanoma.trace-effect.workers.dev). Run scripts/release.sh first.
# The first time on a new Mac, log in with: npx wrangler login
set -euo pipefail
cd "${0:A:h}/../site"
[[ -f public/download/Chanoma.zip ]] || { echo "Run scripts/release.sh first." >&2; exit 1; }
npx --yes wrangler@4 deploy
