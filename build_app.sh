#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
APP_NAME="VFDecrypt Asset Extractor"
EXECUTABLE_NAME="VFDecryptAssetExtractor"
DIST_DIR="${SCRIPT_DIR}/dist"
APP_DIR="${DIST_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
LOCAL_CACHE_DIR="${SCRIPT_DIR}/.swiftpm-cache"
LOCAL_MODULE_CACHE_DIR="${SCRIPT_DIR}/.module-cache"
LOCAL_TMP_DIR="${SCRIPT_DIR}/.tmp"
VFDECRYPT_SOURCE="${SCRIPT_DIR}/Helpers/vfdecrypt.c"
VFDECRYPT_BUILD_DIR="${SCRIPT_DIR}/.build/vfdecrypt"
VFDECRYPT_BINARY="${VFDECRYPT_BUILD_DIR}/vfdecrypt"
HELPER_SCRIPT=""

mkdir -p "$LOCAL_CACHE_DIR" "$LOCAL_MODULE_CACHE_DIR" "$LOCAL_TMP_DIR"
export TMPDIR="${LOCAL_TMP_DIR}/"

for candidate in \
    "${SCRIPT_DIR}/vfdecrypt_extract_assets.sh" \
    "${SCRIPT_DIR}/../vfdecrypt_extract_assets.sh"
do
    if [[ -x "$candidate" ]]; then
        HELPER_SCRIPT=$candidate
        break
    fi
done

if [[ -z "$HELPER_SCRIPT" ]]; then
    echo "error: vfdecrypt_extract_assets.sh was not found beside the app project or in ../" >&2
    exit 1
fi

OPENSSL_PREFIX=${OPENSSL_PREFIX:-}
for candidate in \
    "${OPENSSL_PREFIX:-}" \
    /opt/homebrew/opt/openssl@3 \
    /opt/homebrew/opt/openssl@1.1 \
    /usr/local/opt/openssl@3 \
    /usr/local/opt/openssl@1.1
do
    if [[ -n "$candidate" && -f "${candidate}/include/openssl/aes.h" && -d "${candidate}/lib" ]]; then
        OPENSSL_PREFIX=$candidate
        break
    fi
done

if [[ -z "$OPENSSL_PREFIX" ]]; then
    echo "error: OpenSSL headers were not found. Install openssl with Homebrew, then rerun this script." >&2
    exit 1
fi

mkdir -p "$VFDECRYPT_BUILD_DIR"

if [[ -f "${OPENSSL_PREFIX}/lib/libcrypto.a" ]]; then
    CRYPTO_LINK="${OPENSSL_PREFIX}/lib/libcrypto.a"
else
    CRYPTO_LINK="-L${OPENSSL_PREFIX}/lib -lcrypto"
fi

cc -DMAC_OSX \
    -Wno-deprecated-declarations \
    -I"${OPENSSL_PREFIX}/include" \
    "$VFDECRYPT_SOURCE" \
    $CRYPTO_LINK \
    -o "$VFDECRYPT_BINARY"

CLANG_MODULE_CACHE_PATH="$LOCAL_MODULE_CACHE_DIR" \
SWIFT_MODULE_CACHE_PATH="$LOCAL_MODULE_CACHE_DIR" \
swift build -c release \
    --package-path "$SCRIPT_DIR" \
    --cache-path "$LOCAL_CACHE_DIR"

mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "${SCRIPT_DIR}/.build/release/${EXECUTABLE_NAME}" "${MACOS_DIR}/${EXECUTABLE_NAME}"
cp "$HELPER_SCRIPT" "${RESOURCES_DIR}/vfdecrypt_extract_assets.sh"
cp "$VFDECRYPT_BINARY" "${RESOURCES_DIR}/vfdecrypt"
cp "${SCRIPT_DIR}/Resources/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
chmod +x "${MACOS_DIR}/${EXECUTABLE_NAME}" "${RESOURCES_DIR}/vfdecrypt_extract_assets.sh" "${RESOURCES_DIR}/vfdecrypt"

{
    printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>'
    printf '%s\n' '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">'
    printf '%s\n' '<plist version="1.0">'
    printf '%s\n' '<dict>'
    printf '%s\n' '    <key>CFBundleDevelopmentRegion</key>'
    printf '%s\n' '    <string>en</string>'
    printf '%s\n' '    <key>CFBundleExecutable</key>'
    printf '    <string>%s</string>\n' "$EXECUTABLE_NAME"
    printf '%s\n' '    <key>CFBundleIdentifier</key>'
    printf '%s\n' '    <string>local.oldos.vfdecrypt-asset-extractor</string>'
    printf '%s\n' '    <key>CFBundleInfoDictionaryVersion</key>'
    printf '%s\n' '    <string>6.0</string>'
    printf '%s\n' '    <key>CFBundleIconFile</key>'
    printf '%s\n' '    <string>AppIcon.icns</string>'
    printf '%s\n' '    <key>CFBundleIconName</key>'
    printf '%s\n' '    <string>AppIcon</string>'
    printf '%s\n' '    <key>CFBundleName</key>'
    printf '    <string>%s</string>\n' "$APP_NAME"
    printf '%s\n' '    <key>CFBundlePackageType</key>'
    printf '%s\n' '    <string>APPL</string>'
    printf '%s\n' '    <key>CFBundleShortVersionString</key>'
    printf '%s\n' '    <string>1.0.1</string>'
    printf '%s\n' '    <key>CFBundleVersion</key>'
    printf '%s\n' '    <string>2</string>'
    printf '%s\n' '    <key>LSMinimumSystemVersion</key>'
    printf '%s\n' '    <string>13.0</string>'
    printf '%s\n' '    <key>NSHighResolutionCapable</key>'
    printf '%s\n' '    <true/>'
    printf '%s\n' '</dict>'
    printf '%s\n' '</plist>'
} > "${CONTENTS_DIR}/Info.plist"

echo "Built app: ${APP_DIR}"
