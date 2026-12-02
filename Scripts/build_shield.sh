name: Build FFVN Shield v2

on:
  workflow_dispatch:
    inputs:
      ipa_url:
        description: "Direct URL to FreeFire VN IPA (decrypted, link tải thẳng)"
        required: true
        type: string

jobs:
  build:
    runs-on: macos-latest

    steps:
      - name: Checkout
        uses: actions/checkout@v4

      - name: Install tools
        run: |
          brew install ldid

          git clone --depth 1 https://github.com/alexzielenski/optool /tmp/optool
          cd /tmp/optool && git submodule update --init --recursive
          xcodebuild -project optool.xcodeproj \
            -scheme optool \
            -configuration Release \
            ARCHS=x86_64 \
            build > /dev/null 2>&1 || true

          OPTOOL_BIN=$(find /tmp/optool/build -name "optool" -type f | head -1)
          if [[ -n "$OPTOOL_BIN" ]]; then
            sudo cp "$OPTOOL_BIN" /usr/local/bin/optool
            echo "✅ optool: $(optool --version 2>&1 | head -1)"
          else
            curl -sSL \
              https://github.com/Tyilo/insert_dylib/releases/latest/download/insert_dylib \
              -o /usr/local/bin/insert_dylib
            chmod +x /usr/local/bin/insert_dylib
            echo "✅ insert_dylib installed as fallback"
          fi

      - name: Download & Validate IPA
        run: |
          IPA_URL="${{ github.event.inputs.ipa_url }}"
          OUT="/tmp/FreeFire_VN.ipa"

          echo "Downloading IPA..."
          HTTP_CODE=$(curl -L "$IPA_URL" \
            -o "$OUT" \
            --progress-bar \
            --retry 3 \
            --retry-delay 2 \
            --connect-timeout 30 \
            --max-time 300 \
            -w "%{http_code}")

          echo "HTTP status: $HTTP_CODE"
          echo "File size: $(du -sh "$OUT" | cut -f1)"
          echo "File type: $(file "$OUT")"

          # Kiểm tra HTTP code
          if [[ "$HTTP_CODE" != "200" ]]; then
            echo "❌ ERROR: HTTP $HTTP_CODE — link không hợp lệ hoặc cần login"
            echo "   Dùng link tải thẳng (direct download), không phải link share Google Drive / Mega"
            exit 1
          fi

          # Kiểm tra magic bytes — IPA là ZIP, bắt đầu bằng PK (50 4B)
          MAGIC=$(xxd -l 4 "$OUT" | awk '{print $2$3}')
          echo "Magic bytes: $MAGIC"
          if [[ "$MAGIC" != "504b0304" && "$MAGIC" != "504b0506" ]]; then
            echo "❌ ERROR: File tải về không phải IPA/ZIP hợp lệ"
            echo "   Magic bytes: $MAGIC (cần 504b0304)"
            echo "   Nội dung đầu file:"
            head -c 500 "$OUT" || true
            exit 1
          fi

          # Kiểm tra unzip integrity
          if ! unzip -t "$OUT" > /dev/null 2>&1; then
            echo "❌ ERROR: IPA bị corrupt hoặc không đầy đủ"
            unzip -t "$OUT" || true
            exit 1
          fi

          # Kiểm tra có Payload bên trong
          if ! unzip -l "$OUT" | grep -q "Payload/"; then
            echo "❌ ERROR: Không tìm thấy Payload/ trong IPA"
            echo "   Nội dung zip:"
            unzip -l "$OUT" | head -20
            exit 1
          fi

          echo "✅ IPA hợp lệ — $(du -sh "$OUT" | cut -f1)"

      - name: Build & Patch
        run: |
          chmod +x Scripts/build_shield.sh
          ./Scripts/build_shield.sh /tmp/FreeFire_VN.ipa

      - name: Upload artifact
        uses: actions/upload-artifact@v4
        with:
          name: FFVNShield_v2_patched
          path: /tmp/FFVNShield_patched.ipa
          retention-days: 3
