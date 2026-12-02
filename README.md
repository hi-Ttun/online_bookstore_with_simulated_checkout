# Online Bookstore with Simulated Checkout

## Sơ đồ kiến trúc trên Google Cloud

> GitHub tự vẽ sơ đồ này từ mã Mermaid. Mỗi khối là một tài nguyên thật do Terraform trong thư mục `infra/` tạo ra.

```mermaid
flowchart LR
    user(["Người dùng<br/>(trình duyệt)"])

    subgraph GCP["Google Cloud · project bookstore-nhom11-uth · asia-southeast1"]
        idp["Identity Platform<br/>(đăng nhập, JWT)"]
        web["Cloud Run: bookstore-web<br/>React + nginx · public"]
        api["Cloud Run: bookstore-api<br/>Spring Boot · public"]
        relay["Cloud Run: bookstore-relay<br/>internal · min 1 instance"]
        worker["Cloud Run: bookstore-worker<br/>yêu cầu xác thực"]
        secret["Secret Manager<br/>db-password"]

        subgraph PS["Pub/Sub"]
            topic["topic: order-events"]
            dlq["topic: order-events-dlq<br/>(hàng đợi lỗi)"]
        end

        subgraph VPC["VPC bookstore-vpc · run-subnet 10.10.0.0/24"]
            sql[("Cloud SQL: bookstore-pg<br/>PostgreSQL 16 · chỉ Private IP")]
        end

        ar["Artifact Registry<br/>Docker images"]
    end

    gh["GitHub Actions<br/>(CI/CD qua Workload Identity)"]

    user -->|HTTPS| web
    user -->|đăng nhập| idp
    web -->|"HTTPS + JWT"| api
    api -->|"Direct VPC Egress<br/>ghi đơn + outbox (1 transaction)"| sql
    relay -->|"đọc outbox"| sql
    relay -->|publish| topic
    topic -->|"push + OIDC<br/>(sa-pubsub-invoker)"| worker
    topic -.->|"lỗi 5 lần"| dlq
    worker -->|"cập nhật đơn: PAID"| sql
    secret -.->|"chỉ sa-api / sa-worker / sa-relay đọc"| api
    gh -->|"build image"| ar
    ar -->|deploy| api
```

**Vì sao thiết kế như vậy**

| Quyết định | Lý do |
|---|---|
| Cloud Run (serverless) | Không quản lý server, tự co giãn, về 0 khi không dùng nên chi phí thấp |
| Tách 4 service | Mỗi phần co giãn và phân quyền riêng; Worker lỗi thì web vẫn chạy |
| Cloud SQL chỉ Private IP trong VPC | Database không lộ ra Internet; Cloud Run vào bằng Direct VPC Egress |
| Outbox + Relay + Pub/Sub | Đặt hàng và thanh toán tách rời; Pub/Sub tạm lỗi cũng không mất sự kiện |
| Hàng đợi lỗi (DLQ) | Tin nhắn lỗi 5 lần được giữ lại để kiểm tra, không mất đơn |
| Secret Manager + service account riêng | Mật khẩu không nằm trong code, mỗi service quyền tối thiểu, không có key JSON |
| Terraform | Toàn bộ hạ tầng là code: dựng lại hoặc xóa sạch bằng một lệnh |



Final Project 04 – Cloud Computing (Hệ thống cửa hàng sách trực tuyến tích hợp thanh toán mô phỏng trên Google Cloud Platform).

## 1. Cấu trúc Dự án

```
online_bookstore_with_simulated_checkout/
├── .github/workflows/          # CI/CD Workflows (backend-ci-cd.yml, infra-ci.yml)
├── backend/                    # Spring Boot 4.1 API, Outbox Relay, Pub/Sub Worker, Flyway migration
│   ├── db/seed.sql             # Bộ dữ liệu mẫu 50 đầu sách và tồn kho
│   ├── docs/                   # Tài liệu chi tiết BACKEND.md và bàn giao HANDOVER.md
│   └── scripts/                # Bộ script Python kiểm thử tự động e2e (smoke test)
├── frontend/                   # Ứng dụng React 18 + Vite (Khách hàng & Store Operator)
│   ├── docs/FRONTEND.md        # Tài liệu thiết kế giao diện và kịch bản demo
│   └── mock/server.mjs         # Mock server phục vụ chạy thử nhanh UI
├── infra/                      # Terraform (IaC) dựng hạ tầng đầy đủ trên GCP
│   └── README.md               # Hướng dẫn chi tiết triển khai hạ tầng
├── start-web.bat               # File chạy tự động 1-click cho Windows
├── start-web.ps1               # File chạy tự động PowerShell
├── package.json                # Scripts npm cấp root
├── 04_online_bookstore_with_simulated_checkout.pdf  # Đề bài gốc của môn học
└── README.md
```

## 2. Tài liệu Tham khảo Nhanh

| Tài liệu | Mô tả |
|---|---|
| [backend/README.md](backend/README.md) | Cài đặt và chạy Backend local |
| [backend/docs/BACKEND.md](backend/docs/BACKEND.md) | Kiến trúc phân tán, đặc tả API, Transactional Outbox, bảo mật |
| [backend/docs/HANDOVER.md](backend/docs/HANDOVER.md) | Phân công vai trò, tích hợp Frontend, checklist GCP và kiểm thử |
| [frontend/README.md](frontend/README.md) | Cài đặt và cấu hình Frontend |
| [frontend/docs/FRONTEND.md](frontend/docs/FRONTEND.md) | Thiết kế UI, Idempotency, trang quản trị Operator, kịch bản demo |
| [infra/README.md](infra/README.md) | Hướng dẫn Terraform, CI/CD, biến môi trường, rollback và dọn dẹp |

## 3. Khởi chạy Web

### Chạy với backend thật (dùng làm minh chứng)
Bấm đúp **`scripts/local-demo/run-local.bat`**: PostgreSQL + Pub/Sub emulator + backend Spring Boot thật + frontend.
Chi tiết: [scripts/local-demo/README.md](scripts/local-demo/README.md). Triển khai lên GCP: [infra/README.md](infra/README.md).

### Cách 1: Chạy 1-Click với mock server (chỉ để xem giao diện)
* Nhấp đúp chuột vào file **`start-web.bat`** tại thư mục gốc dự án.
* Hoặc chạy trong Terminal:
  ```powershell
  .\start-web.bat
  ```
Hệ thống sẽ tự động bật Mock Backend (8080), bật Frontend Vite (5173) và tự mở trình duyệt tới `http://localhost:5173/`.

### Cách 2: Chạy bằng Terminal
```powershell
# Terminal 1: Bật Backend giả lập (cổng 8080)
node frontend/mock/server.mjs

# Terminal 2: Bật Frontend React (cổng 5173)
cd frontend
npm run dev
```

Truy cập: **`http://localhost:5173`**
- Chọn tài khoản **alice** hoặc **bob** để xem danh mục sách và đặt hàng.
- Chọn tài khoản **Store Operator** để vào trang Quản trị (Vận hành, Giao hàng, Tồn kho, Biến động kho).
