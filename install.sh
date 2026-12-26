#!/bin/sh
# Installs the latest Studio for the Mac from the public builds repository.
#
#   curl -fsSL https://raw.githubusercontent.com/4yci/studio-releases/main/install.sh | sh
#
# A download made by curl carries no quarantine flag, so macOS opens the app without the
# "cannot be opened" warning that a browser download of the un-notarized DMG gets.
# STUDIO_INSTALL_DIR overrides the folder (default /Applications, else ~/Applications).
set -eu

feed="https://github.com/4yci/studio-releases/releases/latest/download/latest.json"

fail() { printf 'Studio was not installed: %s\n' "$1" >&2; exit 1; }

[ "$(uname -s)" = Darwin ] || fail "this installer is for macOS."
[ "$(uname -m)" = arm64 ] || fail "Studio needs a Mac with Apple silicon (M1 or later)."
major=$(sw_vers -productVersion | cut -d. -f1)
[ "$major" -ge 14 ] || fail "Studio needs macOS 14 Sonoma or later (this Mac has $(sw_vers -productVersion))."

if [ -n "${STUDIO_INSTALL_DIR:-}" ]; then
  dest=$STUDIO_INSTALL_DIR
elif [ -w /Applications ]; then
  dest=/Applications
else
  dest=$HOME/Applications
fi
mkdir -p "$dest"

if [ -e "$dest/Studio.app" ] && pgrep -xq Studio; then
  fail "Studio is open. Quit it (Cmd-Q) and run this again."
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM

printf 'Finding the latest release...\n'
curl -fsSL "$feed" -o "$work/latest.json" || fail "could not reach GitHub."
version=$(plutil -extract version raw -o - "$work/latest.json" 2>/dev/null) &&
  url=$(plutil -extract platforms.darwin-aarch64.url raw -o - "$work/latest.json" 2>/dev/null) ||
  fail "the release feed could not be read."
case $url in
  https://github.com/4yci/studio-releases/releases/download/*) ;;
  *) fail "the release feed points somewhere unexpected." ;;
esac

printf 'Downloading Studio %s...\n' "$version"
curl -fL --progress-bar "$url" -o "$work/studio.tar.gz" || fail "the download failed."
mkdir "$work/app"
tar -xzf "$work/studio.tar.gz" -C "$work/app" || fail "the download is damaged."
[ -d "$work/app/Studio.app" ] || fail "the download does not contain Studio.app."
codesign --verify --deep --strict "$work/app/Studio.app" 2>/dev/null ||
  fail "the app's signature does not check out."
xattr -dr com.apple.quarantine "$work/app/Studio.app" 2>/dev/null || true

if [ -e "$dest/Studio.app" ]; then
  mv "$dest/Studio.app" "$work/old-Studio.app" || fail "could not replace $dest/Studio.app."
fi
ditto "$work/app/Studio.app" "$dest/Studio.app" || {
  [ -e "$work/old-Studio.app" ] && mv "$work/old-Studio.app" "$dest/Studio.app"
  fail "could not copy Studio into $dest."
}

printf 'Studio %s is installed in %s. Opening it...\n' "$version" "$dest"
[ -n "${STUDIO_NO_OPEN:-}" ] || open "$dest/Studio.app"
