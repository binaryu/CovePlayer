#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_ID="com.coveplayer.app"
BINARY_NAME="cove_player"

resolve_flutter() {
  if [ -n "${FLUTTER_BIN:-}" ] && [ -x "$FLUTTER_BIN" ]; then
    printf '%s\n' "$FLUTTER_BIN"
    return 0
  fi
  if command -v flutter >/dev/null 2>&1; then
    command -v flutter
    return 0
  fi
  for candidate in "$HOME/flutter/bin/flutter" "$HOME/snap/flutter/common/flutter/bin/flutter"; do
    if [ -x "$candidate" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  echo "Error: flutter not found in PATH or \$HOME/flutter/bin/flutter" >&2
  exit 1
}

get_version() {
  grep '^version:' "$REPO_ROOT/pubspec.yaml" | sed 's/version:[[:space:]]*//' | cut -d'+' -f1 | tr -d '[:space:]'
}

get_arch() {
  case "$(uname -m)" in
    x86_64) printf '%s\n' "x86_64" ;;
    aarch64|arm64) printf '%s\n' "arm64" ;;
    *) uname -m ;;
  esac
}

get_deb_arch() {
  case "$(uname -m)" in
    x86_64) printf '%s\n' "amd64" ;;
    aarch64|arm64) printf '%s\n' "arm64" ;;
    *) uname -m ;;
  esac
}

FLUTTER="$(resolve_flutter)"
VERSION="$(get_version)"
ARCH="$(get_arch)"
DEB_ARCH="$(get_deb_arch)"
SKIP_BUILD="${SKIP_BUILD:-0}"

if [ "$SKIP_BUILD" != "1" ]; then
  (cd "$REPO_ROOT" && "$FLUTTER" build linux --release)
fi

BUNDLE_DIR=""
for candidate in \
  "$REPO_ROOT/build/linux/x64/release/bundle" \
  "$REPO_ROOT/build/linux/arm64/release/bundle" \
  "$REPO_ROOT/build/linux/release/bundle"; do
  if [ -d "$candidate" ] && [ -x "$candidate/$BINARY_NAME" ]; then
    BUNDLE_DIR="$candidate"
    break
  fi
done

if [ -z "$BUNDLE_DIR" ]; then
  echo "Error: Linux release bundle not found after build." >&2
  exit 1
fi

DIST_DIR="$REPO_ROOT/dist"
STAGE_NAME="CovePlayer_linux_${VERSION}_${ARCH}"
STAGE_DIR="$DIST_DIR/$STAGE_NAME"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/bundle" "$STAGE_DIR/share/applications" "$STAGE_DIR/share/icons/hicolor/512x512/apps"

cp -a "$BUNDLE_DIR/." "$STAGE_DIR/bundle/"
cp "$REPO_ROOT/linux/packaging/$APP_ID.desktop" "$STAGE_DIR/share/applications/$APP_ID.desktop"
cp "$REPO_ROOT/assets/images/cove_icon_mint.png" "$STAGE_DIR/share/icons/hicolor/512x512/apps/$APP_ID.png"

cat <<'EOF' > "$STAGE_DIR/install.sh"
#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="${XDG_DATA_HOME:-$HOME/.local/share}/coveplayer"
BIN_DIR="$HOME/.local/bin"
APP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
ICON_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/512x512/apps"

rm -rf "$PREFIX"
mkdir -p "$PREFIX" "$BIN_DIR" "$APP_DIR" "$ICON_DIR"
cp -a "$ROOT/bundle/." "$PREFIX/"
ln -sf "$PREFIX/cove_player" "$BIN_DIR/cove_player"
cp "$ROOT/share/icons/hicolor/512x512/apps/com.coveplayer.app.png" "$ICON_DIR/com.coveplayer.app.png"
sed "s|^Exec=cove_player|Exec=$PREFIX/cove_player|" \
  "$ROOT/share/applications/com.coveplayer.app.desktop" > "$APP_DIR/com.coveplayer.app.desktop"
chmod +x "$PREFIX/cove_player" "$APP_DIR/com.coveplayer.app.desktop"
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$APP_DIR" >/dev/null 2>&1 || true
fi
echo "Installed CovePlayer to $PREFIX"
echo "Run: $BIN_DIR/cove_player"
EOF
chmod +x "$STAGE_DIR/install.sh"

cat <<'EOF' > "$STAGE_DIR/uninstall.sh"
#!/usr/bin/env bash
set -euo pipefail
PREFIX="${XDG_DATA_HOME:-$HOME/.local/share}/coveplayer"
BIN_DIR="$HOME/.local/bin"
APP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
ICON_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/512x512/apps"

rm -rf "$PREFIX" "$BIN_DIR/cove_player" \
  "$APP_DIR/com.coveplayer.app.desktop" \
  "$ICON_DIR/com.coveplayer.app.png"
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$APP_DIR" >/dev/null 2>&1 || true
fi
echo "Uninstalled CovePlayer."
EOF
chmod +x "$STAGE_DIR/uninstall.sh"

TARBALL="$DIST_DIR/${STAGE_NAME}.tar.gz"
rm -f "$TARBALL"
tar -C "$DIST_DIR" -czf "$TARBALL" "$STAGE_NAME"
echo "Created tarball: $TARBALL"

if command -v dpkg-deb >/dev/null 2>&1; then
  DEB_ROOT="$DIST_DIR/.deb_${STAGE_NAME}"
  rm -rf "$DEB_ROOT"
  mkdir -p "$DEB_ROOT/DEBIAN" \
    "$DEB_ROOT/opt/coveplayer" \
    "$DEB_ROOT/usr/bin" \
    "$DEB_ROOT/usr/share/applications" \
    "$DEB_ROOT/usr/share/icons/hicolor/512x512/apps"
  cp -a "$BUNDLE_DIR/." "$DEB_ROOT/opt/coveplayer/"
  ln -sf /opt/coveplayer/cove_player "$DEB_ROOT/usr/bin/cove_player"
  cp "$REPO_ROOT/linux/packaging/$APP_ID.desktop" "$DEB_ROOT/usr/share/applications/$APP_ID.desktop"
  cp "$REPO_ROOT/assets/images/cove_icon_mint.png" "$DEB_ROOT/usr/share/icons/hicolor/512x512/apps/$APP_ID.png"
  cat <<EOF > "$DEB_ROOT/DEBIAN/control"
Package: coveplayer
Version: ${VERSION}
Section: video
Priority: optional
Architecture: ${DEB_ARCH}
Depends: libgtk-3-0, libmpv2 | libmpv1, libsecret-1-0, libjsoncpp25 | libjsoncpp24, libwebkit2gtk-4.1-0
Maintainer: CovePlayer Contributors
Description: Emby, Jellyfin, and local media player for Linux desktop
EOF
  DEB_FILE="$DIST_DIR/${STAGE_NAME}.deb"
  rm -f "$DEB_FILE"
  dpkg-deb --build --root-owner-group "$DEB_ROOT" "$DEB_FILE"
  rm -rf "$DEB_ROOT"
  echo "Created deb package: $DEB_FILE"
fi
