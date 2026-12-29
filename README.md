# 💰 OneMoreCoin - Expense & Finance Manager

OneMoreCoin is a comprehensive personal finance tracking application built with **Flutter (Dart)** and **SQLite**. It allows users to track daily expenses, manage budgets across multiple wallets, generate insightful charts, and ensure complete data security.

This project strictly adheres to Clean Architecture principles, leveraging **Provider** for State Management, and satisfies complex CRUD requirements alongside advanced local storage capabilities.

---

## ✨ Features (Nghiệp vụ & Tính năng)

### 1. Quản lý Thu / Chi (Transactions Management) - Full CRUD
- **Tạo mới (Create):** Thêm giao dịch với Form nhập tiền, phân loại danh mục Thu/Chi, chọn Ngày/Giờ (`DatePicker`), Thêm Ghi chú. Có Validate dữ liệu đầy đủ.
- **Đọc & Phân tích (Read):** Xem danh sách giao dịch theo từng Ngày/Tháng. Hỗ trợ lọc theo Ví, lọc theo thời gian.
- **Cập nhật (Update):** Chỉnh sửa các giao dịch cũ, thay đổi danh mục hoặc số tiền. Hệ thống tự động tính toán lại số dư Ví.
- **Xóa (Delete):** Xoá giao dịch với cảnh báo xác nhận an toàn (`AlertDialog`).

### 2. Quản lý Ví (Wallet) & Ngân sách (Budget)
- **Ví (Wallets):** Hỗ trợ đa tiền tệ (VND, USD). Người dùng có thể Thêm mới, Sửa icon/tên Ví, và Xoá Ví. Mỗi ví theo dõi số dư (Balance) độc lập.
- **Ngân sách (Budgets):** Thiết lập hạn mức chi tiêu cho từng danh mục riêng biệt. Cảnh báo trực quan bằng Thanh tiến trình (Progress Bar) khi người dùng sắp tiêu lố ngân sách.

### 3. Biểu đồ Thông minh (Advanced Charts)
- Tích hợp `syncfusion_flutter_charts` để hiển thị:
  - **Biểu đồ Cột (Bar Chart):** So sánh tổng Thu - Chi theo từng tháng trong năm.
  - **Biểu đồ Tròn (Pie Chart):** Phân bổ cơ cấu chi tiêu theo phần trăm danh mục.

### 4. Hệ thống Bảo mật đa lớp (Security)
- Tài khoản người dùng (Login/Register) với Mật khẩu được mã hóa (Hash Password).
- Khoá ứng dụng bằng **Mã PIN 6 số** (chỉ lưu bản băm), hỏi lại khi quay lại app sau hơn 30 giây.
- Token đăng nhập nằm trong Keystore (Android) / Keychain (iOS).
- Ràng buộc an ninh: Yêu cầu xác thực Mã PIN trước khi Thay đổi mật khẩu, Xoá toàn bộ dữ liệu, hoặc Xuất file dự phòng.

### 5. Xuất File Dữ liệu & Backup (Advanced Data Sync)
- **Export Data:** Báo cáo tài chính dưới 3 định dạng: **PDF**, **Excel (.xlsx)**, và **CSV** (Hỗ trợ chuẩn UTF-8).
- **Sao lưu & Khôi phục (Backup & Restore):** Hỗ trợ sao chép toàn bộ file Database lưu trữ xuống máy và chia sẻ qua Zalo/Email. Người dùng có thể Restore lại Data trên thiết bị mới chỉ bằng 1 nút bấm (Sử dụng `share_plus` và `file_picker`).

### 6. Cấu hình Cá nhân hoá (Customization)
- **Dark Mode / Light Mode:** Thay đổi giao diện theo tuỳ chọn hệ thống.
- **Đa ngữ (Localization):** Hỗ trợ chuyển đổi ngôn ngữ Anh (EN) và Việt (VI).

---

## 🛠 Kỹ thuật & Công nghệ (Tech Stack)

| Hạng mục | Công nghệ & Thư viện | Ý nghĩa trong dự án |
|---|---|---|
| **Framework** | `Flutter` & `Dart` | Xây dựng UI đa nền tảng (Android/iOS) |
| **State Management** | `Provider` | Tách biệt Logic & UI, không lạm dụng `setState` |
| **Database** | `sqflite` | Lưu trữ Database Offline vĩnh viễn với các bảng: Transaction, Wallet, Budget, User |
| **Local Storage** | `shared_preferences` | Lưu cài đặt mỏng: Dark Mode, Ngôn ngữ, bản băm mã PIN |
| **Routing & UI** | `modal_bottom_sheet` | Hiệu ứng chuyển cảnh trượt mượt mà giống iOS |
| **Bảo mật** | `crypto`, `flutter_secure_storage` | Băm mật khẩu & mã PIN, cất token đăng nhập |
| **Backend** | Node.js, Express, PostgreSQL | API đồng bộ đám mây (thư mục `backend/`) |
| **Biểu đồ** | `syncfusion_flutter_charts` | Vẽ đồ thị trực quan cho Dashboard Báo Cáo |

> 🏆 Dự án tổ chức cấu trúc Code cực kì rõ ràng (MVC / Clean Pattern): Chia thành các module `model/` (Logic, Data), `pages/` (View), `widgets/` (Reusable Component) và `utils/` (Helper methods).

---

## 🚀 Cài đặt & Chạy ứng dụng (Getting Started)

### 1. Yêu cầu hệ thống:
- [Flutter SDK](https://flutter.dev/docs/get-started/install) 3.47.6 (bản CI đang dùng)
- Android Studio hoặc VS Code (Có cài plugin Flutter)

### 2. Các bước chạy dự án:

```bash
# Clone dự án về máy
git clone <đường-dẫn-repo>

# Di chuyển vào thư mục dự án
cd <thư-mục-vừa-clone>

# Tải tất cả các gói phụ thuộc (Dependencies)
flutter pub get

# Chạy ứng dụng trên thiết bị ảo (Emulator) hoặc thiết bị thật
flutter run
```

Mặc định app gọi máy chủ đang chạy thật. Để dùng máy chủ riêng khi phát triển:

```bash
flutter run --dart-define=API_BASE_URL=http://<ip-máy-tính>:3000
```

### 3. Chạy backend

Cần Node.js 18 trở lên và PostgreSQL.

```bash
cd backend
npm install
cp .env.example .env   # rồi điền DATABASE_URL và JWT_SECRET
npm start              # tự tạo và nâng cấp bảng khi khởi động
```

Ý nghĩa từng biến môi trường nằm trong `backend/.env.example`.

### 4. Kiểm thử

```bash
flutter test

cd backend
npm test
# Kiểm thử tích hợp ghi dữ liệu thật vào CSDL: tên CSDL bắt buộc chứa "test"
TEST_DATABASE_URL=postgres://<user>:<mật-khẩu>@127.0.0.1:5432/onecoin_test npm run test:integration
```

---

## 📦 Phát hành

App tự cập nhật bằng APK trên GitHub Releases. Android chỉ cho cài đè khi bản mới ký **cùng một khoá** với bản cũ, nên khoá phải tạo một lần và giữ mãi.

### 1. Tạo khoá ký (một lần duy nhất)

```bash
keytool -genkeypair -v -keystore onemorecoin-release.jks -alias onemorecoin -keyalg RSA -keysize 2048 -validity 10000
```

Cất file `.jks` và mật khẩu ở nơi an toàn, có bản sao ngoài máy tính này. **Mất khoá là không thể cập nhật cho người dùng cũ.** Không đưa file này lên git.

### 2. Khai báo GitHub Secrets

Trong repo: Settings → Secrets and variables → Actions.

| Secret | Giá trị |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | Nội dung file `.jks` dạng base64: `base64 -w0 onemorecoin-release.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | Mật khẩu keystore |
| `ANDROID_KEY_ALIAS` | `onemorecoin` |
| `ANDROID_KEY_PASSWORD` | Mật khẩu của khoá |

### 3. Ra bản mới

1. Triển khai backend trước: app mới cần các cột và API mới.
2. Tăng `version` trong `pubspec.yaml`.
3. Đẩy tag `v<phiên-bản>`, ví dụ `v1.0.2`. GitHub Actions chạy kiểm thử, ký APK và tạo Release.

Các bản trước đây ký bằng khoá debug, nên lần đầu chuyển sang khoá mới người dùng phải gỡ bản cũ rồi cài lại. Hãy nhắc họ đăng nhập và đồng bộ, hoặc sao lưu, trước khi gỡ.

### Build có ký trên máy

Tạo `android/key.properties` (đã được git bỏ qua) rồi chạy `flutter build apk --release`:

```properties
storeFile=<đường dẫn tới file .jks>
storePassword=...
keyAlias=onemorecoin
keyPassword=...
```

---

## Phụ lục: Đánh giá Đồ án Học phần (Dành cho Giảng viên)
> Sinh viên có thể sử dụng bảng kiểm tra này để báo cáo trước Hội đồng:
- [x] Giao diện Material Design 3 sắc nét, bố cục có Loading Indicator rõ ràng (`C.2`).
- [x] Có hơn >10 Màn hình chức năng (Dashboard, Profiling, Transacting...) (`C.1`).
- [x] Form nhập liệu đầy đủ Validate dữ liệu trước khi Insert SQLite (`B.1`).
- [x] Thực hiện toàn bộ Full CRUD với `sqflite` trên dữ liệu thật, không mock data (`A.2, B.1-4`).
- [x] Lọc và tìm kiếm danh sách Transaction (`B.2`).
- [x] Xác nhận AlertDialog cực kì cẩn thận mỗi khi xoá / backup (`B.4`).
- [x] Trạng thái quản lý bởi `Provider` đáp ứng xuất sắc khung điểm State Management (`A.4`).
- [x] Tích hợp hàng loạt tính năng "Điểm Cộng (Advanced)": Biểu đồ, Multi-Language, Mã PIN Bảo mật, Thuật toán mã hoá SHA, Export PDF/Excel, Backup Database Offline.
