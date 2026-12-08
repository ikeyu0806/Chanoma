#!/bin/zsh
# Build Ma in release mode, install it to /Applications and link the `ma` command.
set -e
cd "${0:A:h}/.."
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
flutter build macos --release
rm -rf /Applications/Ma.app
cp -R build/macos/Build/Products/Release/Ma.app /Applications/
if [[ -d /opt/homebrew/bin ]]; then
  bin_dir=/opt/homebrew/bin
else
  bin_dir=/usr/local/bin
fi
ln -sf "$PWD/bin/ma" "$bin_dir/ma"
echo "Installed /Applications/Ma.app"
echo "Linked $bin_dir/ma -> $PWD/bin/ma"
