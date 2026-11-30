# Cảnh báo ngân sách (đề bài: "Budget alerts are not hard spending caps").
# Gửi email cho quản trị viên billing khi chi phí thực tế đạt 50% / 90% / 100% ngưỡng.
# Chỉ tạo khi truyền -var billing_account=...; người chạy cần quyền Billing Account Administrator.
resource "google_billing_budget" "monthly" {
  count           = var.billing_account == "" ? 0 : 1
  billing_account = var.billing_account
  display_name    = "bookstore-${var.project_id}"

  budget_filter {
    projects = ["projects/${data.google_project.this.number}"]
  }

  amount {
    specified_amount {
      currency_code = "VND" # phải trùng tiền tệ của billing account
      units         = tostring(var.budget_amount_vnd)
    }
  }

  threshold_rules {
    threshold_percent = 0.5
  }
  threshold_rules {
    threshold_percent = 0.9
  }
  threshold_rules {
    threshold_percent = 1.0
  }

  depends_on = [google_project_service.apis]
}
