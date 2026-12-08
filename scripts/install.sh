#!/bin/zsh
# Build Haiken in release mode, install it to /Applications and link the `haiken` and `ma` commands.
set -e
cd "${0:A:h}/.."
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
flutter build macos --release
rm -rf /Applications/Haiken.app
cp -R build/macos/Build/Products/Release/Haiken.app /Applications/
# The app used to be called Ma; move the old bundle to the Trash.
if [[ -d /Applications/Ma.app ]]; then
  osascript -e 'tell application "Finder" to delete POSIX file "/Applications/Ma.app"' >/dev/null \
    || echo "Warning: could not move /Applications/Ma.app to the Trash" >&2
fi
if [[ -d /opt/homebrew/bin ]]; then
  bin_dir=/opt/homebrew/bin
else
  bin_dir=/usr/local/bin
fi
ln -sf "$PWD/bin/haiken" "$bin_dir/haiken"
ln -sf "$PWD/bin/ma" "$bin_dir/ma"
echo "Installed /Applications/Haiken.app"
echo "Linked $bin_dir/haiken -> $PWD/bin/haiken"
echo "Linked $bin_dir/ma -> $PWD/bin/ma"
