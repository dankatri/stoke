#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${VERSION:-0.1.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
SIGN_IDENTITY="${CODESIGN_IDENTITY:--}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"
CREATE_DMG="${CREATE_DMG:-1}"
CREATE_ZIP="${CREATE_ZIP:-1}"

DIST_DIR="$ROOT_DIR/dist"
APP_NAME="Stoke USB"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
FRAMEWORKS_DIR="$CONTENTS/Frameworks"
RESOURCES_DIR="$CONTENTS/Resources"

echo "==> Building StokeUSB ($VERSION) for arm64..."
cd "$ROOT_DIR"
swift build -c release --arch arm64

BIN_PATH="$(swift build -c release --arch arm64 --show-bin-path)/StokeUSB"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "Error: Built binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "==> Generating AppIcon.icns..."
swift "$ROOT_DIR/scripts/generate-icon.swift" "$ROOT_DIR/Resources"

echo "==> Assembling ${APP_NAME}.app..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$FRAMEWORKS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/StokeUSB"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
sed -e "s/__VERSION__/${VERSION}/g" -e "s/__BUILD__/${BUILD_NUMBER}/g" \
    "$ROOT_DIR/Resources/Info.plist" > "$CONTENTS/Info.plist"
printf 'APPL????' > "$CONTENTS/PkgInfo"

echo "==> Bundling libmtp & libusb dylibs..."
bundle_dylib() {
    local src="$1"
    local real_src
    real_src="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$src")"
    local base
    base="$(basename "$real_src")"
    local dest="$FRAMEWORKS_DIR/$base"

    if [[ -f "$dest" ]]; then
        return
    fi

    cp "$real_src" "$dest"
    chmod 755 "$dest"
    install_name_tool -id "@rpath/$base" "$dest"

    # Recursively bundle any non-system dependencies (e.g. Homebrew libusb)
    local dep dep_real dep_base
    while IFS= read -r dep; do
        [[ -z "$dep" ]] && continue
        case "$dep" in
            /usr/lib/*|/System/Library/*|@*) continue ;;
        esac
        dep_real="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$dep")"
        dep_base="$(basename "$dep_real")"
        bundle_dylib "$dep_real"
        install_name_tool -change "$dep" "@loader_path/$dep_base" "$dest"
    done < <(otool -L "$dest" | tail -n +2 | awk '{print $1}')
}

# Add @executable_path/../Frameworks rpath to the main binary
install_name_tool -add_rpath "@executable_path/../Frameworks" "$MACOS_DIR/StokeUSB" 2>/dev/null || true

while IFS= read -r main_dep; do
    [[ -z "$main_dep" ]] && continue
    case "$main_dep" in
        /usr/lib/*|/System/Library/*|@*) continue ;;
    esac
    main_dep_real="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$main_dep")"
    main_dep_base="$(basename "$main_dep_real")"
    bundle_dylib "$main_dep_real"
    install_name_tool -change "$main_dep" "@rpath/$main_dep_base" "$MACOS_DIR/StokeUSB"
done < <(otool -L "$MACOS_DIR/StokeUSB" | tail -n +2 | awk '{print $1}')

echo "==> Code signing bundle (identity: ${SIGN_IDENTITY})..."
DYLIB_SIGN_ARGS=(--force --sign "$SIGN_IDENTITY")
APP_SIGN_ARGS=(--force --sign "$SIGN_IDENTITY" --entitlements "$ROOT_DIR/Resources/StokeUSB.entitlements")
if [[ "$SIGN_IDENTITY" != "-" ]]; then
    DYLIB_SIGN_ARGS+=(--options runtime --timestamp)
    APP_SIGN_ARGS+=(--options runtime --timestamp)
else
    DYLIB_SIGN_ARGS+=(--timestamp=none)
    APP_SIGN_ARGS+=(--timestamp=none)
fi

for dylib in "$FRAMEWORKS_DIR"/*.dylib; do
    [[ -e "$dylib" ]] || continue
    codesign "${DYLIB_SIGN_ARGS[@]}" "$dylib"
done

codesign "${APP_SIGN_ARGS[@]}" "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "==> Verifying bundled dependencies (no external /opt/homebrew or /usr/local links)..."
for bin in "$MACOS_DIR/StokeUSB" "$FRAMEWORKS_DIR"/*.dylib; do
    [[ -e "$bin" ]] || continue
    if otool -L "$bin" | tail -n +2 | awk '{print $1}' | grep -E '^(/opt/homebrew|/usr/local)' >/dev/null; then
        echo "Error: External non-system dylib reference found in $bin:" >&2
        otool -L "$bin" >&2
        exit 1
    fi
done
otool -L "$MACOS_DIR/StokeUSB"
otool -L "$FRAMEWORKS_DIR"/*.dylib

if [[ -n "$NOTARY_PROFILE" ]]; then
    echo "==> Notarizing Stoke USB.app with profile '${NOTARY_PROFILE}'..."
    NOTARY_ZIP="$DIST_DIR/.notary-app.zip"
    rm -f "$NOTARY_ZIP"
    ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$NOTARY_ZIP"
    xcrun notarytool submit "$NOTARY_ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
    rm -f "$NOTARY_ZIP"
    xcrun stapler staple "$APP_BUNDLE"
    xcrun stapler validate "$APP_BUNDLE"
fi

if [[ "$CREATE_ZIP" == "1" ]]; then
    ZIP_PATH="$DIST_DIR/Stoke-USB-${VERSION}-arm64.zip"
    rm -f "$ZIP_PATH"
    ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"
    echo "==> Created $ZIP_PATH"
fi

if [[ "$CREATE_DMG" == "1" ]]; then
    DMG_PATH="$DIST_DIR/Stoke-USB-${VERSION}-arm64.dmg"
    STAGE_DIR="$(mktemp -d)"
    trap 'rm -rf "$STAGE_DIR"' EXIT
    cp -R "$APP_BUNDLE" "$STAGE_DIR/"
    ln -s /Applications "$STAGE_DIR/Applications"
    rm -f "$DMG_PATH"
    hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE_DIR" -ov -format UDZO "$DMG_PATH" >/dev/null
    if [[ "$SIGN_IDENTITY" != "-" ]]; then
        codesign --force --sign "$SIGN_IDENTITY" --timestamp "$DMG_PATH"
    fi
    if [[ -n "$NOTARY_PROFILE" ]]; then
        echo "==> Notarizing DMG..."
        xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
        xcrun stapler staple "$DMG_PATH"
        xcrun stapler validate "$DMG_PATH"
    fi
    echo "==> Created $DMG_PATH"
fi

echo "==> Done! App bundle ready at: $APP_BUNDLE"
