#!/bin/zsh
# Build Chanoma in release mode, install it to /Applications and link the `chanoma` and `ma` commands.
set -e
cd "${0:A:h}/.."
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
flutter build macos --release
rm -rf /Applications/Chanoma.app
cp -R build/macos/Build/Products/Release/Chanoma.app /Applications/
# Earlier names of the app (Ma, then Haiken): move old bundles to the Trash
# and drop the old command link.
for old in /Applications/Ma.app /Applications/Haiken.app; do
  if [[ -d $old ]]; then
    osascript -e "tell application \"Finder\" to delete POSIX file \"$old\"" >/dev/null \
      || echo "Warning: could not move $old to the Trash" >&2
  fi
done
if [[ -d /opt/homebrew/bin ]]; then
  bin_dir=/opt/homebrew/bin
else
  bin_dir=/usr/local/bin
fi
ln -sf "$PWD/bin/chanoma" "$bin_dir/chanoma"
ln -sf "$PWD/bin/ma" "$bin_dir/ma"
[[ -L $bin_dir/haiken ]] && rm "$bin_dir/haiken"
echo "Installed /Applications/Chanoma.app"
echo "Linked $bin_dir/chanoma -> $PWD/bin/chanoma"
echo "Linked $bin_dir/ma -> $PWD/bin/ma"
