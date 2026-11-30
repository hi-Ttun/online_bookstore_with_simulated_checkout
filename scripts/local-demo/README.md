# Demo local với backend thật

Chạy toàn bộ hệ thống trên máy Windows: PostgreSQL 16 + Pub/Sub emulator (Docker), backend Spring Boot thật
(api + relay + worker + reconciler trong 1 tiến trình), frontend Vite. Khác `start-web.bat` ở thư mục gốc
(chỉ chạy mock server): đây là luồng thật Checkout → Outbox → Relay → Pub/Sub → Worker, dùng được làm minh chứng.

Yêu cầu: Docker Desktop (đang chạy), JDK 21, Node.js 20+.

| File | Dùng khi |
|---|---|
| `run-local.bat` | Bật toàn bộ, nạp 50 sách nếu DB trống, mở http://localhost:5173 |
| `stop-local.bat` | Tắt backend, frontend, Docker (dữ liệu được giữ) |
| `relay-off-demo.bat` | Diễn tập sự cố: đóng cửa sổ `BACKEND 8080` trước, rồi chạy file này (relay tắt). Bật lại bằng `run-local.bat` |

Tài khoản (chế độ dev): khách hàng `alice` / `bob`, quản trị `Store Operator`.
