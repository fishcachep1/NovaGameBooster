#!/usr/bin/env bash
# build_shield.sh — FFVN Shield framework builder + IPA patcher
# Usage: ./Scripts/build_shield.sh /path/to/FreeFire.ipa
# Output: FFVNShield_patched.ipa (same dir as input)
#
# Requirements (macOS):
#   brew install ldid
#   brew install optool   (or: pip3 install optool)
#   Xcode Command Line Tools
#
# In GitHub Actions these are installed by the workflow automatically.

set -euo pipefail

INPUT_IPA="${1:-}"
if [[ -z "$INPUT_IPA" || ! -f "$INPUT_IPA" ]]; then
    echo "[Shield] ERROR: Provide path to FreeFire VN IPA as first argument."
    echo "         ./Scripts/build_shield.sh /path/to/FreeFire_VN.ipa"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SRC_DIR="$ROOT_DIR/Sources"
BUILD_DIR="$ROOT_DIR/build"
WORK_DIR="$BUILD_DIR/work"
FW_DIR="$BUILD_DIR/Shield.framework"
OUTPUT_IPA="$(dirname "$INPUT_IPA")/FFVNShield_patched.ipa"

echo ""
echo "╔══════════════════════════════════════╗"
echo "║   FFVN Shield — Build & Patch IPA   ║"
echo "╚══════════════════════════════════════╝"
echo ""

# ── Step 1: Clone fishhook if missing ────────────────────────────────────────
FISHHOOK_C="$SRC_DIR/fishhook.c"
if [[ ! -f "$FISHHOOK_C" ]]; then
    echo "[1/7] Fetching fishhook.c from GitHub..."
    curl -sSL \
      "https://raw.githubusercontent.com/facebook/fishhook/main/fishhook.c" \
      -o "$FISHHOOK_C"
else
    echo "[1/7] fishhook.c already present."
fi

# ── Step 2: Compile Shield.framework (arm64) ──────────────────────────────────
echo "[2/7] Compiling Shield.framework..."
rm -rf "$FW_DIR" "$WORK_DIR"
mkdir -p "$FW_DIR/Headers" "$WORK_DIR"

CLANG=$(xcrun -find clang)
SDK=$(xcrun --sdk iphoneos --show-sdk-path)

SOURCES=(
    "$SRC_DIR/fishhook.c"
    "$SRC_DIR/ShieldState.m"
    "$SRC_DIR/ShieldNSURLSwizzle.m"
    "$SRC_DIR/ShieldUI.m"
    "$SRC_DIR/ShieldMain.m"
)

OBJECTS=()
for SRC in "${SOURCES[@]}"; do
    OBJ="$WORK_DIR/$(basename "$SRC" | sed 's/\.[cm]$/.o/')"
    "$CLANG" \
        -arch arm64 \
        -isysroot "$SDK" \
        -miphoneos-version-min=15.0 \
        -fobjc-arc \
        -O2 \
        -fvisibility=hidden \
        -I"$SRC_DIR" \
        -c "$SRC" -o "$OBJ"
    OBJECTS+=("$OBJ")
done

# Link dylib
"$CLANG" \
    -arch arm64 \
    -isysroot "$SDK" \
    -miphoneos-version-min=15.0 \
    -dynamiclib \
    -install_name "@rpath/Shield.framework/Shield" \
    -framework Foundation \
    -framework UIKit \
    -fobjc-arc \
    -o "$FW_DIR/Shield" \
    "${OBJECTS[@]}"

# Copy headers
cp "$SRC_DIR/ShieldState.h" "$FW_DIR/Headers/"
cp "$SRC_DIR/ShieldUI.h"    "$FW_DIR/Headers/"

echo "[2/7] Framework compiled: $FW_DIR/Shield"

# ── Step 3: Extract IPA ───────────────────────────────────────────────────────
echo "[3/7] Extracting IPA..."
EXTRACT_DIR="$BUILD_DIR/extracted"
rm -rf "$EXTRACT_DIR"
mkdir -p "$EXTRACT_DIR"
unzip -q "$INPUT_IPA" -d "$EXTRACT_DIR"

APP_PATH=$(find "$EXTRACT_DIR/Payload" -name "*.app" -maxdepth 1 | head -1)
if [[ -z "$APP_PATH" ]]; then
    echo "[Shield] ERROR: No .app found in IPA Payload."
    exit 1
fi
echo "[3/7] App: $(basename "$APP_PATH")"

# ── Step 4: Inject framework ──────────────────────────────────────────────────
echo "[4/7] Injecting Shield.framework..."
FW_DEST="$APP_PATH/Frameworks/Shield.framework"
mkdir -p "$APP_PATH/Frameworks"
cp -r "$FW_DIR" "$FW_DEST"

# Find main binary
BINARY_NAME=$(defaults read "$APP_PATH/Info" CFBundleExecutable 2>/dev/null || \
    /usr/libexec/PlistBuddy -c "Print CFBundleExecutable" "$APP_PATH/Info.plist")
BINARY="$APP_PATH/$BINARY_NAME"
echo "[4/7] Binary: $BINARY_NAME"

# Add LC_LOAD_DYLIB via optool
if command -v optool &>/dev/null; then
    optool install \
        -c load \
        -p "@rpath/Shield.framework/Shield" \
        -t "$BINARY"
else
    # Fallback: insert_dylib if optool not found
    if command -v insert_dylib &>/dev/null; then
        insert_dylib --strip-codesig --inplace \
            "@rpath/Shield.framework/Shield" "$BINARY"
    else
        echo "[Shield] ERROR: optool not found. Install: brew install optool"
        exit 1
    fi
fi
echo "[4/7] LC_LOAD_DYLIB injected."

# ── Step 5: Add @rpath if missing ────────────────────────────────────────────
echo "[5/7] Ensuring @rpath/Frameworks is present..."
# optool handles this; just verify
install_name_tool -add_rpath "@executable_path/Frameworks" "$BINARY" 2>/dev/null || true

# ── Step 6: Ad-hoc sign ───────────────────────────────────────────────────────
echo "[6/7] Signing (ad-hoc / ldid)..."
if command -v ldid &>/dev/null; then
    ldid -S "$FW_DEST/Shield"
    ldid -S "$BINARY"
elif command -v codesign &>/dev/null; then
    codesign --force --sign - "$FW_DEST/Shield"
    codesign --force --sign - "$APP_PATH"
else
    echo "[Shield] WARNING: No signing tool found. Install ldid: brew install ldid"
fi

# ── Step 7: Repack IPA ────────────────────────────────────────────────────────
echo "[7/7] Repacking IPA..."
cd "$EXTRACT_DIR"
zip -qr "$OUTPUT_IPA" Payload/
cd - > /dev/null

echo ""
echo "✅ Done."
echo "   Output: $OUTPUT_IPA"
echo ""
echo "   Install via:"
echo "   • Sideloadly: drag the IPA onto the app"
echo "   • AltStore:   import IPA → install"
echo "   • Esign:      import & sign with your dev cert"
echo ""
echo "   In-game: load FF VN normally."
echo "   Panel:   tap screen with 3 fingers × 3 times."
echo "   Drag panel to reposition."
