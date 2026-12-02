#!/usr/bin/env bash
# build_shield.sh — FFVN Shield v3 · iOS 18 · arm64 · A12
# Usage: ./Scripts/build_shield.sh /path/to/FreeFire_VN.ipa
#
# YÊU CẦU: IPA phải là bản DECRYPTED (không phải App Store raw)
# FairPlay encrypted binary → inject sẽ corrupt → không cài được
# Dùng: bagbak / flexdecrypt / frida-ios-dump trên JB device để decrypt trước

set -euo pipefail

INPUT_IPA="${1:-}"
if [[ -z "$INPUT_IPA" || ! -f "$INPUT_IPA" ]]; then
    echo "❌ [Shield] Thiếu đường dẫn IPA."
    echo "   Usage: ./Scripts/build_shield.sh /path/to/FreeFire_VN.ipa"
    exit 1
fi

# Validate IPA
MAGIC=$(xxd -l 4 "$INPUT_IPA" 2>/dev/null | awk '{print $2$3}' || echo "")
if [[ "$MAGIC" != "504b0304" && "$MAGIC" != "504b0506" ]]; then
    echo "❌ Không phải file IPA hợp lệ (magic: $MAGIC)"
    exit 1
fi
if ! unzip -t "$INPUT_IPA" > /dev/null 2>&1; then
    echo "❌ IPA bị corrupt — unzip integrity check failed"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SRC_DIR="$ROOT_DIR/Sources"
BUILD_DIR="$ROOT_DIR/build"
WORK_DIR="$BUILD_DIR/work"
FW_REAL_NAME="MetalPerformanceShadersGraph"
FW_DIR="$BUILD_DIR/${FW_REAL_NAME}.framework"
OUTPUT_IPA="/tmp/FFVNShield_patched.ipa"

echo ""
echo "╔══════════════════════════════════════════════╗"
echo "║   FFVN Shield v3 — iOS 18 · arm64 · A12     ║"
echo "╚══════════════════════════════════════════════╝"
echo ""
echo "   IPA: $(basename "$INPUT_IPA") ($(du -sh "$INPUT_IPA" | cut -f1))"
echo ""

# ── [1/8] fishhook.c ─────────────────────────────────────────────────────────
FISHHOOK_C="$SRC_DIR/fishhook.c"
if [[ ! -f "$FISHHOOK_C" ]]; then
    echo "[1/8] Fetching fishhook.c..."
    curl -fsSL \
      "https://raw.githubusercontent.com/facebook/fishhook/main/fishhook.c" \
      -o "$FISHHOOK_C" || { echo "❌ Không tải được fishhook.c"; exit 1; }
else
    echo "[1/8] fishhook.c present."
fi

# ── [2/8] Compile framework ───────────────────────────────────────────────────
echo "[2/8] Compiling ${FW_REAL_NAME}.framework (arm64)..."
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

"$CLANG" "${COMMON_FLAGS[@]}" -c "$FISHHOOK_C" -o "$WORK_DIR/fishhook.o"

OBJC_SRCS=(
    ShieldState.m
    ShieldNSURLSwizzle.m
    ShieldUI.m
    ShieldPerf.m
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
    -framework Metal \
    -fobjc-arc \
    -dead_strip \
    -Wl,-no_function_starts \
    -Wl,-no_data_const \
    -o "$FW_DIR/$FW_REAL_NAME" \
    "${OBJECTS[@]}"

cp "$SRC_DIR/ShieldState.h" "$FW_DIR/Headers/"
cp "$SRC_DIR/ShieldUI.h"    "$FW_DIR/Headers/"
echo "[2/8] ✅ Framework compiled."

# ── [3/8] Extract IPA ─────────────────────────────────────────────────────────
echo "[3/8] Extracting IPA..."
EXTRACT_DIR="$BUILD_DIR/extracted"
rm -rf "$EXTRACT_DIR" && mkdir -p "$EXTRACT_DIR"

unzip -o -q "$INPUT_IPA" -d "$EXTRACT_DIR" || {
    echo "❌ unzip thất bại"
    exit 1
}

APP_PATH=$(find "$EXTRACT_DIR/Payload" -maxdepth 1 -name "*.app" -type d | head -1)
if [[ -z "$APP_PATH" ]]; then
    echo "❌ Không tìm thấy .app trong Payload/"
    find "$EXTRACT_DIR" -maxdepth 3 | head -20
    exit 1
fi
echo "[3/8] ✅ App: $(basename "$APP_PATH")"

# ── [4/8] FairPlay encryption check — QUAN TRỌNG ─────────────────────────────
echo "[4/8] Checking FairPlay encryption..."

BINARY_NAME=$(/usr/libexec/PlistBuddy -c "Print CFBundleExecutable" "$APP_PATH/Info.plist" 2>/dev/null \
              || defaults read "$APP_PATH/Info" CFBundleExecutable 2>/dev/null || echo "")
if [[ -z "$BINARY_NAME" ]]; then
    echo "❌ Không đọc được CFBundleExecutable từ Info.plist"
    exit 1
fi

BINARY="$APP_PATH/$BINARY_NAME"
if [[ ! -f "$BINARY" ]]; then
    echo "❌ Binary không tồn tại: $BINARY"
    exit 1
fi

# Kiểm tra cryptid trong LC_ENCRYPTION_INFO / LC_ENCRYPTION_INFO_64
CRYPT_ID=$(otool -l "$BINARY" 2>/dev/null \
    | grep -A5 "LC_ENCRYPTION_INFO" \
    | grep "cryptid" \
    | awk '{print $2}' \
    | head -1 || echo "0")

CRYPT_ID="${CRYPT_ID:-0}"

if [[ "$CRYPT_ID" == "1" ]]; then
    echo ""
    echo "╔══════════════════════════════════════════════════════════════╗"
    echo "║  ❌  FAIRPLAY ENCRYPTED — KHÔNG THỂ INJECT                 ║"
    echo "╠══════════════════════════════════════════════════════════════╣"
    echo "║                                                              ║"
    echo "║  Binary bị Apple FairPlay DRM encrypt (cryptid=1)           ║"
    echo "║  insert_dylib/optool ghi đè vào vùng mã hoá → corrupt       ║"
    echo "║  → iOS từ chối cài đặt ngay lập tức                         ║"
    echo "║                                                              ║"
    echo "║  GIẢI PHÁP: Cần IPA đã decrypt trước khi inject             ║"
    echo "║                                                              ║"
    echo "║  Cách decrypt (cần thiết bị JB):                            ║"
    echo "║    • bagbak -d com.garena.game.freefirevn -o decrypted.ipa  ║"
    echo "║    • frida-ios-dump -o decrypted.ipa FreeFireVN             ║"
    echo "║    • flexdecrypt dump com.garena.game.freefirevn            ║"
    echo "║                                                              ║"
    echo "╚══════════════════════════════════════════════════════════════╝"
    echo ""
    exit 1
fi

if [[ "$CRYPT_ID" == "0" ]]; then
    echo "[4/8] ✅ Binary không encrypt (cryptid=0) — OK để inject"
else
    echo "[4/8] ✅ Binary: cryptid=$CRYPT_ID — tiếp tục"
fi

ARCH_INFO=$(lipo -info "$BINARY" 2>/dev/null || echo "unknown arch")
echo "[4/8]    Binary: $BINARY_NAME ($(du -sh "$BINARY" | cut -f1)) — $ARCH_INFO"

# ── [5/8] Inject framework ────────────────────────────────────────────────────
echo "[5/8] Injecting ${FW_REAL_NAME}.framework..."
FW_DEST="$APP_PATH/Frameworks/${FW_REAL_NAME}.framework"
mkdir -p "$APP_PATH/Frameworks"
cp -r "$FW_DIR" "$FW_DEST"

DYLIB_PATH="@rpath/${FW_REAL_NAME}.framework/${FW_REAL_NAME}"

INJECT_OK=false
if command -v optool &>/dev/null; then
    if optool install -c load -p "$DYLIB_PATH" -t "$BINARY"; then
        echo "[5/8] ✅ Injected via optool (LC_LOAD_DYLIB)."
        INJECT_OK=true
    else
        echo "⚠️  optool failed, thử insert_dylib..."
    fi
fi

if [[ "$INJECT_OK" != "true" ]]; then
    if command -v insert_dylib &>/dev/null; then
        FILE_TYPE=$(file "$(command -v insert_dylib)" 2>/dev/null || echo "")
        if echo "$FILE_TYPE" | grep -qiE "(Mach-O|ELF|executable)"; then
            insert_dylib --strip-codesig --inplace "$DYLIB_PATH" "$BINARY"
            echo "[5/8] ✅ Injected via insert_dylib."
            INJECT_OK=true
        else
            echo "❌ insert_dylib không phải binary hợp lệ: $FILE_TYPE"
            exit 1
        fi
    else
        echo "❌ Không có inject tool"
        exit 1
    fi
fi

# Verify LC_LOAD_DYLIB đã được thêm
if ! otool -l "$BINARY" | grep -q "$FW_REAL_NAME"; then
    echo "❌ Verify thất bại — dylib load command không có trong binary"
    exit 1
fi
echo "[5/8] ✅ LC_LOAD_DYLIB verified."

# ── [6/8] rpath ───────────────────────────────────────────────────────────────
echo "[6/8] Ensuring @rpath/Frameworks..."
install_name_tool -add_rpath "@executable_path/Frameworks" "$BINARY" 2>/dev/null || true
echo "[6/8] ✅ rpath set."

# ── [7/8] Sign — giữ nguyên entitlements gốc ────────────────────────────────
echo "[7/8] Signing (preserving original entitlements)..."

ENTITLEMENTS_XML="/tmp/ffvn_original_entitlements.xml"
SIGN_OK=false

if command -v ldid &>/dev/null; then
    # Extract entitlements GỐC trước khi sign bất cứ thứ gì
    if ldid -e "$BINARY" > "$ENTITLEMENTS_XML" 2>/dev/null && [[ -s "$ENTITLEMENTS_XML" ]]; then
        ENTS_SIZE=$(wc -c < "$ENTITLEMENTS_XML")
        echo "[7/8] ✅ Entitlements gốc extracted ($ENTS_SIZE bytes)"

        # Framework: ký rỗng (dylib không cần entitlements)
        ldid -S "$FW_DEST/$FW_REAL_NAME"

        # Binary chính: ký lại VỚI entitlements gốc — giữ GameCenter, push, iCloud
        ldid -S"$ENTITLEMENTS_XML" "$BINARY"
        SIGN_OK=true
        echo "[7/8] ✅ Signed via ldid (entitlements preserved)"
    else
        echo "⚠️  Không extract được entitlements gốc"
        echo "   IPA có thể là bản stripped — sign rỗng"
        ldid -S "$FW_DEST/$FW_REAL_NAME"
        ldid -S "$BINARY"
        SIGN_OK=true
        echo "[7/8] ⚠️  Signed via ldid (entitlements empty — sẽ cần resign bằng Sideloadly)"
    fi
elif command -v codesign &>/dev/null; then
    codesign --force --sign - "$FW_DEST/$FW_REAL_NAME"
    codesign --force --sign - --deep "$APP_PATH"
    SIGN_OK=true
    echo "[7/8] ✅ Signed via codesign (ad-hoc)"
else
    echo "⚠️  Không có signing tool — cần resign thủ công"
fi

# ── Customize Info.plist — đổi tên hiển thị, không đổi bundle ID ─────────────
echo "[7/8] Patching Info.plist..."

# Đổi display name thành FreeFire VN⚡ để phân biệt với bản gốc App Store
# Bundle ID GIỮ NGUYÊN → game account, server, GameCenter không bị ảnh hưởng
ORIG_NAME=$(/usr/libexec/PlistBuddy -c "Print CFBundleDisplayName" \
    "$APP_PATH/Info.plist" 2>/dev/null || echo "FreeFire VN")

/usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName '${ORIG_NAME}⚡'" \
    "$APP_PATH/Info.plist" 2>/dev/null || \
/usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string '${ORIG_NAME}⚡'" \
    "$APP_PATH/Info.plist" 2>/dev/null || true

# Version string thêm suffix S (Shield) để phân biệt
ORIG_VER=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" \
    "$APP_PATH/Info.plist" 2>/dev/null || echo "")
if [[ -n "$ORIG_VER" && "$ORIG_VER" != *"S" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString '${ORIG_VER}S'" \
        "$APP_PATH/Info.plist" 2>/dev/null || true
fi

echo "[7/8] ✅ Display name: '${ORIG_NAME}⚡' | Bundle ID: unchanged"

# ── [8/8] Repack IPA ──────────────────────────────────────────────────────────
echo "[8/8] Repacking IPA..."
cd "$EXTRACT_DIR"
zip -qr "$OUTPUT_IPA" Payload/
cd - > /dev/null

if [[ ! -f "$OUTPUT_IPA" ]]; then
    echo "❌ Output IPA không được tạo"
    exit 1
fi

echo ""
echo "✅ Xong!"
echo "   Output     : $OUTPUT_IPA ($(du -sh "$OUTPUT_IPA" | cut -f1))"
echo "   Tên app    : ${ORIG_NAME}⚡"
echo "   Bundle ID  : KHÔNG ĐỔI (an toàn)"
echo ""
echo "   Cài đặt   : Sideloadly / AltStore / Esign"
echo "   Panel UI   : 3-finger triple-tap trong game"
echo ""
echo "   ⚠️  Nếu dùng Sideloadly: entitlements sẽ được re-apply tự động"
echo "   ⚠️  Nếu dùng Esign: chọn 'Preserve Entitlements' khi sign"
