#!/usr/bin/env bash
# build_shield.sh — FFVN Shield v2 · iOS 18 · arm64 · A12
# Usage: ./Scripts/build_shield.sh /path/to/FreeFire_VN.ipa
# Output: FFVNShield_patched.ipa (cùng thư mục với input)
#
# Requirements:
#   brew install ldid
#   optool hoặc insert_dylib (CI tự cài — xem build.yml)
#   Xcode Command Line Tools

set -euo pipefail

INPUT_IPA="${1:-}"
if [[ -z "$INPUT_IPA" || ! -f "$INPUT_IPA" ]]; then
    echo "[Shield] ERROR: Thiếu đường dẫn IPA."
    echo "         ./Scripts/build_shield.sh /path/to/FreeFire_VN.ipa"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SRC_DIR="$ROOT_DIR/Sources"
BUILD_DIR="$ROOT_DIR/build"
WORK_DIR="$BUILD_DIR/work"

# ── Framework rename: giả MetalPerformanceShadersGraph để bypass whitelist ───
FW_REAL_NAME="MetalPerformanceShadersGraph"
FW_DIR="$BUILD_DIR/${FW_REAL_NAME}.framework"
OUTPUT_IPA="$(dirname "$INPUT_IPA")/FFVNShield_patched.ipa"

echo ""
echo "╔══════════════════════════════════════════════╗"
echo "║   FFVN Shield v2 — iOS 18 · arm64 · A12     ║"
echo "╚══════════════════════════════════════════════╝"
echo ""

# ── [1/7] fishhook.c ─────────────────────────────────────────────────────────
FISHHOOK_C="$SRC_DIR/fishhook.c"
if [[ ! -f "$FISHHOOK_C" ]]; then
    echo "[1/7] Fetching fishhook.c..."
    curl -sSL \
      "https://raw.githubusercontent.com/facebook/fishhook/main/fishhook.c" \
      -o "$FISHHOOK_C"
else
    echo "[1/7] fishhook.c already present."
fi

# ── [2/7] Compile framework ───────────────────────────────────────────────────
echo "[2/7] Compiling ${FW_REAL_NAME}.framework (arm64)..."
rm -rf "$FW_DIR" "$WORK_DIR"
mkdir -p "$FW_DIR/Headers" "$WORK_DIR"

CLANG=$(xcrun -find clang)
SDK=$(xcrun --sdk iphoneos --show-sdk-path)

COMMON_FLAGS=(
    -arch arm64
    -isysroot "$SDK"
    -miphoneos-version-min=15.0
    -O2
    -fvisibility=hidden
    -fstack-protector-strong
    -I"$SRC_DIR"
)

# fishhook.c — C thuần, không ARC
"$CLANG" "${COMMON_FLAGS[@]}" \
    -c "$FISHHOOK_C" \
    -o "$WORK_DIR/fishhook.o"

# ObjC sources — ARC
OBJC_SRCS=(
    ShieldState.m
    ShieldNSURLSwizzle.m
    ShieldUI.m
    ShieldMain.m
)

OBJECTS=("$WORK_DIR/fishhook.o")
for FNAME in "${OBJC_SRCS[@]}"; do
    SRC="$SRC_DIR/$FNAME"
    OBJ="$WORK_DIR/${FNAME%.m}.o"
    "$CLANG" "${COMMON_FLAGS[@]}" \
        -fobjc-arc \
        -fno-objc-msgsend-selector-stubs \
        -c "$SRC" -o "$OBJ"
    OBJECTS+=("$OBJ")
done

# Link dylib — install_name dùng tên giả
"$CLANG" \
    -arch arm64 \
    -isysroot "$SDK" \
    -miphoneos-version-min=15.0 \
    -dynamiclib \
    -install_name "@rpath/${FW_REAL_NAME}.framework/${FW_REAL_NAME}" \
    -framework Foundation \
    -framework UIKit \
    -framework CoreGraphics \
    -framework CoreFoundation \
    -fobjc-arc \
    -dead_strip \
    -Wl,-no_function_starts \
    -Wl,-no_data_const \
    -o "$FW_DIR/$FW_REAL_NAME" \
    "${OBJECTS[@]}"

cp "$SRC_DIR/ShieldState.h" "$FW_DIR/Headers/"
cp "$SRC_DIR/ShieldUI.h"    "$FW_DIR/Headers/"

echo "[2/7] Framework compiled: $FW_DIR/$FW_REAL_NAME"

# ── [3/7] Extract IPA ─────────────────────────────────────────────────────────
echo "[3/7] Extracting IPA..."
EXTRACT_DIR="$BUILD_DIR/extracted"
rm -rf "$EXTRACT_DIR" && mkdir -p "$EXTRACT_DIR"
unzip -q "$INPUT_IPA" -d "$EXTRACT_DIR"

APP_PATH=$(find "$EXTRACT_DIR/Payload" -maxdepth 1 -name "*.app" | head -1)
[[ -z "$APP_PATH" ]] && { echo "[Shield] ERROR: Không tìm thấy .app trong IPA."; exit 1; }
echo "[3/7] App: $(basename "$APP_PATH")"

# ── [4/7] Inject framework ────────────────────────────────────────────────────
echo "[4/7] Injecting ${FW_REAL_NAME}.framework..."
FW_DEST="$APP_PATH/Frameworks/${FW_REAL_NAME}.framework"
mkdir -p "$APP_PATH/Frameworks"
cp -r "$FW_DIR" "$FW_DEST"

BINARY_NAME=$(/usr/libexec/PlistBuddy -c "Print CFBundleExecutable" "$APP_PATH/Info.plist" 2>/dev/null || \
              defaults read "$APP_PATH/Info" CFBundleExecutable)
BINARY="$APP_PATH/$BINARY_NAME"
echo "[4/7] Binary: $BINARY_NAME"

DYLIB_PATH="@rpath/${FW_REAL_NAME}.framework/${FW_REAL_NAME}"

if command -v optool &>/dev/null; then
    optool install -c load -p "$DYLIB_PATH" -t "$BINARY"
elif command -v insert_dylib &>/dev/null; then
    insert_dylib --strip-codesig --inplace "$DYLIB_PATH" "$BINARY"
else
    echo "[Shield] ERROR: optool / insert_dylib không tìm thấy."
    exit 1
fi
echo "[4/7] LC_LOAD_DYLIB injected."

# ── [5/7] rpath ───────────────────────────────────────────────────────────────
echo "[5/7] Ensuring @rpath/Frameworks..."
install_name_tool -add_rpath "@executable_path/Frameworks" "$BINARY" 2>/dev/null || true

# ── [6/7] Sign ────────────────────────────────────────────────────────────────
echo "[6/7] Signing (ad-hoc)..."
if command -v ldid &>/dev/null; then
    ldid -S "$FW_DEST/$FW_REAL_NAME"
    ldid -S "$BINARY"
elif command -v codesign &>/dev/null; then
    codesign --force --sign - "$FW_DEST/$FW_REAL_NAME"
    codesign --force --sign - --deep "$APP_PATH"
else
    echo "[Shield] WARNING: Không có signing tool."
fi

# ── [7/7] Repack ──────────────────────────────────────────────────────────────
echo "[7/7] Repacking IPA..."
cd "$EXTRACT_DIR"
zip -qr "$OUTPUT_IPA" Payload/
cd - > /dev/null

echo ""
echo "✅ Xong."
echo "   Output: $OUTPUT_IPA"
echo ""
echo "   Framework inject: ${FW_REAL_NAME}.framework (tên giả, bypass whitelist)"
echo ""
echo "   Cài đặt:"
echo "   • Sideloadly / AltStore / Esign — drag & drop IPA"
echo ""
echo "   Trong game:"
echo "   • Chạm 3 ngón tay × 3 lần để mở panel"
echo "   • 8 toggle — bật/tắt từng lớp bảo vệ"
echo "   • Kéo panel để di chuyển"
