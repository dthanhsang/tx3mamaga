# ADB BOX 2.0 (iOS)

Ứng dụng iPhone để tìm Android Box trong mạng LAN, lưu biệt danh từng Box, kết nối ADB TCP/IP, chạy phím tắt và gửi lệnh shell.

## Cấu hình đồng nhất

Tất cả file dự án (`project.pbxproj`, `codemagic.yaml`, `.github/workflows/ios-ci.yml`, `.github/workflows/ios-release.yml`) đã đồng bộ:
- **Project:** `androidbox.xcodeproj`
- **Scheme:** `androidbox`
- **Bundle ID:** `com.dts.androidbox`
- **Marketing Version:** `1.0.0`
- **Build Number (`CURRENT_PROJECT_VERSION`):** `1` trên Xcode local, tự tăng theo `$PROJECT_BUILD_NUMBER` trên Codemagic và `${{ github.run_number }}` trên GitHub Actions.

## Build ra file IPA không cần ký (không cần chứng chỉ / secrets)

- **Trên Codemagic:** Push repo lên GitHub → thêm vào Codemagic → chạy workflow **`adbbox-unsigned-ipa`**. Sau khi build xong tải file `ADB-BOX-unsigned.ipa` ở mục **Artifacts**.
- **Trên GitHub Actions:** Push lên `main`/`master` (hoặc chạy thủ công trong tab **Actions** → **Build Unsigned IPA**) để tải `ADB-BOX-unsigned-ipa` ở mục Artifacts. Push tag `v*` sẽ tự tạo GitHub Release kèm file `ADB-BOX-unsigned.ipa`.

*(File IPA không ký có thể cài bằng các công cụ sideload như Sideloadly, AltStore, TrollStore hoặc ký lại sau.)*

## Chức năng chính

- Quét subnet IPv4 `/24` theo dải modem Wi-Fi hiện tại (ưu tiên `en0`), có nút làm mới và tùy chỉnh cổng.
- **Nhập IP thủ công:** Tự điền tiền tố theo dải modem (ví dụ `192.168.1.`), kiểm tra hợp lệ IPv4 và cổng `1–65535`.
- **Phím tắt ADB — Tắt tiếng Youtube đọc:** Tự chạy **B1** (`adb connect ip:port`) nếu chưa kết nối; tự bỏ qua **B1** nếu đã kết nối và chạy thẳng **B2**.
- **ADB Command:** Khóa toàn bộ ô nhập lệnh, lệnh mẫu và nút Gửi cho tới khi kết nối ADB thành công.
- **LogADB:** Xem thời gian thực lệnh đã gửi, thời gian chạy (`ms`), lọc Tất cả / Lệnh / Lỗi, sao chép và xóa log.
- Lưu RSA 2048-bit ADB host key trong iOS Keychain (`ThisDeviceOnly`).

## Dependency / license

- [SwiftADB](https://github.com/akshaynexus/SwiftADB) – dual-licensed GPL-3.0-or-later OR Apache-2.0.
