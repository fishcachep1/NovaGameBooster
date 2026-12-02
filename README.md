# FFVN Shield

Anti-detection framework for Free Fire VN (iOS, no jailbreak).  
Framework embedding — không inject vào memory, không touch `.text` → ACE không detect inline hook.

---

## Cách hoạt động

| Layer | Method | Defeats |
|---|---|---|
| DNS Block | `getaddrinfo` hook (fishhook PLT) | ACE telemetry beacons |
| Anti-Debug | `ptrace` hook → noop `PT_DENY_ATTACH` | Debugger attach detection |
| JB Path Hide | `stat`/`lstat`/`access` hook | Tool path scan |
| Process Hide | `sysctl` hook → clear `P_TRACED` bit | Debug proc detection |
| URL Session Block | `NSURLSession` swizzle | AC HTTP calls với cached IP |
| RAM Clean | `malloc_zone_pressure_relief` / 15s timer | Heap anomaly fingerprint |

**Tại sao dùng fishhook thay vì inline hook:**  
fishhook rebind PLT (pointer trong `__DATA,__la_symbol_ptr`) — không thay đổi byte nào trong `.text`.  
ACE scan `.text` page bằng `memcmp` live vs on-disk. PLT rebind không bị catch.

---

## Build online (GitHub Actions — không cần Mac)

1. Fork repo này lên GitHub account của dj
2. Vào **Actions** → **Build FFVN Shield IPA**
3. Click **Run workflow**
4. Paste URL trực tiếp đến file IPA của FreeFire VN (decrypted)
5. Đợi ~5 phút → download artifact `FFVNShield_patched.ipa`

---

## Build local (cần Mac + Xcode)

```bash
# Install dependencies
brew install ldid
brew install optool   # hoặc dùng insert_dylib

# Build và patch
chmod +x Scripts/build_shield.sh
./Scripts/build_shield.sh /path/to/FreeFire_VN.ipa

# Output: FFVNShield_patched.ipa
```

---

## Cài IPA lên iPhone

- **Sideloadly** (cần Apple ID, app expire 7 ngày với free ID / không expire với paid dev cert)
- **AltStore** (cần AltServer chạy trên Mac/PC)
- **Esign** (nếu có cert paid / enterprise)

Vì dj có Apple Developer paid → dùng Esign hoặc Sideloadly với dev cert, không expire.

---

## Dùng trong game

1. Mở FreeFire VN bình thường
2. Framework load tự động trước ACE init
3. Sau ~1.5 giây → panel xuất hiện
4. **Trigger:** chạm màn hình **3 ngón × 3 lần** để ẩn/hiện lại
5. Kéo panel để di chuyển
6. Toggle từng layer theo ý muốn — state được lưu tự động

---

## Lưu ý

- **Offset không cần** — framework chỉ hook system calls, không đọc game memory
- **FF VN binary không thay đổi** — chỉ thêm `LC_LOAD_DYLIB` load framework
- ACE vẫn có thể detect qua **server-side behavior** (headshot rate, reaction time) — framework giảm client-side detection, không phải server-side
- Sau mỗi update FF VN → rebuild IPA với IPA mới (framework code không cần đổi, chỉ re-patch binary mới)

---

## Lấy decrypted IPA

FF VN từ App Store là encrypted. Cần decrypt trước khi patch:
- **Sử dụng Esign** trên iPhone để export IPA đã decrypt
- Hoặc dùng **AppsDump2** (không cần jailbreak trên một số iOS version)
- Upload IPA đã decrypt lên private server hoặc dùng direct link cho GitHub Actions

---

## Structure

```
FFVN-Shield/
├── Sources/
│   ├── ShieldMain.m          — Constructor + hook installation
│   ├── ShieldState.h/.m      — Toggle state, persist to UserDefaults
│   ├── ShieldUI.m/.h         — Glass panel UI, 3-finger trigger
│   ├── ShieldNSURLSwizzle.m  — NSURLSession swizzle
│   ├── fishhook.h            — PLT rebinding header
│   └── fishhook.c            — Downloaded at build time (facebook/fishhook)
├── Scripts/
│   └── build_shield.sh       — Build + patch pipeline
├── .github/workflows/
│   └── build.yml             — GitHub Actions CI/CD
└── README.md
```
