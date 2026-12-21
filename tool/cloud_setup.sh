#!/usr/bin/env bash
# Installs the pinned Flutter on Linux. Paste it as the setup script of a Claude Code cloud environment, or run it by hand.
# Needs storage.googleapis.com and pub.dev. FLUTTER_HOME changes the folder.
set -euo pipefail

version=3.50.3
sha256=2e33e549e2dc61593bad95296ca55da2bae072c2d84e9c010d80a982037364ce
home="${FLUTTER_HOME:-/opt/flutter}"

if [[ ! -x "$home/bin/flutter" ]]; then
  archive="$(mktemp -d)/flutter.tar.xz"
  curl -fsSL --retry 3 -o "$archive" \
    "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${version}-stable.tar.xz"
  echo "$sha256  $archive" | sha256sum --check --quiet
  mkdir -p "$home"
  tar -xJf "$archive" -C "$home" --strip-components=1
  rm -r "$(dirname "$archive")"
fi

# The archive belongs to another user than the one who runs Flutter; Git refuses such a folder without this.
git config --global --get-all safe.directory | grep -qxF "$home" || git config --global --add safe.directory "$home"
if [[ -w /usr/local/bin ]]; then
  ln -sf "$home/bin/flutter" /usr/local/bin/flutter
  ln -sf "$home/bin/dart" /usr/local/bin/dart
fi
"$home/bin/flutter" config --no-analytics >/dev/null
"$home/bin/flutter" --version
