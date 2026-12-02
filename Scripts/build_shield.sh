#!/usr/bin/env bash
# build_shield.sh — FFVN Shield v2 · iOS 18 · arm64 · A12
# Usage: ./Scripts/build_shield.sh /path/to/FreeFire_VN.ipa

set -euo pipefail

INPUT_IPA="${1:-}"
if [[ -z "$INPUT_IPA" || ! -f "$INPUT_IPA" ]]; then
    echo "❌ [Shield] ERROR: Thiếu đường dẫn IPA."
    echo "   Usage: ./Scripts/build_shield.sh /path/to/FreeFire_VN.ipa"
    exit 1
fi

# Validate IPA trước khi làm bất cứ thứ gì
MAGIC=$(xxd -l 4 "$INPUT_IPA" 2>/dev/null | awk '{print $2$3}' || echo "")
if [[ "$MAGIC" != "504b0304" && "$MAGIC" != "504b0506" ]]; then
    echo "❌ [Shield] ERROR: '$INPUT_IPA' không phải file IPA hợp lệ (magic: $MAGIC)"
    exit 1
fi
if ! unzip -t "$INPUT_IPA" > /dev/null 2>&1; then
    echo "❌ [Shield] ERROR: IPA bị corrupt — unzip integrity check failed"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SRC_DIR="$ROOT_DIR/Sources"
BUILD_DIR="$ROOT_DIR/build"
WORK_DIR="$BUILD_DIR/work"
FW_REAL_NAME="MetalPerformanceShadersGraph"
FW_DIR="$BUILD_DIR/${FW_REAL_NAME}.framework"
OUTPUT_IPA="$(dirname "$INPUT_IPA")/FFVNShield_patched.ipa"

echo ""
echo "╔══════════════════════════════════════════════╗"
echo "║   FFVN Shield v2 — iOS 18 · arm64 · A12     ║"
echo "╚══════════════════════════════════════════════╝"
echo ""
echo "   IPA: $(basename "$INPUT_IPA") ($(du -sh "$INPUT_IPA" | cut -f1))"
echo ""

# ── [1/7] fishhook.c ─────────────────────────────────────────────────────────
FISHHOOK_C="$SRC_DIR/fishhook.c"
if [[ ! -f "$FISHHOOK_C" ]]; then
    echo "[1/7] Fetching fishhook.c..."
    curl -fsSL \
      "https://raw.githubusercontent.com/facebook/fishhook/main/fishhook.c" \
      -o "$FISHHOOK_C" || {
        echo "❌ Không tải được fishhook.c"
        exit 1
    }
else
    echo "[1/7] fishhook.c present."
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
    if [[ ! -f "$SRC" ]]; then
        echo "❌ Thiếu source file: $SRC"
        exit 1
    fi
    OBJ="$WORK_DIR/${FNAME%.m}.o"
    "$CLANG" "${COMMON_FLAGS[@]}" \
        -fobjc-arc \
        -fno-objc-msgsend-selector-stubs \
        -c "$SRC" -o "$OBJ"
    OBJECTS+=("$OBJ")
done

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
echo "[2/7] ✅ Framework compiled."

# ── [3/7] Extract IPA ─────────────────────────────────────────────────────────
echo "[3/7] Extracting IPA..."
EXTRACT_DIR="$BUILD_DIR/extracted"
rm -rf "$EXTRACT_DIR" && mkdir -p "$EXTRACT_DIR"

# Dùng -o để overwrite, không hỏi; bắt lỗi rõ
unzip -o -q "$INPUT_IPA" -d "$EXTRACT_DIR" || {
    echo "❌ unzip thất bại — IPA có thể bị corrupt"
    echo "   Thử kiểm tra lại:"
    unzip -t "$INPUT_IPA" || true
    exit 1
}

APP_PATH=$(find "$EXTRACT_DIR/Payload" -maxdepth 1 -name "*.app" -type d | head -1)
if [[ -z "$APP_PATH" ]]; then
    echo "❌ Không tìm thấy .app trong Payload/"
    echo "   Nội dung extracted:"
    find "$EXTRACT_DIR" -maxdepth 3 | head -20
    exit 1
fi
echo "[3/7] ✅ App: $(basename "$APP_PATH")"

# ── [4/7] Inject framework ────────────────────────────────────────────────────
echo "[4/7] Injecting ${FW_REAL_NAME}.framework..."
FW_DEST="$APP_PATH/Frameworks/${FW_REAL_NAME}.framework"
mkdir -p "$APP_PATH/Frameworks"
cp -r "$FW_DIR" "$FW_DEST"

# Lấy tên binary từ Info.plist
BINARY_NAME=$(/usr/libexec/PlistBuddy -c "Print CFBundleExecutable" "$APP_PATH/Info.plist" 2>/dev/null)
if [[ -z "$BINARY_NAME" ]]; then
    BINARY_NAME=$(defaults read "$APP_PATH/Info" CFBundleExecutable 2>/dev/null)
fi
if [[ -z "$BINARY_NAME" ]]; then
    echo "❌ Không đọc được CFBundleExecutable từ Info.plist"
    exit 1
fi

BINARY="$APP_PATH/$BINARY_NAME"
if [[ ! -f "$BINARY" ]]; then
    echo "❌ Binary không tồn tại: $BINARY"
    exit 1
fi
echo "[4/7] Binary: $BINARY_NAME ($(du -sh "$BINARY" | cut -f1))"

DYLIB_PATH="@rpath/${FW_REAL_NAME}.framework/${FW_REAL_NAME}"

if command -v optool &>/dev/null; then
    optool install -c load -p "$DYLIB_PATH" -t "$BINARY"
    echo "[4/7] ✅ Injected via optool."
elif command -v insert_dylib &>/dev/null; then
    insert_dylib --strip-codesig --inplace "$DYLIB_PATH" "$BINARY"
    echo "[4/7] ✅ Injected via insert_dylib."
else
    echo "❌ Cần optool hoặc insert_dylib — xem workflow Install tools"
    exit 1
fi

# ── [5/7] rpath ───────────────────────────────────────────────────────────────
echo "[5/7] Ensuring @rpath/Frameworks..."
install_name_tool -add_rpath "@executable_path/Frameworks" "$BINARY" 2>/dev/null || true

# ── [6/7] Sign ────────────────────────────────────────────────────────────────
echo "[6/7] Signing..."
if command -v ldid &>/dev/null; then
    ldid -S "$FW_DEST/$FW_REAL_NAME"
    ldid -S "$BINARY"
    echo "[6/7] ✅ Signed via ldid."
elif command -v codesign &>/dev/null; then
    codesign --force --sign - "$FW_DEST/$FW_REAL_NAME"
    codesign --force --sign - --deep "$APP_PATH"
    echo "[6/7] ✅ Signed via codesign."
else
    echo "⚠️  Không có signing tool — IPA có thể không cài được"
fi

# ── [7/7] Repack IPA ──────────────────────────────────────────────────────────
echo "[7/7] Repacking IPA..."
cd "$EXTRACT_DIR"
zip -qr "$OUTPUT_IPA" Payload/
cd - > /dev/null

# Validate output
if [[ ! -f "$OUTPUT_IPA" ]]; then
    echo "❌ Output IPA không được tạo"
    exit 1
fi

echo ""
echo "✅ Xong!"
echo "   Output: $OUTPUT_IPA ($(du -sh "$OUTPUT_IPA" | cut -f1))"
echo ""
echo "   Cài đặt: Sideloadly / AltStore / Esign"
echo "   Panel:   3-finger triple-tap trong game"
