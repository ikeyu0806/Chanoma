#!/bin/zsh
# Build a release of Chanoma for the website: site/public/download/Chanoma.zip,
# its SHA-256, the install script and the icon.
#
#   scripts/release.sh            # then: scripts/deploy_site.sh
#
# SITE_URL is the public address the install script downloads from.
set -euo pipefail
cd "${0:A:h}/.."
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
SITE_URL="${SITE_URL:-https://chanoma.trace-effect.workers.dev}"
public=site/public

flutter build macos --release
app=build/macos/Build/Products/Release/Chanoma.app

mkdir -p "$public/download"
rm -f "$public/download/Chanoma.zip"
ditto -c -k --sequesterRsrc --keepParent "$app" "$public/download/Chanoma.zip"

# Cloudflare static assets are limited to 25 MiB per file.
size=$(stat -f %z "$public/download/Chanoma.zip")
if (( size > 25 * 1024 * 1024 )); then
  echo "Chanoma.zip is $size bytes, over the 25 MiB Cloudflare Pages limit." >&2
  exit 1
fi
(cd "$public/download" && shasum -a 256 Chanoma.zip > Chanoma.zip.sha256)

sed "s#@SITE_URL@#$SITE_URL#g" site/install.sh.in > "$public/install.sh"
cp macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_512.png "$public/icon.png"
cp macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_64.png "$public/favicon.png"

version=$(sed -n 's/^version: \([^+]*\).*/\1/p' pubspec.yaml)
cat > "$public/download/version.json" <<EOF
{ "version": "$version", "commit": "$(git rev-parse --short HEAD)", "size": $size }
EOF

echo "Release $version ($(git rev-parse --short HEAD)): $(( size / 1024 / 1024 )) MiB"
echo "Files are in $public. Deploy with scripts/deploy_site.sh"
