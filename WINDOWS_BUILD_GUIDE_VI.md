# Hướng dẫn build IPA miễn phí trên Windows bằng GitHub Actions

## 1. Tạo repository GitHub
1. Đăng nhập https://github.com
2. Chọn **New repository**.
3. Đặt tên `NovaGameBooster`.
4. Chọn **Public** để dùng máy chủ macOS tiêu chuẩn miễn phí.
5. Tạo repository.

**Lưu ý quyền riêng tư:** Repository Public nghĩa là mã nguồn của bạn có thể được mọi người xem. Không tải lên chứng chỉ ký, provisioning profile, mật khẩu hoặc dữ liệu cá nhân. Dự án hiện tại không cần các bí mật này để tạo IPA chưa ký.

## 2. Tải mã nguồn lên
1. Giải nén `NovaGameBooster-source.zip` trên Windows.
2. Mở repository vừa tạo trên GitHub.
3. Chọn **Add file → Upload files**.
4. Tải toàn bộ nội dung bên trong thư mục `NovaGameBooster` đã giải nén lên repository (bao gồm thư mục ẩn `.github/workflows`).
5. Chọn **Commit changes**.

Nếu trình duyệt không hiển thị thư mục `.github`, hãy tạo workflow thủ công:
- Vào **Add file → Create new file**.
- Đặt tên: `.github/workflows/build-unsigned-ipa.yml`
- Dán nội dung file `build-unsigned-ipa.yml` trong gói mã nguồn.

## 3. Chạy build
1. Mở tab **Actions** của repository.
2. Chọn workflow **Build unsigned iOS IPA**.
3. Chọn **Run workflow → Run workflow**.
4. Chờ job hoàn tất màu xanh.

Workflow cũng tự chạy khi bạn push lên nhánh `main`.

## 4. Tải IPA
1. Mở lần chạy workflow vừa hoàn thành.
2. Kéo xuống phần **Artifacts**.
3. Tải `NovaGameBooster-unsigned-IPA`.
4. Giải nén file ZIP artifact để lấy `NovaGameBooster-unsigned.ipa`.

## 5. Ký và cài
IPA chưa ký không thể cài trực tiếp. Dùng ESign hoặc công cụ ký tương thích, nhập chứng chỉ và provisioning profile hợp lệ rồi ký lại. Với cách ký yêu cầu đăng ký UDID, iPhone XS phải được thêm vào provisioning profile.

## Nếu build thất bại
Mở job → bước màu đỏ → sao chép phần log lỗi. Gửi log đó để kiểm tra. Không gửi private key, mật khẩu chứng chỉ hay provisioning profile chứa thông tin nhạy cảm.

## Lưu ý
- GitHub-hosted macOS runner có Xcode/iOS SDK; không cần Mac cá nhân.
- GitHub Actions dùng standard macOS runner miễn phí cho repository public theo chính sách hiện hành của GitHub.
- IPA tạo ra là bản unsigned; đây không phải chứng chỉ ký và không vượt qua cơ chế bảo mật iOS.
