# Ước tính chi phí hằng tháng (theo khối lượng sử dụng)

Đề bài yêu cầu ghi rõ: region, tier dịch vụ, số giờ chạy, lưu trữ, số request, backup, egress.
Giá lấy theo bảng giá công khai của Google Cloud (USD), **giá Tier 1**. Region Singapore (`asia-southeast1`)
có thể cao hơn một chút. Kiểm tra lại bằng [Google Cloud Pricing Calculator](https://cloud.google.com/products/calculator)
trước khi nộp.

## Giả định khối lượng (đồ án, lớp học)

| Thông số | Giá trị |
|---|---|
| Region | `asia-southeast1` (Singapore) |
| Request | < 50.000 request/tháng (demo, kiểm thử, load test ngắn) |
| Message Pub/Sub | < 10.000 message/tháng, mỗi message < 1 KB |
| Dữ liệu DB | < 100 MB (50 sách + đơn hàng thử nghiệm) |
| Image Docker | 2 image × tối đa 3 phiên bản ≈ 1 GB |
| Egress Internet | < 1 GB/tháng |

## Kịch bản A: chạy liên tục 24/7 (730 giờ)

| Thành phần | Tier / cấu hình | Cách tính | USD/tháng |
|---|---|---|---|
| Cloud SQL instance | db-f1-micro (vCPU dùng chung, 0,6 GB RAM), ZONAL, không có SLA | ≈ $0,011/giờ × 730 giờ | ≈ 8,0 |
| Cloud SQL ổ đĩa | 10 GB SSD | 10 × $0,17 | 1,7 |
| Cloud SQL backup | Backup tự động hằng ngày, ~7 bản, dữ liệu nhỏ | < 1 GB × $0,08 | < 0,1 |
| Cloud Run `bookstore-relay` | 1 vCPU, 1 GiB, **min 1, CPU luôn cấp** → tính tiền 24/7 | 2.628.000 vCPU-s × $0,000018 + 2.628.000 GiB-s × $0,000002, trừ free tier (240.000 vCPU-s, 450.000 GiB-s) | ≈ 47 |
| Cloud Run api / worker / web | min 0, chỉ tính khi có request | Nằm trong free tier (2 triệu request, 180.000 vCPU-s) | 0 |
| Pub/Sub | 2 topic, 4 subscription | Free tier 10 GiB/tháng | 0 |
| Artifact Registry | ≈ 1 GB image | (1 − 0,5 GB miễn phí) × $0,10 | ≈ 0,05 |
| Secret Manager | 1 secret, vài phiên bản | Free tier 6 phiên bản | 0 |
| Cloud Storage | bucket riêng tư + tfstate, < 1 MB | | ≈ 0 |
| Logging / Monitoring | log JSON < 1 GB, 4 log-based metric | Free tier 50 GiB log; metric người dùng nằm trong hạn mức miễn phí | 0 |
| Egress Internet | < 1 GB | ≈ $0,12/GB | < 0,15 |
| Mạng nội bộ | Direct VPC egress, không có Cloud NAT / Load Balancer / VPC Connector | Miễn phí trong cùng region | 0 |
| **Tổng** | | | **≈ 57 USD** |

Phần lớn chi phí đến từ **relay luôn chạy** (≈ 82%), sau đó là **Cloud SQL** (≈ 17%).

## Kịch bản B: cách nhóm vận hành thực tế (bật khi làm việc và demo)

Bật khoảng **20 giờ/tháng** bằng `scripts/start.sh`, còn lại tắt bằng `scripts/stop.sh`.

| Thành phần | Cách tính | USD/tháng |
|---|---|---|
| Cloud SQL instance | 20 giờ × ≈ $0,011 | ≈ 0,2 |
| Cloud SQL ổ đĩa + backup | Vẫn tính khi DB tắt | ≈ 1,8 |
| Relay | 20 giờ = 72.000 vCPU-s, nằm trong free tier | 0 |
| Các dịch vụ còn lại | Như kịch bản A | ≈ 0,2 |
| **Tổng** | | **≈ 2–3 USD** (dưới 5 USD) |

## Cách giảm thêm nếu chạy lâu dài

- Relay: hạ xuống 0,5 vCPU / 512 MiB, hoặc đổi sang Cloud Run Job chạy theo lịch, Cloud Scheduler gọi mỗi phút.
- Cloud SQL: dùng committed use discount nếu chạy thật nhiều tháng; tắt ngoài giờ làm việc.
- Budget alert chỉ **cảnh báo**, không tự chặn chi tiêu (`budget.tf`). Muốn dừng hẳn phải chạy `stop.sh` hoặc `terraform destroy`.
