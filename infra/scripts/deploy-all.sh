#!/usr/bin/env bash
# Dựng TOÀN BỘ hệ thống lên GCP trong 1 lần, chạy trong Cloud Shell tại thư mục gốc của repo:
#   OPERATOR_EMAILS=operator@gmail.com BILLING_ACCOUNT=XXXXXX-XXXXXX-XXXXXX bash infra/scripts/deploy-all.sh
# Biến tùy chọn: PROJECT (mặc định bookstore-nhom11-uth), REGION, ALERT_EMAIL (email nhận cảnh báo).
# Chạy lại được nếu lỗi giữa chừng: bước đã xong sẽ được giữ nguyên hoặc cập nhật.
set -euo pipefail

PROJECT="${PROJECT:-bookstore-nhom11-uth}"
REGION="${REGION:-asia-southeast1}"
BILLING_ACCOUNT="${BILLING_ACCOUNT:-}"
ALERT_EMAIL="${ALERT_EMAIL:-}"
OPERATOR_EMAILS="${OPERATOR_EMAILS:?Thiếu OPERATOR_EMAILS (email tài khoản Store Operator)}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TAG="manual-$(date +%Y%m%d-%H%M)"

step() { echo; echo "================ $* ================"; }

step "1/8 Chọn project, gắn billing, bật 2 API nền"
gcloud config set project "$PROJECT"
if [ -n "$BILLING_ACCOUNT" ]; then
  gcloud billing projects link "$PROJECT" --billing-account="$BILLING_ACCOUNT"
fi
if [ "$(gcloud billing projects describe "$PROJECT" --format='value(billingEnabled)')" != "True" ]; then
  echo "Project chưa bật billing. Truyền BILLING_ACCOUNT=... hoặc gắn billing trên Console rồi chạy lại."; exit 1
fi
gcloud services enable cloudresourcemanager.googleapis.com serviceusage.googleapis.com

step "2/8 Terraform: API, VPC, Cloud SQL Private IP, Pub/Sub, Cloud Run, IAM, WIF, giám sát, budget (15-20 phút)"
BUCKET="gs://$PROJECT-tfstate"
if ! gcloud storage buckets describe "$BUCKET" >/dev/null 2>&1; then
  gcloud storage buckets create "$BUCKET" --location="$REGION" --uniform-bucket-level-access
  gcloud storage buckets update "$BUCKET" --versioning
fi
cd "$ROOT/infra"
cat > terraform.tfvars <<TFV
project_id      = "$PROJECT"
region          = "$REGION"
operator_emails = "$OPERATOR_EMAILS"
billing_account = "$BILLING_ACCOUNT"
alert_email     = "$ALERT_EMAIL"
TFV
terraform init -input=false -backend-config="bucket=$PROJECT-tfstate"
# Lần đầu, alert policy đôi khi báo "metric not found" vì log-based metric vừa tạo chưa kịp đồng bộ -> thử lại 1 lần.
terraform apply -input=false -auto-approve || { echo "Thử lại sau 60 giây..."; sleep 60; terraform apply -input=false -auto-approve; }
REG=$(terraform output -raw REGISTRY)
WEB_URL=$(terraform output -raw web_url)
API_URL=$(terraform output -raw api_url)

step "3/8 Build image backend bằng Cloud Build (8-12 phút)"
IMG="$REG/bookstore-backend:$TAG"
gcloud builds submit "$ROOT/backend" --tag "$IMG" --timeout=1800

step "4/8 Deploy api / worker / relay (chỉ đổi image; cấu hình do Terraform quản lý)"
for svc in bookstore-api bookstore-worker bookstore-relay; do
  gcloud run deploy "$svc" --image "$IMG" --region "$REGION" --quiet
done

step "5/8 Nạp 50 sách mẫu vào Cloud SQL (Private IP, nạp qua bucket riêng tư)"
gcloud storage cp "$ROOT/backend/db/seed.sql" "gs://$PROJECT-bookstore-private/seed.sql"
gcloud sql import sql bookstore-pg "gs://$PROJECT-bookstore-private/seed.sql" \
  --database=bookstore --user=bookstore --quiet

step "6/8 Build + deploy frontend"
FE_IMG="$REG/bookstore-frontend:$TAG"
gcloud builds submit "$ROOT/frontend" --tag "$FE_IMG" --timeout=1200
gcloud run deploy bookstore-web --image "$FE_IMG" --region "$REGION" --quiet

step "7/8 Kiểm tra nhanh"
check() { # check <mô tả> <mã mong đợi> <curl args...>
  local name="$1" want="$2"; shift 2
  local got; got=$(curl -s -o /dev/null -w '%{http_code}' "$@")
  if [ "$got" = "$want" ]; then echo "OK   $name ($got)"; else echo "LỖI $name: nhận $got, mong đợi $want"; fi
}
check "API /api/products"                 200 "$API_URL/api/products"
check "API /api/orders không token"       401 "$API_URL/api/orders"
check "API /dev/token bị tắt trên cloud"  404 -X POST "$API_URL/dev/token"
check "Web"                               200 "$WEB_URL/"

step "8/8 Thông tin cần lưu"
cat > "$HOME/bookstore-urls.txt" <<OUT
WEB (link demo):  $WEB_URL
API:              $API_URL
--- GitHub > Settings > Secrets and variables > Actions > Variables ---
WIF_PROVIDER = $(terraform output -raw WIF_PROVIDER)
DEPLOY_SA    = $(terraform output -raw DEPLOY_SA)
REGISTRY     = $REG
OUT
cat "$HOME/bookstore-urls.txt"
echo
echo "XONG. Đăng ký tài khoản operator trên web rồi chạy: bash infra/scripts/make-operator.sh <email>"
echo "Không làm việc nữa thì chạy: bash infra/scripts/stop.sh"
