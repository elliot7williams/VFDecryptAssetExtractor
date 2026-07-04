#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
  cat <<'USAGE'
Usage:
  vfdecrypt_extract_assets.sh --dmg <encrypted.dmg> [options]

Options:
  --dmg <path>           Encrypted DMG to decrypt and inspect.
  --key <hex>            vfdecrypt key. If omitted, the tool prompts for it.
  --key-file <path>      Read the vfdecrypt key from a file.
  --out <dir>            Output directory. Default: ./<dmg-name>-extracted
  --decrypted <path>     Path for the decrypted DMG.
                         Default: <out>/<dmg-name>.decrypted.dmg
  --source <path>        Relative path inside the mounted DMG to scan.
                         Default: scan the mounted DMG root.
  --copy-all             Copy the full mounted filesystem instead of assets only.
  --no-copy              Decrypt and mount only; do not copy files.
  --remove-decrypted     Delete the decrypted DMG after extraction succeeds.
  --keep-mounted         Leave the decrypted DMG mounted when the command exits.
  --help                 Show this help.

Environment:
  VFDECRYPT=/path/to/vfdecrypt
    Use a vfdecrypt binary outside PATH.

Examples:
  ./tools/vfdecrypt_extract_assets.sh --dmg ~/Downloads/rootfs.dmg
  ./tools/vfdecrypt_extract_assets.sh --dmg ~/Downloads/rootfs.dmg --key '<hex-key>' --out ~/Downloads/rootfs-assets
  VFDECRYPT=~/bin/vfdecrypt ./tools/vfdecrypt_extract_assets.sh --dmg ~/Downloads/rootfs.dmg
USAGE
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

info() {
  printf '%s\n' "$*"
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

mount_point_from_plist() {
  local plist=$1
  local idx

  for idx in $(seq 0 40); do
    /usr/libexec/PlistBuddy -c "Print :system-entities:${idx}:mount-point" "$plist" 2>/dev/null && return 0
  done

  return 1
}

DMG=""
KEY=""
KEY_FILE=""
OUT_DIR=""
DECRYPTED_DMG=""
SOURCE_PATH=""
COPY_MODE="assets"
REMOVE_DECRYPTED=0
KEEP_MOUNTED=0
MOUNT_POINT=""
ATTACH_PLIST=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dmg)
      [[ $# -ge 2 ]] || die "--dmg requires a path"
      DMG=$2
      shift 2
      ;;
    --key)
      [[ $# -ge 2 ]] || die "--key requires a hex key"
      KEY=$2
      shift 2
      ;;
    --key-file)
      [[ $# -ge 2 ]] || die "--key-file requires a path"
      KEY_FILE=$2
      shift 2
      ;;
    --out)
      [[ $# -ge 2 ]] || die "--out requires a directory"
      OUT_DIR=$2
      shift 2
      ;;
    --decrypted)
      [[ $# -ge 2 ]] || die "--decrypted requires a path"
      DECRYPTED_DMG=$2
      shift 2
      ;;
    --source)
      [[ $# -ge 2 ]] || die "--source requires a relative path"
      SOURCE_PATH=${2#/}
      shift 2
      ;;
    --copy-all)
      COPY_MODE="all"
      shift
      ;;
    --no-copy)
      COPY_MODE="none"
      shift
      ;;
    --remove-decrypted)
      REMOVE_DECRYPTED=1
      shift
      ;;
    --keep-mounted)
      KEEP_MOUNTED=1
      shift
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      die "unknown option: $1"
      ;;
  esac
done

[[ -n "$DMG" ]] || {
  usage
  exit 2
}

[[ -f "$DMG" ]] || die "DMG not found: $DMG"
require_command hdiutil
require_command ditto
require_command find
require_command cp
[[ -x /usr/libexec/PlistBuddy ]] || die "PlistBuddy not found at /usr/libexec/PlistBuddy"

DMG_BASENAME=$(basename "$DMG")
DMG_STEM=${DMG_BASENAME%.dmg}

if [[ -z "$OUT_DIR" ]]; then
  OUT_DIR="${PWD}/${DMG_STEM}-extracted"
fi

mkdir -p "$OUT_DIR"

if [[ -z "$DECRYPTED_DMG" ]]; then
  DECRYPTED_DMG="${OUT_DIR}/${DMG_STEM}.decrypted.dmg"
fi

cleanup() {
  if [[ -n "${MOUNT_POINT:-}" && "$KEEP_MOUNTED" -eq 0 ]]; then
    hdiutil detach "$MOUNT_POINT" >/dev/null 2>&1 || true
  fi

  if [[ -n "${ATTACH_PLIST:-}" && -f "$ATTACH_PLIST" ]]; then
    rm -f "$ATTACH_PLIST"
  fi
}
trap cleanup EXIT

if [[ -s "$DECRYPTED_DMG" ]]; then
  info "Using existing decrypted image: $DECRYPTED_DMG"
else
  SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
  BUNDLED_VFDECRYPT="${SCRIPT_DIR}/vfdecrypt"
  if [[ -n "${VFDECRYPT:-}" ]]; then
    VFDECRYPT_BIN=$VFDECRYPT
  elif [[ -x "$BUNDLED_VFDECRYPT" ]]; then
    VFDECRYPT_BIN=$BUNDLED_VFDECRYPT
  else
    VFDECRYPT_BIN=vfdecrypt
  fi

  command -v "$VFDECRYPT_BIN" >/dev/null 2>&1 || die "vfdecrypt was not found. Choose a vfdecrypt binary, install it on PATH, or rebuild this app with the bundled helper."

  if [[ -z "$KEY" ]]; then
    if [[ -n "$KEY_FILE" ]]; then
      [[ -f "$KEY_FILE" ]] || die "key file not found: $KEY_FILE"
      KEY=$(tr -d '[:space:]' < "$KEY_FILE")
    fi
  fi

  if [[ -z "$KEY" ]]; then
    printf 'vfdecrypt key: ' >&2
    IFS= read -r -s KEY
    printf '\n' >&2
  fi

  [[ -n "$KEY" ]] || die "empty vfdecrypt key"
  [[ "$KEY" =~ ^[0-9a-fA-F]+$ ]] || die "key must be hexadecimal"

  mkdir -p "$(dirname "$DECRYPTED_DMG")"
  info "Decrypting DMG..."
  "$VFDECRYPT_BIN" -i "$DMG" -k "$KEY" -o "$DECRYPTED_DMG"
fi

ATTACH_PLIST=$(mktemp "${OUT_DIR}/.vfdecrypt-attach.XXXXXX.plist")
info "Mounting decrypted DMG read-only..."
hdiutil attach -readonly -nobrowse -plist "$DECRYPTED_DMG" > "$ATTACH_PLIST"
MOUNT_POINT=$(mount_point_from_plist "$ATTACH_PLIST" || true)
[[ -n "$MOUNT_POINT" ]] || die "could not find a mount point in hdiutil output"

SCAN_ROOT="$MOUNT_POINT"
if [[ -n "$SOURCE_PATH" ]]; then
  SCAN_ROOT="${MOUNT_POINT}/${SOURCE_PATH}"
fi
[[ -e "$SCAN_ROOT" ]] || die "source path was not found inside mounted DMG: /$SOURCE_PATH"

case "$COPY_MODE" in
  none)
    info "Mounted at: $MOUNT_POINT"
    info "Skipping copy because --no-copy was passed."
    ;;
  all)
    DEST="${OUT_DIR}/filesystem"
    mkdir -p "$DEST"
    info "Copying full filesystem to: $DEST"
    ditto "$SCAN_ROOT" "$DEST"
    ;;
  assets)
    DEST="${OUT_DIR}/assets"
    mkdir -p "$DEST"
    info "Extracting asset-like files to: $DEST"

    while IFS= read -r -d '' rel_path; do
      rel_path=${rel_path#./}
      mkdir -p "$(dirname "${DEST}/${rel_path}")"
      cp -p "${SCAN_ROOT}/${rel_path}" "${DEST}/${rel_path}" 2>/dev/null || true
    done < <(
      cd "$SCAN_ROOT"
      find . -type f \( \
        -iname '*.png' -o \
        -iname '*.jpg' -o \
        -iname '*.jpeg' -o \
        -iname '*.gif' -o \
        -iname '*.tif' -o \
        -iname '*.tiff' -o \
        -iname '*.icns' -o \
        -iname '*.pdf' -o \
        -iname '*.car' -o \
        -iname '*.artwork' -o \
        -iname '*.plist' -o \
        -iname '*.strings' -o \
        -iname '*.caf' -o \
        -iname '*.aif' -o \
        -iname '*.aiff' -o \
        -iname '*.m4a' -o \
        -iname '*.mp3' -o \
        -iname '*.wav' \
      \) -print0
    )

    ASSET_COUNT=$(find "$DEST" -type f | wc -l | tr -d '[:space:]')
    info "Extracted ${ASSET_COUNT} files."
    ;;
esac

if [[ "$REMOVE_DECRYPTED" -eq 1 ]]; then
  info "Removing decrypted DMG: $DECRYPTED_DMG"
  rm -f "$DECRYPTED_DMG"
else
  info "Decrypted DMG kept at: $DECRYPTED_DMG"
fi

if [[ "$KEEP_MOUNTED" -eq 1 ]]; then
  info "Mounted at: $MOUNT_POINT"
else
  info "Detaching mount..."
fi

info "Done."
