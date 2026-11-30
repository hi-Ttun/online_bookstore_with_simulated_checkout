variable "project_id" {
  type = string
}

variable "region" {
  type    = string
  default = "asia-southeast1"
}

variable "github_repo" {
  description = "Repo GitHub dạng owner/repo"
  type        = string
  default     = "hi-Ttun/online_bookstore_with_simulated_checkout"
}

variable "operator_emails" {
  description = "APP_OPERATOR_EMAILS: email tài khoản Store Operator, phân tách bằng dấu phẩy"
  type        = string
}

variable "extra_cors_origins" {
  description = "Origin thêm cho APP_CORS_ORIGINS (ngoài URL của bookstore-web)"
  type        = string
  default     = "http://localhost:5173,http://localhost:3000"
}

variable "relay_always_on" {
  description = "true: relay luôn chạy 1 instance (cần cho demo). false: tiết kiệm tiền khi không làm việc."
  type        = bool
  default     = true
}

variable "billing_account" {
  description = "ID billing account (dạng XXXXXX-XXXXXX-XXXXXX). Để trống thì không tạo budget alert."
  type        = string
  default     = ""
}

variable "budget_amount_vnd" {
  description = "Ngưỡng ngân sách mỗi tháng (VND). Budget chỉ gửi cảnh báo, KHÔNG tự chặn chi tiêu."
  type        = number
  default     = 150000
}

variable "alert_email" {
  description = "Email nhận cảnh báo outbox ứ đọng. Để trống thì vẫn tạo alert nhưng không gửi email."
  type        = string
  default     = ""
}
