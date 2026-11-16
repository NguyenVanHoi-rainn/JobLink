# JobLink

JobLink là ứng dụng kết nối người tìm việc với nhà tuyển dụng. Repository gồm:

| Thư mục | Thành phần |
| --- | --- |
| `joblink_mobile` | Ứng dụng Flutter cho Android |
| `joblink_backend` | REST API bằng NestJS, Prisma và PostgreSQL |
| `joblink_ai` | Dịch vụ gợi ý/ghép việc bằng FastAPI |
| `joblink_admin` | Trang quản trị React |
| `docker-compose.yml` | Chạy PostgreSQL, AI service, backend và trang quản trị |

Tài liệu này hướng dẫn thiết lập môi trường phát triển trên Windows. Các bước Docker cũng dùng được trên macOS/Linux nếu thay lệnh sao chép file cho phù hợp.

## 1. Yêu cầu trước khi bắt đầu

Cài đặt:

- Git.
- Docker Desktop, bật Linux containers và chờ Docker Engine chạy.
- Flutter stable cùng Android Studio/Android SDK để chạy Android. SDK Dart của ứng dụng yêu cầu Dart `3.11.4` trở lên; kiểm tra bằng `flutter --version`.
- Node.js 20 trở lên và npm nếu cần chạy/test backend hoặc trang quản trị trực tiếp trên máy, không bắt buộc cho cách chạy Docker.
- Android phone hoặc emulator nếu muốn chạy ứng dụng mobile.

Kiểm tra công cụ:

```powershell
git --version
docker --version
docker compose version
flutter doctor -v
node --version
npm --version
```

## 2. Lấy mã nguồn

Clone repository rồi mở thư mục gốc `JobLink` trong terminal:

```powershell
git clone <repository-url> JobLink
Set-Location .\JobLink
```

Thay `<repository-url>` bằng URL Git của repository. Các lệnh Docker bên dưới phải chạy từ thư mục gốc, nơi có `docker-compose.yml`.

## 3. Cấu hình môi trường

Tạo file môi trường local từ mẫu:

```powershell
Copy-Item .env.example .env
```

Mở `.env` và thiết lập `DATABASE_URL`. Nếu dùng PostgreSQL được cung cấp bởi Docker Compose (khuyến nghị), dùng hostname `postgres` của mạng Docker:

```dotenv
DATABASE_URL="postgresql://joblink_user:joblink_password@postgres:5432/joblink_db?schema=public"
```

Nếu dùng PostgreSQL đã cài trực tiếp trên máy host thay vì service `postgres`, hãy dùng `host.docker.internal` làm hostname khi backend chạy trong Docker, đồng thời thay username, password và database cho khớp với PostgreSQL đó. Không dùng `localhost` trong `DATABASE_URL` của backend container vì `localhost` sẽ trỏ vào chính container backend.

Các biến tích hợp xác minh nhà tuyển dụng trong `.env.example` là tùy chọn. Để trống thì dịch vụ tra cứu MST, OTP và eKYC không hoạt động; không nhập API key thật vào Git hoặc README.

> Cấu hình mặc định trong `docker-compose.yml` dành cho phát triển local. Không dùng mật khẩu PostgreSQL hoặc JWT mặc định của Compose cho production.

## 4. Khởi động backend, database, AI và trang quản trị

Đảm bảo Docker Desktop đang chạy, sau đó tại thư mục gốc:

```powershell
docker compose up -d --build
```

Lần đầu có thể mất vài phút: Docker tải các image/dependencies và AI service tải mô hình Sentence Transformers để tạo embedding. Kiểm tra trạng thái:

```powershell
docker compose ps
```

Xem log khi cần:

```powershell
docker compose logs -f backend
docker compose logs -f ai_service
docker compose logs -f postgres
```

Nhấn `Ctrl+C` để ngừng theo dõi log; các container vẫn tiếp tục chạy.

### Cập nhật schema database

Sau khi build backend lần đầu hoặc khi repository có migration mới, chạy:

```powershell
docker compose exec backend npx prisma migrate deploy
docker compose exec backend npx prisma migrate status
```

Nếu container backend đang chạy image cũ, hãy build lại trước khi chạy migration:

```powershell
docker compose up -d --build backend
docker compose exec backend npx prisma migrate status
docker compose exec backend npx prisma migrate deploy
```

Kết quả bình thường là `Database schema is up to date!`. Nếu lệnh báo `No pending migrations to apply`, kiểm tra container đang đọc đủ migration mới chưa và xác nhận `DATABASE_URL` trỏ đúng database mong muốn.

`prisma db seed` hiện chưa tạo tài khoản, công việc hay dữ liệu mẫu. Sau khi tạo database mới, hãy đăng ký tài khoản trong mobile app và tạo dữ liệu qua giao diện/API hiện có.

### Địa chỉ các dịch vụ

| Dịch vụ | URL/Port trên máy |
| --- | --- |
| Trang quản trị | `http://localhost` |
| Backend API | `http://localhost:3000/api/v1` |
| AI service | `http://localhost:8000` |
| PostgreSQL | `localhost:5432` |

Trang quản trị và backend mặc định được cấu hình gọi nhau qua `localhost`. Một số API yêu cầu đăng nhập; không phải mọi URL API đều có trang hiển thị trên trình duyệt.

### Dừng dịch vụ

```powershell
docker compose down
```

Lệnh trên giữ lại dữ liệu database trong Docker volume. **Không thêm `-v`** trừ khi chủ ý xóa toàn bộ database và uploads local.

## 5. Cấu hình Firebase cho mobile

Ứng dụng khởi tạo Firebase Messaging khi mở app. File `google-services.json` không được lưu trong Git và cần lấy từ Firebase project mà nhóm sử dụng:

1. Tạo/chọn Firebase project và đăng ký ứng dụng Android với package name `com.joblink.joblink_mobile`.
2. Tải `google-services.json` và đặt tại `joblink_mobile/android/app/google-services.json`.
3. Nếu dùng Firebase project khác, cấu hình lại `joblink_mobile/lib/firebase_options.dart` bằng FlutterFire CLI để Android options khớp với file JSON.

Không commit file cấu hình riêng tư hoặc service-account key. Chạy `flutterfire configure` khi cần tạo lại Firebase options; thao tác này yêu cầu Firebase CLI và quyền truy cập Firebase project.

## 6. Chạy ứng dụng trên Android

Lấy dependencies và kiểm tra Android toolchain:

```powershell
Set-Location .\joblink_mobile
flutter pub get
flutter doctor -v
```

### Android emulator

Android emulator truy cập máy host qua `10.0.2.2`, không phải `localhost`:

```powershell
flutter run --dart-define=JOBLINK_API_HOST=10.0.2.2
```

### Điện thoại Android thật

1. Kết nối điện thoại và máy tính vào cùng Wi-Fi.
2. Bật Developer options và USB debugging, cắm điện thoại rồi kiểm tra:
   ```powershell
   adb devices
   ```
3. Trên máy tính chạy `ipconfig`, lấy IPv4 của card Wi-Fi đang dùng.
4. Chạy app với IP đó (thay ví dụ bên dưới bằng IP hiện tại):
   ```powershell
   flutter run --dart-define=JOBLINK_API_HOST=192.168.1.14
   ```
5. Nếu không kết nối được, cho phép inbound TCP port `3000` qua Windows Firewall và xác nhận backend đang chạy bằng `docker compose ps`.

IP `192.168.1.14` chỉ là giá trị ví dụ/mặc định trên một máy; địa chỉ có thể đổi sau khi kết nối lại mạng. Không dùng IP này nếu `ipconfig` hiển thị địa chỉ khác.

### Tạo debug APK

```powershell
flutter build apk --debug --dart-define=JOBLINK_API_HOST=192.168.1.14
```

Thay IP bằng địa chỉ máy tính hiện tại. APK nằm tại `joblink_mobile/build/app/outputs/flutter-apk/app-debug.apk`. Để cài qua USB:

```powershell
adb install -r .\build\app\outputs\flutter-apk\app-debug.apk
```

Nếu muốn đổi toàn bộ API URL, có thể truyền `--dart-define=JOBLINK_API_BASE_URL=http://<host>:3000/api/v1`.

## 7. Chạy trang quản trị trực tiếp (tùy chọn)

Nếu không chạy `admin_web` bằng Docker:

```powershell
Set-Location .\joblink_admin
npm install
npm run dev
```

Mở URL Vite hiển thị trong terminal (mặc định `http://localhost:5173`). Backend phải đang chạy; cấu hình backend hiện cho phép origin local này.

## 8. Kiểm tra và test

### Mobile

```powershell
Set-Location .\joblink_mobile
flutter analyze
flutter test
```

### Backend

```powershell
Set-Location .\joblink_backend
npm install
npm run build
npm test -- --runInBand
```

### Admin web

```powershell
Set-Location .\joblink_admin
npm install
npm run build
```

## 9. Xử lý lỗi thường gặp

### Docker báo không kết nối được Docker API / `dockerDesktopLinuxEngine`

Mở Docker Desktop, chờ Engine chạy và bảo đảm đang dùng Linux containers. Sau đó kiểm tra:

```powershell
docker info
docker compose ps
```

### Mobile không kết nối được API

- Đảm bảo backend đã chạy và Compose publish port `3000`.
- Emulator dùng `10.0.2.2`; điện thoại thật dùng IPv4 của máy tính, cùng Wi-Fi.
- Kiểm tra Windows Firewall và truyền lại `JOBLINK_API_HOST` khi chạy/build app.

### Không thấy migration vừa thêm

Backend container không mount source code từ máy host, nên cần build lại image:

```powershell
docker compose up -d --build backend
docker compose exec backend npx prisma migrate status
```

So sánh `DATABASE_URL` với database định cập nhật trước khi chạy `migrate deploy`.

### Port đã được sử dụng

Nếu máy đã có PostgreSQL hoặc dịch vụ khác dùng port `5432`, Compose có thể không khởi động được service `postgres`. Dừng dịch vụ đang chiếm port hoặc đổi port phía host trong `docker-compose.yml`; backend trong mạng Compose vẫn kết nối PostgreSQL qua `postgres:5432`.

### Cảnh báo `version` trong docker-compose

Cảnh báo `the attribute 'version' is obsolete` không làm Compose thất bại; Compose bỏ qua thuộc tính này.

## Tài liệu thành phần

- [Backend](./joblink_backend/README.md)
- [Mobile](./joblink_mobile/README.md)
