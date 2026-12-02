# Hạ tầng GCP (Terraform) — Online Bookstore

Người phụ trách: Tân (Cloud Infrastructure & DevOps). Region: `asia-southeast1` (Singapore).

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

## Thành phần

| Tài nguyên | Tên | Ghi chú |
|---|---|---|
| API của project | `apis.tf` | Terraform tự bật 17 API cần thiết → dựng lại được trên project mới |
| VPC + subnet | `bookstore-vpc`, `run-subnet` 10.10.0.0/24 | Private Service Access cho Cloud SQL |
| Cloud SQL | `bookstore-pg` PostgreSQL 16, db-f1-micro, ZONAL | **Chỉ Private IP**. Flyway tạo bảng khi app khởi động. Backup hằng ngày 01:00 giờ VN |
| Cloud Run | `bookstore-api` (public), `bookstore-worker` (IAM, chỉ Pub/Sub gọi), `bookstore-relay` (ingress internal, min 1, CPU luôn cấp), `bookstore-web` (public) | Direct VPC egress `PRIVATE_RANGES_ONLY` → không cần Serverless VPC Connector hay Cloud NAT |
| Cấu hình frontend | biến môi trường của `bookstore-web` + API key `bookstore-web` | Terraform quản lý; CI/CD chỉ thay image |
| Pub/Sub | `order-events`, `order-events-dlq`; sub `order-events-worker` (push + OIDC), `order-events-debug`, `order-events-dlq-debug` | ack 30s, retry 1–10s, DLQ sau 5 lần |
| Secret Manager | `db-password` | Sinh ngẫu nhiên, chỉ 3 SA backend đọc được |
| Storage | `<project>-bookstore-private` | Public access prevention = enforced |
| Artifact Registry | `bookstore` | Cleanup policy: chỉ giữ 3 image mới nhất mỗi package |
| Identity Platform | Email/Password | |
| CI/CD | WIF pool `github-pool` → `sa-github-deployer` | Không dùng JSON key |
| Giám sát | 4 log-based metric, dashboard "Bookstore - Vận hành", alert "Outbox ứ đọng > 60s" | `monitoring.tf` |
| Ngân sách | budget 150.000 VND/tháng, cảnh báo 50/90/100% | `budget.tf`, chỉ tạo khi truyền `billing_account` |

## Ranh giới tin cậy và miền lỗi (failure domains)

| Thành phần | Miền lỗi | Ảnh hưởng khi hỏng | Cách hệ thống chịu lỗi |
|---|---|---|---|
| Cloud SQL `bookstore-pg` | **1 zone** (ZONAL, db-f1-micro không có SLA) | Điểm lỗi đơn: mất DB thì không đặt hàng được | Backup hằng ngày; nâng cấp lên REGIONAL (HA) nếu chạy thật |
| Cloud Run (4 service) | Region `asia-southeast1` | Instance lỗi được thay tự động | Stateless; dữ liệu nằm ở DB |
| `bookstore-relay` | 1 instance (max 1) | Ngừng publish sự kiện | Sự kiện nằm chờ trong `outbox_event`, relay sống lại thì gửi bù; alert sau 3–4 phút |
| Pub/Sub | Dịch vụ toàn cầu của Google | Worker lỗi → message được gửi lại | Retry 1–10s, sau 5 lần vào DLQ; worker chống xử lý trùng bằng `processed_event` |
| Cổng thanh toán (mô phỏng) | Ngoài hệ thống | Timeout | Đơn chuyển `PAYMENT_UNKNOWN`, reconciler đối soát định kỳ |

Ranh giới tin cậy: Internet → chỉ `bookstore-web` và `bookstore-api` (HTTPS, quyền kiểm tra bằng JWT);
`bookstore-worker` chỉ nhận request có OIDC token của `sa-pubsub-invoker`; `bookstore-relay` không nhận traffic từ Internet;
Cloud SQL chỉ có IP nội bộ, chỉ 3 service backend đi qua VPC tới được.

## Dựng lại từ đầu

**Cách nhanh (Cloud Shell, tại thư mục gốc repo):**

```bash
OPERATOR_EMAILS=operator@gmail.com BILLING_ACCOUNT=XXXXXX-XXXXXX-XXXXXX \
ALERT_EMAIL=nhom11@gmail.com bash infra/scripts/deploy-all.sh
```

Script làm lần lượt: gắn billing → Terraform → build và deploy backend + frontend → nạp 50 sách → kiểm tra nhanh →
in ra link demo và 3 biến cần khai báo cho GitHub Actions.

**Cách từng bước:**

```bash
PROJECT=<project-id>
# 1. Bật 2 API nền để Terraform tự bật các API còn lại
gcloud services enable cloudresourcemanager.googleapis.com serviceusage.googleapis.com --project $PROJECT
# 2. Bucket lưu Terraform state
gcloud storage buckets create gs://$PROJECT-tfstate --location=asia-southeast1 --uniform-bucket-level-access
gcloud storage buckets update gs://$PROJECT-tfstate --versioning
# 3. Terraform
cd infra
cp terraform.tfvars.example terraform.tfvars   # sửa project_id, operator_emails (và billing_account, alert_email nếu có)
terraform init -backend-config="bucket=$PROJECT-tfstate"
terraform apply
```

Lần đầu, alert policy có thể báo lỗi không tìm thấy metric do log-based metric vừa tạo chưa đồng bộ.
Chờ khoảng 1 phút rồi chạy lại `terraform apply`.

Sau đó khai báo 3 biến `WIF_PROVIDER`, `DEPLOY_SA`, `REGISTRY` (lấy từ `terraform output`) ở
GitHub → Settings → Secrets and variables → Actions → **Variables**. Từ đó mỗi lần push lên `main`,
workflow **Backend CI/CD** và **Frontend CI/CD** tự test, build image (tag = git SHA) và deploy.

## Seed dữ liệu (50 sách) vào DB Private IP

Cloud SQL tự đọc file từ bucket riêng tư, không cần mở Public IP. Chạy **sau** khi backend đã deploy ít nhất một lần
(Flyway tạo bảng). Dừng relay trước khi seed (HANDOVER mục 7).

```bash
gcloud storage cp backend/db/seed.sql gs://$PROJECT-bookstore-private/seed.sql
gcloud sql import sql bookstore-pg gs://$PROJECT-bookstore-private/seed.sql --database=bookstore --user=bookstore --quiet
```

## Tài khoản demo

1. Đăng ký tài khoản khách hàng và tài khoản operator trên trang web (link `web_url`).
2. Email operator phải nằm trong `operator_emails` và đã xác thực. Frontend không gửi email xác thực, nên chạy:
   `bash infra/scripts/make-operator.sh <email-operator>`, rồi đăng xuất và đăng nhập lại.

## Rollback

```bash
gcloud run revisions list --service bookstore-api --region asia-southeast1
gcloud run services update-traffic bookstore-api --region asia-southeast1 --to-revisions=<REVISION>=100
```

## Diễn tập sự cố (tắt outbox relay)

```bash
bash infra/scripts/drill-relay.sh off   # relay ngừng publish, vẫn ghi outbox_stats -> alert kích hoạt sau 3-4 phút
# ... đặt vài đơn, quan sát outbox age tăng trên dashboard ...
bash infra/scripts/drill-relay.sh on    # gửi bù, outbox age về 0
```

## Tiết kiệm chi phí khi không làm việc

```bash
bash infra/scripts/stop.sh    # tắt Cloud SQL (activation-policy NEVER) + relay về 0 instance
bash infra/scripts/start.sh   # bật lại trước buổi demo ~15 phút
```

Dùng 2 script này thay vì sửa biến Terraform. Terraform bỏ qua `activation_policy` của Cloud SQL nên `terraform apply`
sau đó không tự bật DB lên lại (riêng relay sẽ về lại min 1 theo `relay_always_on`).
Ước tính chi phí chi tiết: [COST.md](COST.md).

## Cleanup

```bash
terraform destroy
gcloud storage rm -r gs://$PROJECT-tfstate
gcloud artifacts repositories list --location=asia-southeast1   # xác nhận không còn
gcloud sql instances list; gcloud run services list              # xác nhận không còn tài nguyên tính phí
```

Ghi chú: WIF pool và API key bị xóa mềm (giữ 30 ngày, không tính phí). Muốn dựng lại ngay trong 30 ngày đó thì
khôi phục (`gcloud iam workload-identity-pools undelete github-pool --location=global`) hoặc đổi tên trong Terraform.
