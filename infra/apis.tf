# Bật các API cần thiết bằng code, để `terraform apply` chạy được trên một project mới tinh
# ("Recreate infrastructure from code"). Chỉ cần bật trước 2 API nền (README, bước 1):
#   gcloud services enable cloudresourcemanager.googleapis.com serviceusage.googleapis.com
locals {
  required_apis = toset([
    "compute.googleapis.com",           # VPC, subnet, dải PSA
    "servicenetworking.googleapis.com", # Private Service Access cho Cloud SQL
    "sqladmin.googleapis.com",          # Cloud SQL
    "run.googleapis.com",               # Cloud Run
    "artifactregistry.googleapis.com",  # Kho image Docker
    "cloudbuild.googleapis.com",        # Build image từ Cloud Shell (scripts/deploy-all.sh)
    "pubsub.googleapis.com",            # Topic, subscription, DLQ
    "secretmanager.googleapis.com",     # db-password
    "iam.googleapis.com",               # Service account
    "iamcredentials.googleapis.com",    # WIF: đổi token GitHub lấy token GCP
    "sts.googleapis.com",               # WIF
    "identitytoolkit.googleapis.com",   # Identity Platform (đăng nhập)
    "apikeys.googleapis.com",           # API key cho trang web đăng nhập
    "storage.googleapis.com",           # Bucket riêng tư
    "logging.googleapis.com",           # Log-based metric
    "monitoring.googleapis.com",        # Dashboard, alert
    "billingbudgets.googleapis.com",    # Budget alert (budget.tf)
  ])
}

resource "google_project_service" "apis" {
  for_each = local.required_apis
  service  = each.value

  # Không tắt API khi `terraform destroy`: tắt API có thể làm hỏng tài nguyên khác trong project.
  disable_on_destroy         = false
  disable_dependent_services = false
}
