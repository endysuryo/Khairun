#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/Khairun.xcodeproj"
SCHEME="Khairun"
VERSION="${VERSION:-1.0.0}"
BUILD_DIR="$ROOT_DIR/build/ReleaseBuild"
DIST_DIR="$ROOT_DIR/dist"
APP_NAME="Khairun.app"
DMG_NAME="Khairun-${VERSION}.dmg"
DMG_PATH="$DIST_DIR/$DMG_NAME"
STAGING_DIR="$BUILD_DIR/dmg-staging"

echo "==> Membersihkan staging & dist lama..."
rm -rf "$BUILD_DIR" "$DMG_PATH"
mkdir -p "$BUILD_DIR" "$DIST_DIR" "$STAGING_DIR"

echo "==> Membangun Khairun (Release, Hardened Runtime ON)..."
xcodebuild \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration Release \
  -derivedDataPath "$BUILD_DIR/DerivedData" \
  ENABLE_HARDENED_RUNTIME=YES \
  build

BUILT_APP="$BUILD_DIR/DerivedData/Build/Products/Release/$APP_NAME"
if [[ ! -d "$BUILT_APP" ]]; then
  echo "Error: $BUILT_APP tidak ditemukan." >&2
  exit 1
fi

cp -R "$BUILT_APP" "$STAGING_DIR/$APP_NAME"

if [[ -n "${DEVELOPER_ID:-}" ]]; then
  echo "==> Menandatangani aplikasi dengan Developer ID: $DEVELOPER_ID..."
  codesign --deep --force --options runtime --timestamp \
    --entitlements "$ROOT_DIR/Khairun/Resources/Khairun.entitlements" \
    --sign "$DEVELOPER_ID" \
    "$STAGING_DIR/$APP_NAME"
  codesign --verify --deep --strict --verbose=2 "$STAGING_DIR/$APP_NAME"
else
  echo "==> DEVELOPER_ID tidak diset; melewati Developer ID signing (menggunakan ad-hoc build)."
fi

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  echo "==> Mengirim ke Apple Notary Service (profile: $NOTARY_PROFILE)..."
  NOTARY_ZIP="$BUILD_DIR/Khairun-notary.zip"
  ditto -c -k --keepParent "$STAGING_DIR/$APP_NAME" "$NOTARY_ZIP"
  xcrun notarytool submit "$NOTARY_ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$STAGING_DIR/$APP_NAME"
fi

echo "==> Membuat DMG: $DMG_PATH..."
if command -v create-dmg >/dev/null 2>&1; then
  create-dmg \
    --volname "Khairun" \
    --window-pos 200 120 \
    --window-size 600 400 \
    --icon-size 100 \
    --icon "$APP_NAME" 150 185 \
    --hide-extension "$APP_NAME" \
    --app-drop-link 450 185 \
    "$DMG_PATH" \
    "$STAGING_DIR/$APP_NAME"
else
  ln -s /Applications "$STAGING_DIR/Applications"
  hdiutil create \
    -volname "Khairun" \
    -srcfolder "$STAGING_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH"
fi

if [[ -n "${DEVELOPER_ID:-}" ]]; then
  codesign --force --timestamp --sign "$DEVELOPER_ID" "$DMG_PATH"
  if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG_PATH"
  fi
fi

echo "==> Memverifikasi DMG..."
hdiutil verify "$DMG_PATH"
echo "Selesai: $DMG_PATH"
